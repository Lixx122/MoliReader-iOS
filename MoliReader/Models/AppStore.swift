import Foundation
import Observation

@Observable
@MainActor
final class AppStore {
    var books: [Book] = []
    var settings: ReaderSettings = ReaderSettings()
    var bookmarks: [Bookmark] = []
    var replaceRules: [ReplaceRule] = []
    var bookSources: [BookSource] = []
    var dailyStats: [String: DailyStat] = [:]

    var activeBookId: UUID? = nil

    private let rootDir: URL
    private let metaURL: URL
    private let booksDir: URL
    private var saveTask: Task<Void, Never>? = nil

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        self.rootDir = docs.appendingPathComponent("MoliReader", isDirectory: true)
        self.metaURL = rootDir.appendingPathComponent("library.json")
        self.booksDir = rootDir.appendingPathComponent("books", isDirectory: true)
        try? FileManager.default.createDirectory(at: booksDir, withIntermediateDirectories: true)
        load()
        if books.isEmpty {
            seedDemoLibrary()
        }
    }

    var activeBook: Book? {
        guard let id = activeBookId else { return nil }
        return books.first(where: { $0.id == id })
    }

    // MARK: - P0-1 Split Persistence (Lightweight Metadata + Per-Book Content Files + Debounced Background Save)

    private struct BookMeta: Codable {
        var id: UUID
        var title: String
        var author: String
        var format: String
        var coverTintHex: UInt
        var addedAt: Date
        var lastReadAt: Date
        var currentChapterIndex: Int
        var currentCharOffset: Int
        var totalReadSeconds: Int
    }

    private struct LibrarySnapshot: Codable {
        var bookMetas: [BookMeta]
        var settings: ReaderSettings
        var bookmarks: [Bookmark]
        var replaceRules: [ReplaceRule]
        var bookSources: [BookSource]
        var dailyStats: [String: DailyStat]
    }

    func save() {
        scheduleMetadataSave()
    }

    private func scheduleMetadataSave() {
        saveTask?.cancel()
        let snap = LibrarySnapshot(
            bookMetas: books.map {
                BookMeta(
                    id: $0.id, title: $0.title, author: $0.author, format: $0.format,
                    coverTintHex: $0.coverTintHex, addedAt: $0.addedAt, lastReadAt: $0.lastReadAt,
                    currentChapterIndex: $0.currentChapterIndex, currentCharOffset: $0.currentCharOffset,
                    totalReadSeconds: $0.totalReadSeconds
                )
            },
            settings: settings,
            bookmarks: bookmarks,
            replaceRules: replaceRules,
            bookSources: bookSources,
            dailyStats: dailyStats
        )
        let targetURL = metaURL
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 300_000_000) // 300ms debounce
            guard !Task.isCancelled else { return }
            if let data = try? JSONEncoder().encode(snap) {
                try? data.write(to: targetURL, options: .atomic)
            }
        }
    }

    private func saveChapters(bookId: UUID, chapters: [Chapter]) {
        let url = booksDir.appendingPathComponent("\(bookId.uuidString).json")
        Task.detached(priority: .utility) {
            if let data = try? JSONEncoder().encode(chapters) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }

    private func loadChapters(bookId: UUID) -> [Chapter] {
        let url = booksDir.appendingPathComponent("\(bookId.uuidString).json")
        guard let data = try? Data(contentsOf: url),
              let chs = try? JSONDecoder().decode([Chapter].self, from: data) else {
            return []
        }
        return chs
    }

    private func load() {
        guard let data = try? Data(contentsOf: metaURL),
              let snap = try? JSONDecoder().decode(LibrarySnapshot.self, from: data) else {
            return
        }
        self.settings = snap.settings
        self.bookmarks = snap.bookmarks
        self.replaceRules = snap.replaceRules
        self.bookSources = snap.bookSources
        self.dailyStats = snap.dailyStats
        self.books = snap.bookMetas.map { m in
            let chapters = loadChapters(bookId: m.id)
            return Book(
                id: m.id, title: m.title, author: m.author, format: m.format,
                coverTintHex: m.coverTintHex, addedAt: m.addedAt, lastReadAt: m.lastReadAt,
                chapters: chapters, currentChapterIndex: m.currentChapterIndex,
                currentCharOffset: m.currentCharOffset, totalReadSeconds: m.totalReadSeconds
            )
        }
    }

    // MARK: - Book Operations

    func deleteBook(id: UUID) {
        books.removeAll { $0.id == id }
        bookmarks.removeAll { $0.bookId == id }
        let url = booksDir.appendingPathComponent("\(id.uuidString).json")
        try? FileManager.default.removeItem(at: url)
        save()
    }

    func resplitChapters(bookId: UUID) {
        guard let idx = books.firstIndex(where: { $0.id == bookId }) else { return }
        let oldBook = books[idx]
        let oldGlobal = (oldBook.chapters.indices.contains(oldBook.currentChapterIndex)
            ? oldBook.chapters[oldBook.currentChapterIndex].globalStartOffset : 0) + oldBook.currentCharOffset
        let merged = oldBook.chapters.map { "\($0.title)\n\n\($0.content)" }.joined(separator: "\n\n")
        let newChapters = TXTChapterParser.splitChapters(text: merged)
        let migrated = TXTChapterParser.migratePosition(oldGlobalOffset: oldGlobal, newChapters: newChapters)
        books[idx].chapters = newChapters
        books[idx].currentChapterIndex = migrated.chapterIndex
        books[idx].currentCharOffset = migrated.charOffset
        saveChapters(bookId: bookId, chapters: newChapters)
        save()
    }

    // MARK: - Reading Progress & Stats

    func updateProgress(bookId: UUID, chapterIndex: Int, charOffset: Int, pageTurnDelta: Int = 0) {
        guard let idx = books.firstIndex(where: { $0.id == bookId }) else { return }
        books[idx].currentChapterIndex = chapterIndex
        books[idx].currentCharOffset = charOffset
        books[idx].lastReadAt = Date()
        if pageTurnDelta > 0 {
            let key = Self.todayKey()
            var stat = dailyStats[key] ?? DailyStat(dateKey: key, readSeconds: 0, pageTurns: 0)
            stat.pageTurns += pageTurnDelta
            dailyStats[key] = stat
        }
        save()
    }

    func recordReadingSeconds(bookId: UUID, seconds: Int) {
        guard seconds > 0 else { return }
        if let idx = books.firstIndex(where: { $0.id == bookId }) {
            books[idx].totalReadSeconds += seconds
        }
        let key = Self.todayKey()
        var stat = dailyStats[key] ?? DailyStat(dateKey: key, readSeconds: 0, pageTurns: 0)
        stat.readSeconds += seconds
        dailyStats[key] = stat
        save()
    }

    func toggleBookmark(book: Book, chapter: Chapter, charOffset: Int, excerpt: String) {
        if let existing = bookmarks.firstIndex(where: {
            $0.bookId == book.id && $0.chapterIndex == chapter.index && abs($0.charOffset - charOffset) < 60
        }) {
            bookmarks.remove(at: existing)
        } else {
            let bm = Bookmark(
                bookId: book.id,
                chapterIndex: chapter.index,
                charOffset: charOffset,
                chapterTitle: chapter.title,
                excerpt: String(excerpt.prefix(80))
            )
            bookmarks.insert(bm, at: 0)
        }
        save()
    }

    func isBookmarked(bookId: UUID, chapterIndex: Int, charOffset: Int) -> Bool {
        bookmarks.contains {
            $0.bookId == bookId && $0.chapterIndex == chapterIndex && abs($0.charOffset - charOffset) < 60
        }
    }

    func importLocalBook(url: URL) throws -> Book {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let ext = url.pathExtension.lowercased()
        let baseName = url.deletingPathExtension().lastPathComponent
        let data = try Data(contentsOf: url)

        let chapters: [Chapter]
        let format: String
        if ext == "epub" {
            format = "EPUB"
            chapters = EPUBParser.parse(data: data, fallbackTitle: baseName)
        } else {
            format = "TXT"
            let rawText = TXTChapterParser.decodeText(data: data)
            chapters = TXTChapterParser.splitChapters(text: rawText)
        }

        let book = Book(
            title: baseName,
            author: "本地导入",
            format: format,
            coverTintHex: [0xE12536, 0xB91C1C, 0x991B1B, 0x334155, 0x1E293B].randomElement() ?? 0xE12536,
            chapters: chapters
        )
        books.insert(book, at: 0)
        saveChapters(bookId: book.id, chapters: chapters)
        save()
        return book
    }

    var currentStreakDays: Int {
        let cal = Calendar.current
        var streak = 0
        for offset in 0..<365 {
            guard let d = cal.date(byAdding: .day, value: -offset, to: Date()) else { break }
            let key = Self.todayKey(for: d)
            if (dailyStats[key]?.readSeconds ?? 0) >= 60 {
                streak += 1
            } else if offset > 0 {
                break
            }
        }
        return streak
    }

    static func todayKey(for date: Date = Date()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: date)
    }

    // MARK: - Demo Seed

    private func seedDemoLibrary() {
        let sampleText = """
        第一章 雪夜青灯

        腊月廿三，北风卷着碎雪扑打在青瓦檐下，发出细密而清脆的声响。
        沈砚合上手中那卷早已泛黄的《江左风物志》，抬眼望向窗外。庭院里的老梅树正顶着一枝新雪，在廊下红灯笼的映照下，透出几分清冽的朱砂色。
        “公子，茶凉了，可要再续一盏？”门外传来书童阿青轻缓的声音。
        “不必了。”沈砚起身推开半扇木窗，寒气顺着窗棂漫了进来，却让人精神一振，“今夜雪大，你早些歇着吧，明日一早还要去渡口送行。”
        话音刚落，远处江面上忽然传来一声低沉的号角。那声音穿过重重风雪，回荡在寂静的夜色里，像是某种久违的讯号。
        沈砚神色微动，目光落在案头那枚刻着“墨璃”二字的玉印上。三年前他辞官南下，原以为从此便可隐居江畔，读书煮茶，不再过问江湖与朝堂的是非。可这声号角响起，便意味着旧日的人，终究还是找上门来了。

        第二章 渡口旧友

        次日清晨，雪势渐歇，天地间一片素白。
        青石渡口边停着一艘乌篷快船，船头立着一名身披玄色大氅的中年男子。听见岸上脚步声，他转过身来，眉宇间带着经年风霜，却依旧爽朗地笑了一声：“沈兄，别来无恙。”
        “顾兄远道而来，怎不提前递封信？”沈砚走上跳板，拱手还礼。
        “事发突然，信鸽怕是比我还慢一步。”顾长风压低声音，将一只封着火漆的竹筒递到沈砚手中，“金陵城里出了桩奇案，大理寺查了半月毫无头绪，唯独在现场寻到半页残卷——上面写的，正是你当年校注过的古本。”
        沈砚接过竹筒，指尖触到冰凉的竹壁，心中已然明了三分。他轻轻叹了口气：“看来这江畔的清静日子，暂且是要告一段落了。”

        第三章 残卷迷踪

        船行江中，水波微澜。
        沈砚拆开火漆，取出那半页残卷。纸质极细，边缘虽有火灼的痕迹，但墨色依旧沉稳。行间密密麻麻的小楷，确实出自他十年前的手笔，只是在末尾空白处，多出了一行极小的朱批。
        “‘红雪落处，旧印重开。’”沈砚低声念出这八个字，眉头渐渐舒展，“顾兄，这字迹并非寻常书吏所为，落笔锋利，收势极快，倒像是当年秘阁里的旧人。”
        顾长风闻言一震：“你是说，那批早已销声匿迹的典籍守护者，又重新现身了？”
        窗外江雾渐散，一轮冬日跃出云层，将江面染作碎金。沈砚将残卷仔细折好收入袖中，望向金陵的方向，目光平静而笃定。
        """

        let chapters = TXTChapterParser.splitChapters(text: sampleText)
        let demoBook = Book(
            title: "墨璃雪夜录",
            author: "本地示例 · 沈砚",
            format: "TXT",
            coverTintHex: 0xE12536,
            chapters: chapters,
            totalReadSeconds: 1320
        )
        books = [demoBook]
        saveChapters(bookId: demoBook.id, chapters: chapters)

        replaceRules = [
            ReplaceRule(name: "去除多余空行", pattern: "\n{3,}", replacement: "\n\n", isRegex: true, isEnabled: true, ttsOnly: false),
            ReplaceRule(name: "听书朗读优化（破折号停顿）", pattern: "——", replacement: "，", isRegex: false, isEnabled: true, ttsOnly: true)
        ]

        let cal = Calendar.current
        let sampleMins = [22, 35, 18, 42, 28, 15, 24]
        for (i, mins) in sampleMins.enumerated() {
            if let d = cal.date(byAdding: .day, value: -(6 - i), to: Date()) {
                let key = Self.todayKey(for: d)
                dailyStats[key] = DailyStat(dateKey: key, readSeconds: mins * 60, pageTurns: mins * 4)
            }
        }
        save()
    }
}
