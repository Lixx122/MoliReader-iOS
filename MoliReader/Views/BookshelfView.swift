import SwiftUI

struct BookshelfView: View {
    @Environment(AppStore.self) private var store
    var onOpenBook: (Book) -> Void

    @State private var showSearchOverlay: Bool = false
    @State private var searchQuery: String = ""

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header: Title + Top-right Search Icon ONLY (Rule 1 & Rule 3: No add-source entry here)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("墨璃阅读")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(MoliTheme.inkPrimary)
                            Text("本地书库 · 共 \(store.books.count) 本")
                                .font(.system(size: 13))
                                .foregroundStyle(MoliTheme.inkSecondary)
                        }
                        Spacer()
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) {
                                showSearchOverlay = true
                            }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(MoliTheme.inkPrimary)
                                .frame(width: 44, height: 44)
                                .liquidGlass(cornerRadius: 22, reduceTransparency: store.settings.reduceTransparency)
                        }
                        .accessibilityLabel("搜索书库")
                    }
                    .padding(.top, 8)

                    // Continue Reading Hero Card
                    if let recent = store.books.sorted(by: { $0.lastReadAt > $1.lastReadAt }).first {
                        continueReadingCard(recent)
                    }

                    // 3-Column Bookshelf Grid
                    VStack(alignment: .leading, spacing: 12) {
                        Text("全部书籍")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(MoliTheme.inkPrimary)

                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(store.books) { book in
                                bookGridCard(book)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100)
            }

            // Non-scaling 1:1 Overlay for Global Search (Rule 2 + Smooth Card Micro-Scale)
            ZStack {
                if showSearchOverlay {
                    Color.black.opacity(0.28)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.18)) { showSearchOverlay = false }
                        }

                    globalSearchCard
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                }
            }
        }
    }

    private func continueReadingCard(_ book: Book) -> some View {
        Button {
            onOpenBook(book)
        } label: {
            HStack(spacing: 16) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: book.coverTintHex), Color(hex: book.coverTintHex).opacity(0.72)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 64, height: 88)
                    .overlay(alignment: .bottomLeading) {
                        Text(book.format)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.25), in: Capsule())
                            .padding(6)
                    }

                VStack(alignment: .leading, spacing: 6) {
                    Text("继续阅读")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MoliTheme.crimson)
                    Text(book.title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(MoliTheme.inkPrimary)
                        .lineLimit(1)
                    Text(book.chapters.indices.contains(book.currentChapterIndex) ? book.chapters[book.currentChapterIndex].title : "开始阅读")
                        .font(.system(size: 13))
                        .foregroundStyle(MoliTheme.inkSecondary)
                        .lineLimit(1)

                    ProgressView(value: book.progressFraction)
                        .tint(MoliTheme.crimson)
                        .padding(.top, 2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MoliTheme.inkTertiary)
            }
            .padding(16)
            .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.04), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }

    private func bookGridCard(_ book: Book) -> some View {
        Button {
            onOpenBook(book)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: book.coverTintHex), Color(hex: book.coverTintHex).opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .aspectRatio(0.72, contentMode: .fit)
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(.white.opacity(0.22))
                            .frame(width: 4)
                            .padding(.leading, 8)
                    }
                    .overlay(alignment: .topLeading) {
                        Text(book.title)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(3)
                            .padding(.leading, 16)
                            .padding(.trailing, 10)
                            .padding(.top, 12)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        Text("\(Int(book.progressFraction * 100))%")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.black.opacity(0.32), in: Capsule())
                            .padding(8)
                    }
                    .shadow(color: Color(hex: book.coverTintHex).opacity(0.22), radius: 8, x: 0, y: 4)

                Text(book.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MoliTheme.inkPrimary)
                    .lineLimit(1)
                Text(book.author)
                    .font(.system(size: 11))
                    .foregroundStyle(MoliTheme.inkSecondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(TactileButtonStyle())
        .contextMenu {
            Button {
                store.resplitChapters(bookId: book.id)
            } label: {
                Label("智能重新分章", systemImage: "text.alignleft")
            }
            Button(role: .destructive) {
                store.deleteBook(id: book.id)
            } label: {
                Label("从书架移除", systemImage: "trash")
            }
        }
    }

    private var globalSearchCard: some View {
        VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(MoliTheme.crimson)
                    TextField("搜索书名或本地全文内容...", text: $searchQuery)
                        .textFieldStyle(.plain)
                    if !searchQuery.isEmpty {
                        Button { searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(MoliTheme.inkTertiary)
                        }
                    }
                    Button("关闭") {
                        withAnimation(.easeOut(duration: 0.18)) { showSearchOverlay = false }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MoliTheme.crimson)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                let matches = FullTextSearchEngine.search(query: searchQuery, in: store.books, limit: 40)
                if searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("输入关键词即可在本地全书库中进行离线全文检索")
                        .font(.system(size: 13))
                        .foregroundStyle(MoliTheme.inkSecondary)
                        .padding(.vertical, 28)
                } else if matches.isEmpty {
                    Text("未找到与“\(searchQuery)”匹配的内容")
                        .font(.system(size: 13))
                        .foregroundStyle(MoliTheme.inkSecondary)
                        .padding(.vertical, 28)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 10) {
                            ForEach(matches) { match in
                                Button {
                                    store.updateProgress(bookId: match.bookId, chapterIndex: match.chapterIndex, charOffset: match.charOffset)
                                    if let book = store.books.first(where: { $0.id == match.bookId }) {
                                        showSearchOverlay = false
                                        onOpenBook(book)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Text(match.bookTitle)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(MoliTheme.crimson)
                                            Text("· \(match.chapterTitle)")
                                                .font(.system(size: 12))
                                                .foregroundStyle(MoliTheme.inkSecondary)
                                                .lineLimit(1)
                                        }
                                        Text(match.snippet)
                                            .font(.system(size: 13))
                                            .foregroundStyle(MoliTheme.inkPrimary)
                                            .lineLimit(2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 360)
                }
            }
        .padding(18)
        .liquidGlass(cornerRadius: 24, reduceTransparency: store.settings.reduceTransparency)
        .padding(.horizontal, 18)
    }
}
