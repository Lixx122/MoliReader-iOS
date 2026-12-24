import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case bookshelf = "书架"
    case bookSource = "书源"
    case stats = "统计"
    case importBook = "导入"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .bookshelf: return "books.vertical"
        case .bookSource: return "globe"
        case .stats: return "chart.bar.xaxis"
        case .importBook: return "square.and.arrow.down"
        }
    }
}

struct MainTabView: View {
    @Environment(AppStore.self) private var store
    @Namespace private var dockNamespace
    @State private var selectedTab: MainTab = .bookshelf
    @State private var showReader: Bool = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .bookshelf:
                    BookshelfView(onOpenBook: { book in
                        store.activeBookId = book.id
                        showReader = true
                    })
                case .bookSource:
                    BookSourceView()
                case .stats:
                    StatsView()
                case .importBook:
                    ImportView(onImported: { book in
                        store.activeBookId = book.id
                        selectedTab = .bookshelf
                        showReader = true
                    })
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MoliTheme.canvasLight.ignoresSafeArea())

            // Floating Liquid Glass Prism Dock (L2 Chrome)
            floatingDock
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
        }
        .fullScreenCover(isPresented: $showReader) {
            if let book = store.activeBook {
                ReaderView(
                    bookId: book.id,
                    onClose: { showReader = false },
                    onOpenBookSources: {
                        showReader = false
                        selectedTab = .bookSource
                    }
                )
            }
        }
    }

    private var floatingDock: some View {
        HStack(spacing: 4) {
            ForEach(MainTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                    }
                    .foregroundStyle(isSelected ? MoliTheme.crimson : MoliTheme.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(MoliTheme.crimsonSoft)
                                .matchedGeometryEffect(id: "dockPill", in: dockNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .liquidGlass(cornerRadius: 30, reduceTransparency: store.settings.reduceTransparency, isDark: false)
    }
}
