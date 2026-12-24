import SwiftUI

enum ReaderActivePanel: Equatable {
    case none
    case moreMenu
    case toc
    case typography
    case readerPrefs
    case replaceRules
    case inBookSearch
    case bookInfo
}

struct ReaderView: View {
    @Environment(AppStore.self) private var store
    let bookId: UUID
    var onClose: () -> Void
    var onOpenBookSources: () -> Void

    @State private var showHUD: Bool = false
    @State private var activePanel: ReaderActivePanel = .none
    @State private var chapterIndex: Int = 0
    @State private var pageIndex: Int = 0
    @State private var pages: [PageSlice] = []
    @State private var canvasSize: CGSize = .zero
    @State private var dragOffsetX: CGFloat = 0
    @State private var lastTurnDate: Date = .distantPast
    @State private var tts = OfflineTTSEngine()
    @State private var readingTimer: Timer? = nil

    private var book: Book? {
        store.books.first(where: { $0.id == bookId })
    }

    private var currentChapter: Chapter? {
        guard let book, book.chapters.indices.contains(chapterIndex) else { return nil }
        return book.chapters[chapterIndex]
    }

    var body: some View {
        ZStack {
            // L0 Solid Prose Canvas — STRICTLY ZERO BLUR
            store.settings.theme.backgroundColor
                .ignoresSafeArea()

            if let book, let chapter = currentChapter {
                VStack(spacing: 0) {
                    // Adjustable Top Title Bar (Rule 5: headerOffsetY)
                    if store.settings.showHeader {
                        HStack {
                            Text(chapter.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(store.settings.theme.secondaryTextColor)
                                .lineLimit(1)
                            Spacer()
                            Text(book.title)
                                .font(.system(size: 11))
                                .foregroundStyle(store.settings.theme.secondaryTextColor)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, CGFloat(store.settings.horizontalMargin))
                        .padding(.top, 6)
                        .offset(y: CGFloat(store.settings.headerOffsetY))
                        .frame(height: 26)
                    }

                    // Main Prose Area
                    GeometryReader { geo in
                        let innerSize = CGSize(
                            width: max(60, geo.size.width - CGFloat(store.settings.horizontalMargin * 2)),
                            height: max(80, geo.size.height - CGFloat(store.settings.verticalMargin * 2))
                        )

                        Group {
                            if store.settings.pageTurnMode == .scroll {
                                ScrollView {
                                    Text(displayText(for: chapter))
                                        .font(.system(size: CGFloat(store.settings.fontSize), weight: store.settings.fontWeight.swiftUIWeight))
                                        .tracking(CGFloat(store.settings.letterSpacing))
                                        .lineSpacing(CGFloat(store.settings.lineSpacing))
                                        .foregroundStyle(store.settings.theme.textColor)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, CGFloat(store.settings.horizontalMargin))
                                        .padding(.vertical, CGFloat(store.settings.verticalMargin))
                                }
                                .onTapGesture {
                                    toggleHUD()
                                }
                            } else {
                                paginatedStage(size: geo.size)
                            }
                        }
                        .onAppear {
                            canvasSize = innerSize
                            repaginate(anchorOffset: book.currentCharOffset)
                        }
                        .onChange(of: innerSize) { _, newSize in
                            canvasSize = newSize
                            repaginate(anchorOffset: currentCharOffset())
                        }
                        .onChange(of: store.settings) { _, _ in
                            repaginate(anchorOffset: currentCharOffset())
                        }
                    }

                    // Adjustable Bottom Info Bar (Rule 5: footerOffsetY)
                    if store.settings.showFooter {
                        HStack {
                            Text("第 \(pageIndex + 1) / \(max(1, pages.count)) 页")
                                .font(.system(size: 11).monospacedDigit())
                                .foregroundStyle(store.settings.theme.secondaryTextColor)
                            Spacer()
                            Text("\(Int(book.progressFraction * 100))%")
                                .font(.system(size: 11, weight: .medium).monospacedDigit())
                                .foregroundStyle(store.settings.theme.secondaryTextColor)
                        }
                        .padding(.horizontal, CGFloat(store.settings.horizontalMargin))
                        .padding(.bottom, 6)
                        .offset(y: CGFloat(store.settings.footerOffsetY))
                        .frame(height: 24)
                    }
                }
            }

            // TTS Floating Capsule (when speaking)
            if tts.isSpeaking {
                VStack {
                    Spacer()
                    ttsCapsule
                        .padding(.bottom, showHUD ? 96 : 26)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // L2 Liquid Glass Reader HUD (Top + Bottom)
            if showHUD, let book, let chapter = currentChapter {
                VStack {
                    readerTopBar(book: book, chapter: chapter)
                    Spacer()
                    readerBottomBar
                }
                .transition(.opacity)
            }

            // Rule 2: Non-scaling 1:1 Overlays for Popover Menu & Sheets
            if activePanel != .none, let book, let chapter = currentChapter {
                panelOverlay(book: book, chapter: chapter)
                    .transition(.opacity)
            }
        }
        .statusBarHidden(!showHUD)
        .onAppear {
            if let b = book {
                chapterIndex = min(max(0, b.currentChapterIndex), max(0, b.chapters.count - 1))
            }
            tts.onChapterFinished = {
                advanceToNextChapterAndSpeak()
            }
            readingTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in
                Task { @MainActor in
                    store.recordReadingSeconds(bookId: bookId, seconds: 15)
                }
            }
        }
        .onDisappear {
            readingTimer?.invalidate()
            readingTimer = nil
            tts.stop()
        }
    }

    // MARK: - Paginated Stage (Cover Slide Default + RapidTurnPacer)

    private func paginatedStage(size: CGSize) -> some View {
        ZStack {
            // Underneath page (revealed during Cover Slide drag)
            if store.settings.pageTurnMode == .coverSlide && dragOffsetX < 0, pageIndex + 1 < pages.count {
                pageTextView(pages[pageIndex + 1].text)
            } else if store.settings.pageTurnMode == .coverSlide && dragOffsetX > 0, pageIndex - 1 >= 0 {
                pageTextView(pages[pageIndex - 1].text)
            }

            // Current top page
            pageTextView(pages.indices.contains(pageIndex) ? pages[pageIndex].text : "")
                .background(store.settings.theme.backgroundColor)
                .shadow(
                    color: (store.settings.pageTurnMode == .coverSlide && dragOffsetX != 0) ? .black.opacity(0.18) : .clear,
                    radius: 12, x: dragOffsetX < 0 ? 8 : -8, y: 0
                )
                .offset(x: (store.settings.pageTurnMode == .coverSlide || store.settings.pageTurnMode == .slide) ? dragOffsetX : 0)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    if store.settings.pageTurnMode == .coverSlide || store.settings.pageTurnMode == .slide {
                        dragOffsetX = value.translation.width
                    }
                }
                .onEnded { value in
                    let threshold: CGFloat = 44
                    if value.translation.width < -threshold {
                        turnPage(delta: 1)
                    } else if value.translation.width > threshold {
                        turnPage(delta: -1)
                    }
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                        dragOffsetX = 0
                    }
                }
        )
        .onTapGesture { location in
            handleTap(at: location, in: size)
        }
    }

    private func pageTextView(_ text: String) -> some View {
        Text(text)
            .font(.system(size: CGFloat(store.settings.fontSize), weight: store.settings.fontWeight.swiftUIWeight))
            .tracking(CGFloat(store.settings.letterSpacing))
            .lineSpacing(CGFloat(store.settings.lineSpacing))
            .foregroundStyle(store.settings.theme.textColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, CGFloat(store.settings.horizontalMargin))
            .padding(.vertical, CGFloat(store.settings.verticalMargin))
    }

    private func handleTap(at point: CGPoint, in size: CGSize) {
        if showHUD {
            toggleHUD()
            return
        }
        let xRatio = point.x / max(1, size.width)
        let yRatio = point.y / max(1, size.height)

        if store.settings.tapZoneMode == .oneHandRight {
            if xRatio < 0.28 {
                turnPage(delta: -1)
            } else if yRatio < 0.35 && xRatio >= 0.28 && xRatio <= 0.72 {
                toggleHUD()
            } else {
                turnPage(delta: 1)
            }
        } else {
            if xRatio < 0.30 {
                turnPage(delta: -1)
            } else if xRatio > 0.70 {
                turnPage(delta: 1)
            } else {
                toggleHUD()
            }
        }
    }

    private func turnPage(delta: Int) {
        // RapidTurnPacer: gentle 110ms minimum cadence
        let now = Date()
        guard now.timeIntervalSince(lastTurnDate) >= 0.11 else { return }
        lastTurnDate = now

        guard let book else { return }
        let nextIdx = pageIndex + delta

        let anim: Animation? = store.settings.reduceMotion || store.settings.pageTurnMode == .none
            ? nil
            : .easeOut(duration: 0.18)

        withAnimation(anim) {
            if nextIdx >= 0 && nextIdx < pages.count {
                pageIndex = nextIdx
                store.updateProgress(bookId: bookId, chapterIndex: chapterIndex, charOffset: currentCharOffset(), pageTurnDelta: 1)
            } else if nextIdx >= pages.count && chapterIndex + 1 < book.chapters.count {
                chapterIndex += 1
                repaginate(anchorOffset: 0)
                store.updateProgress(bookId: bookId, chapterIndex: chapterIndex, charOffset: 0, pageTurnDelta: 1)
            } else if nextIdx < 0 && chapterIndex - 1 >= 0 {
                chapterIndex -= 1
                repaginate(anchorOffset: Int.max)
                pageIndex = max(0, pages.count - 1)
                store.updateProgress(bookId: bookId, chapterIndex: chapterIndex, charOffset: currentCharOffset(), pageTurnDelta: 1)
            }
        }
    }

    private func toggleHUD() {
        withAnimation(.easeOut(duration: 0.18)) {
            showHUD.toggle()
            if !showHUD { activePanel = .none }
        }
    }

    // MARK: - Top & Bottom Liquid Glass HUD (Rules 4 & 6)

    private func readerTopBar(book: Book, chapter: Chapter) -> some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 40, height: 40)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(book.title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Text(chapter.title)
                    .font(.system(size: 11))
                    .opacity(0.65)
                    .lineLimit(1)
            }

            Spacer()

            // Search in book
            Button {
                activePanel = .inBookSearch
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16))
                    .frame(width: 36, height: 36)
            }

            // TTS toggle
            Button {
                if tts.isSpeaking {
                    tts.stop()
                } else {
                    let ttsText = TextReplacementPipeline.apply(text: chapter.content, rules: store.replaceRules, bookId: bookId, pass: .tts)
                    tts.start(text: ttsText, title: chapter.title, author: book.title, rate: store.settings.ttsRate)
                }
            } label: {
                Image(systemName: tts.isSpeaking ? "headphones.circle.fill" : "headphones")
                    .font(.system(size: 17))
                    .foregroundStyle(tts.isSpeaking ? MoliTheme.crimson : .primary)
                    .frame(width: 36, height: 36)
            }

            // Bookmark toggle
            let bookmarked = store.isBookmarked(bookId: bookId, chapterIndex: chapterIndex, charOffset: currentCharOffset())
            Button {
                let excerpt = pages.indices.contains(pageIndex) ? pages[pageIndex].text : chapter.title
                store.toggleBookmark(book: book, chapter: chapter, charOffset: currentCharOffset(), excerpt: excerpt)
            } label: {
                Image(systemName: bookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 16))
                    .foregroundStyle(bookmarked ? MoliTheme.crimson : .primary)
                    .frame(width: 36, height: 36)
            }

            // Rule 4: Top-right three-dot button opens popover menu
            Button {
                withAnimation(.easeOut(duration: 0.16)) {
                    activePanel = (activePanel == .moreMenu) ? .none : .moreMenu
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 36, height: 36)
            }
        }
        .foregroundStyle(store.settings.theme.isDark ? .white : MoliTheme.inkPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .liquidGlass(cornerRadius: 22, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    // Rule 6: Bottom 4 buttons = 目录 / 暗夜 / 排版 / 设置
    private var readerBottomBar: some View {
        HStack(spacing: 4) {
            hudBottomButton(icon: "list.bullet", title: "目录") {
                activePanel = .toc
            }
            hudBottomButton(
                icon: store.settings.theme.isDark ? "sun.max" : "moon",
                title: store.settings.theme.isDark ? "日间" : "暗夜"
            ) {
                store.settings.theme = store.settings.theme.isDark ? .pureWhite : .inkBlack
                store.save()
            }
            hudBottomButton(icon: "textformat.size", title: "排版") {
                activePanel = .typography
            }
            hudBottomButton(icon: "gearshape", title: "设置") {
                activePanel = .readerPrefs
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .liquidGlass(cornerRadius: 26, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private func hudBottomButton(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                Text(title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(store.settings.theme.isDark ? .white : MoliTheme.inkPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
        }
        .buttonStyle(.plain)
    }

    // MARK: - TTS Floating Capsule

    private var ttsCapsule: some View {
        HStack(spacing: 14) {
            Button { tts.togglePause() } label: {
                Image(systemName: tts.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(MoliTheme.crimson)
            }
            Text(tts.sleepRemainingText.map { "定时 \($0)" } ?? "离线听书朗读中")
                .font(.system(size: 12, weight: .medium).monospacedDigit())
            Button("15分") { tts.setSleepTimer(minutes: 15) }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(MoliTheme.crimson)
            Button { tts.stop() } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .liquidGlass(cornerRadius: 24, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
    }

    // MARK: - Non-scaling 1:1 Overlays (Rule 2 & Rule 4)

    @ViewBuilder
    private func panelOverlay(book: Book, chapter: Chapter) -> some View {
        ZStack(alignment: activePanel == .moreMenu ? .topTrailing : .bottom) {
            Color.black.opacity(activePanel == .moreMenu ? 0.12 : 0.30)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.18)) { activePanel = .none }
                }

            switch activePanel {
            case .moreMenu:
                VStack(alignment: .leading, spacing: 2) {
                    moreMenuRow(icon: "wand.and.stars", title: "文字净化与替换") {
                        activePanel = .replaceRules
                    }
                    moreMenuRow(icon: "arrow.clockwise", title: "刷新重排本章") {
                        repaginate(anchorOffset: currentCharOffset())
                        activePanel = .none
                    }
                    moreMenuRow(icon: "info.circle", title: "书籍详情与分章") {
                        activePanel = .bookInfo
                    }
                    moreMenuRow(icon: "globe", title: "换源与书源管理") {
                        activePanel = .none
                        onOpenBookSources()
                    }
                }
                .padding(8)
                .frame(width: 210)
                .liquidGlass(cornerRadius: 18, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
                .padding(.top, 64)
                .padding(.trailing, 16)

            case .typography:
                TypographyPanel(onClose: { activePanel = .none })

            case .readerPrefs:
                ReaderPrefsPanel(onClose: { activePanel = .none })

            case .toc:
                TOCPanel(book: book, currentChapterIndex: chapterIndex, onSelectChapter: { idx in
                    chapterIndex = idx
                    repaginate(anchorOffset: 0)
                    store.updateProgress(bookId: bookId, chapterIndex: idx, charOffset: 0)
                    activePanel = .none
                }, onSelectBookmark: { bm in
                    chapterIndex = bm.chapterIndex
                    repaginate(anchorOffset: bm.charOffset)
                    activePanel = .none
                }, onClose: { activePanel = .none })

            case .replaceRules:
                ReplaceRulesPanel(bookId: bookId, onClose: {
                    repaginate(anchorOffset: currentCharOffset())
                    activePanel = .none
                })

            case .inBookSearch:
                InBookSearchPanel(book: book, onJump: { chIdx, offset in
                    chapterIndex = chIdx
                    repaginate(anchorOffset: offset)
                    activePanel = .none
                }, onClose: { activePanel = .none })

            case .bookInfo:
                BookInfoPanel(book: book, chapter: chapter, onClose: { activePanel = .none })

            case .none:
                EmptyView()
            }
        }
    }

    private func moreMenuRow(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundStyle(MoliTheme.crimson)
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(store.settings.theme.isDark ? .white : MoliTheme.inkPrimary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private func displayText(for chapter: Chapter) -> String {
        TextReplacementPipeline.apply(text: chapter.content, rules: store.replaceRules, bookId: bookId, pass: .display)
    }

    private func currentCharOffset() -> Int {
        guard pages.indices.contains(pageIndex) else { return 0 }
        return pages[pageIndex].range.location
    }

    private func repaginate(anchorOffset: Int) {
        guard let chapter = currentChapter, canvasSize.width > 40, canvasSize.height > 60 else { return }
        let text = displayText(for: chapter)
        let newPages = PaginationEngine.paginate(text: text, size: canvasSize, settings: store.settings)
        pages = newPages
        if anchorOffset == Int.max {
            pageIndex = max(0, newPages.count - 1)
        } else {
            pageIndex = PaginationEngine.pageIndex(forCharOffset: anchorOffset, in: newPages)
        }
    }

    private func advanceToNextChapterAndSpeak() {
        guard let book, chapterIndex + 1 < book.chapters.count else { return }
        chapterIndex += 1
        repaginate(anchorOffset: 0)
        if let next = currentChapter {
            let ttsText = TextReplacementPipeline.apply(text: next.content, rules: store.replaceRules, bookId: bookId, pass: .tts)
            tts.start(text: ttsText, title: next.title, author: book.title, rate: store.settings.ttsRate)
        }
    }
}
