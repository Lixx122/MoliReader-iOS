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
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    let bookId: UUID
    var onClose: () -> Void
    var onOpenBookSources: () -> Void

    @State private var showHUD: Bool = false
    @State private var activePanel: ReaderActivePanel = .none
    @State private var chapterIndex: Int = 0
    @State private var pageIndex: Int = 0
    @State private var pages: [PageSlice] = []
    @State private var canvasSize: CGSize = .zero

    // Interruptible Cover Slide state (ONLY affects middle prose viewport)
    @State private var dragTranslationX: CGFloat = 0
    @State private var isDragging: Bool = false
    @State private var transitionOverText: String? = nil
    @State private var transitionUnderText: String? = nil
    @State private var transitionOverOffsetX: CGFloat = 0
    @State private var pendingCommit: (chapter: Int, page: Int, pages: [PageSlice])? = nil
    @State private var animationGen: Int = 0
    @State private var cachedChapterPages: [Int: [PageSlice]] = [:]
    @State private var panelDragY: CGFloat = 0

    @State private var tts = OfflineTTSEngine()
    @State private var readingTimer: Timer? = nil

    private var effectiveReduceMotion: Bool {
        store.settings.reduceMotion || systemReduceMotion
    }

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
                    // Static Top Title Bar — NEVER moves during page turns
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

                    // Middle Prose Area ONLY — strictly clipped so page turns stay inside content zone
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
                                .onTapGesture { toggleHUD() }
                            } else {
                                paginatedStage(size: geo.size)
                            }
                        }
                        .clipped()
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

                    // Static Bottom Info Bar — NEVER moves during page turns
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

            // TTS Floating Capsule
            if tts.isSpeaking {
                VStack {
                    Spacer()
                    ttsCapsule
                        .padding(.bottom, showHUD ? 96 : 26)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // L2 Liquid Glass Reader HUD — Directional slide from Top & Bottom (aligned with reference video)
            if showHUD, let book, let chapter = currentChapter {
                VStack {
                    readerTopBar(book: book, chapter: chapter)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    Spacer()
                    readerBottomBar
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }

            // Rule 2: Non-scaling 1:1 Overlays with smooth backdrop fade + directional/anchored panel transitions
            if let book, let chapter = currentChapter {
                panelOverlayLayer(book: book, chapter: chapter)
            }
        }
        .preferredColorScheme(store.settings.theme.isDark ? .dark : .light)
        .statusBarHidden(!showHUD)
        .onAppear {
            if let b = book {
                chapterIndex = min(max(0, b.currentChapterIndex), max(0, b.chapters.count - 1))
            }
            tts.onChapterFinished = { advanceToNextChapterAndSpeak() }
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

    // MARK: - Paginated Stage (Video-Aligned Cover Slide for BOTH Drag & Tap + Interruptible Rapid Tap)

    private func paginatedStage(size: CGSize) -> some View {
        let currentText = pages.indices.contains(pageIndex) ? pages[pageIndex].text : ""
        let nextTarget = resolveAdjacentPage(delta: 1)
        let prevTarget = resolveAdjacentPage(delta: -1)

        return ZStack {
            if let overText = transitionOverText, let underText = transitionUnderText {
                // Active Cover Slide animation (triggered by Tap OR Drag release)
                pageTextView(underText)
                    .background(store.settings.theme.backgroundColor)

                pageTextView(overText)
                    .background(store.settings.theme.backgroundColor)
                    .shadow(color: .black.opacity(0.22), radius: 14, x: 8, y: 0)
                    .offset(x: transitionOverOffsetX)
            } else if isDragging && (store.settings.pageTurnMode == .coverSlide || store.settings.pageTurnMode == .slide) {
                if dragTranslationX < 0 {
                    // Dragging LEFT -> Next page sits stationary underneath; current page slides left on top
                    if let nextTarget {
                        pageTextView(nextTarget.text)
                            .background(store.settings.theme.backgroundColor)
                    }
                    pageTextView(currentText)
                        .background(store.settings.theme.backgroundColor)
                        .shadow(color: .black.opacity(0.22), radius: 14, x: 8, y: 0)
                        .offset(x: nextTarget != nil ? dragTranslationX : dragTranslationX * 0.25)
                } else if dragTranslationX > 0 {
                    // Dragging RIGHT -> Current page sits stationary underneath; previous page slides in from left on top
                    pageTextView(currentText)
                        .background(store.settings.theme.backgroundColor)

                    if let prevTarget {
                        pageTextView(prevTarget.text)
                            .background(store.settings.theme.backgroundColor)
                            .shadow(color: .black.opacity(0.22), radius: 14, x: 8, y: 0)
                            .offset(x: -size.width + dragTranslationX)
                    } else {
                        pageTextView(currentText)
                            .background(store.settings.theme.backgroundColor)
                            .offset(x: dragTranslationX * 0.25)
                    }
                } else {
                    pageTextView(currentText)
                        .background(store.settings.theme.backgroundColor)
                }
            } else {
                // Idle resting page
                pageTextView(currentText)
                    .background(store.settings.theme.backgroundColor)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    guard store.settings.pageTurnMode == .coverSlide || store.settings.pageTurnMode == .slide else { return }
                    if pendingCommit != nil { commitPendingImmediately() }
                    isDragging = true
                    dragTranslationX = value.translation.width
                }
                .onEnded { value in
                    guard isDragging else { return }
                    let tx = value.translation.width
                    let predicted = value.predictedEndTranslation.width
                    let threshold: CGFloat = 52

                    if (predicted < -threshold || tx < -threshold), nextTarget != nil {
                        isDragging = false
                        dragTranslationX = 0
                        startCoverSlide(delta: 1, stageWidth: size.width, initialDragX: tx)
                    } else if (predicted > threshold || tx > threshold), prevTarget != nil {
                        isDragging = false
                        dragTranslationX = 0
                        startCoverSlide(delta: -1, stageWidth: size.width, initialDragX: tx)
                    } else {
                        // Smooth spring snap-back when drag is cancelled
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.92)) {
                            dragTranslationX = 0
                        }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                            if self.dragTranslationX == 0 { self.isDragging = false }
                        }
                    }
                }
        )
        .onTapGesture { location in
            handleTap(at: location, in: size)
        }
    }

    private func resolveAdjacentPage(delta: Int) -> (chapter: Int, page: Int, pages: [PageSlice], text: String)? {
        guard let book else { return nil }
        let nextIdx = pageIndex + delta
        if nextIdx >= 0 && nextIdx < pages.count {
            return (chapterIndex, nextIdx, pages, pages[nextIdx].text)
        } else if nextIdx >= pages.count && chapterIndex + 1 < book.chapters.count {
            let nextChIdx = chapterIndex + 1
            let nextPages = cachedChapterPages[nextChIdx]
                ?? PaginationEngine.paginate(text: displayText(for: book.chapters[nextChIdx]), size: canvasSize, settings: store.settings)
            return (nextChIdx, 0, nextPages, nextPages.first?.text ?? "")
        } else if nextIdx < 0 && chapterIndex - 1 >= 0 {
            let prevChIdx = chapterIndex - 1
            let prevPages = cachedChapterPages[prevChIdx]
                ?? PaginationEngine.paginate(text: displayText(for: book.chapters[prevChIdx]), size: canvasSize, settings: store.settings)
            let lastIdx = max(0, prevPages.count - 1)
            return (prevChIdx, lastIdx, prevPages, prevPages.indices.contains(lastIdx) ? prevPages[lastIdx].text : "")
        }
        return nil
    }

    private func commitPendingImmediately() {
        animationGen += 1
        if let pending = pendingCommit {
            let chapterChanged = pending.chapter != chapterIndex
            chapterIndex = pending.chapter
            pages = pending.pages
            pageIndex = pending.page
            store.updateProgress(bookId: bookId, chapterIndex: chapterIndex, charOffset: currentCharOffset(), pageTurnDelta: 1)
            if chapterChanged { prefetchAdjacentChapters() }
        }
        pendingCommit = nil
        transitionOverText = nil
        transitionUnderText = nil
        transitionOverOffsetX = 0
    }

    /// Unified Cover Slide animation for BOTH Tap and Drag release — 100% interruptible on rapid taps!
    private func startCoverSlide(delta: Int, stageWidth: CGFloat, initialDragX: CGFloat = 0) {
        // If user taps rapidly mid-animation, commit in-flight page immediately so zero taps are ever dropped
        if pendingCommit != nil {
            commitPendingImmediately()
        }

        guard let target = resolveAdjacentPage(delta: delta) else { return }

        if effectiveReduceMotion || store.settings.pageTurnMode == .none {
            chapterIndex = target.chapter
            pages = target.pages
            pageIndex = target.page
            store.updateProgress(bookId: bookId, chapterIndex: chapterIndex, charOffset: currentCharOffset(), pageTurnDelta: 1)
            return
        }

        let currentText = pages.indices.contains(pageIndex) ? pages[pageIndex].text : ""
        animationGen += 1
        let myGen = animationGen
        pendingCommit = (target.chapter, target.page, target.pages)

        if delta > 0 {
            // Next page: current page on top slides left (initialDragX -> -stageWidth)
            transitionOverText = currentText
            transitionUnderText = target.text
            transitionOverOffsetX = initialDragX
            withAnimation(.spring(response: 0.24, dampingFraction: 1.0)) {
                transitionOverOffsetX = -stageWidth
            }
        } else {
            // Prev page: previous page on top slides in from left (-stageWidth + initialDragX -> 0)
            transitionOverText = target.text
            transitionUnderText = currentText
            transitionOverOffsetX = -stageWidth + initialDragX
            withAnimation(.spring(response: 0.24, dampingFraction: 1.0)) {
                transitionOverOffsetX = 0
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.23) {
            guard self.animationGen == myGen else { return }
            self.commitPendingImmediately()
        }
    }

    private func pageTextView(_ text: String) -> some View {
        CoreTextPageView(text: text, settings: store.settings)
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
                startCoverSlide(delta: -1, stageWidth: size.width)
            } else if yRatio < 0.35 && xRatio >= 0.28 && xRatio <= 0.72 {
                toggleHUD()
            } else {
                startCoverSlide(delta: 1, stageWidth: size.width)
            }
        } else {
            if xRatio < 0.30 {
                startCoverSlide(delta: -1, stageWidth: size.width)
            } else if xRatio > 0.70 {
                startCoverSlide(delta: 1, stageWidth: size.width)
            } else {
                toggleHUD()
            }
        }
    }

    private func toggleHUD() {
        let anim: Animation? = effectiveReduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.98)
        withAnimation(anim) {
            showHUD.toggle()
            if !showHUD { activePanel = .none }
        }
    }

    private func setPanel(_ panel: ReaderActivePanel) {
        let anim: Animation? = effectiveReduceMotion
            ? nil
            : (panel == .moreMenu ? .easeOut(duration: 0.16) : .spring(response: 0.28, dampingFraction: 0.96))
        withAnimation(anim) {
            activePanel = panel
        }
    }

    // MARK: - Top & Bottom Liquid Glass HUD

    private func readerTopBar(book: Book, chapter: Chapter) -> some View {
        HStack(spacing: 4) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityLabel("返回书架")

            VStack(alignment: .leading, spacing: 1) {
                Text(book.title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                Text(chapter.title)
                    .font(.system(size: 11))
                    .opacity(0.65)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button { setPanel(.inBookSearch) } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityLabel("书内全文搜索")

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
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityLabel(tts.isSpeaking ? "停止听书" : "开始离线听书")

            let bookmarked = store.isBookmarked(bookId: bookId, chapterIndex: chapterIndex, charOffset: currentCharOffset())
            Button {
                let excerpt = pages.indices.contains(pageIndex) ? pages[pageIndex].text : chapter.title
                store.toggleBookmark(book: book, chapter: chapter, charOffset: currentCharOffset(), excerpt: excerpt)
            } label: {
                Image(systemName: bookmarked ? "bookmark.fill" : "bookmark")
                    .font(.system(size: 16))
                    .foregroundStyle(bookmarked ? MoliTheme.crimson : .primary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityLabel(bookmarked ? "移除书签" : "添加书签")

            Button {
                setPanel(activePanel == .moreMenu ? .none : .moreMenu)
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(TactileButtonStyle())
            .accessibilityLabel("更多选项菜单")
        }
        .foregroundStyle(store.settings.theme.isDark ? .white : MoliTheme.inkPrimary)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .liquidGlass(cornerRadius: 24, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    private var readerBottomBar: some View {
        HStack(spacing: 4) {
            hudBottomButton(icon: "list.bullet", title: "目录") { setPanel(.toc) }
            hudBottomButton(
                icon: store.settings.theme.isDark ? "sun.max" : "moon",
                title: store.settings.theme.isDark ? "日间" : "暗夜"
            ) {
                withAnimation(.easeOut(duration: 0.20)) {
                    store.settings.theme = store.settings.theme.isDark ? .pureWhite : .inkBlack
                }
                store.save()
            }
            hudBottomButton(icon: "textformat.size", title: "排版") { setPanel(.typography) }
            hudBottomButton(icon: "gearshape", title: "设置") { setPanel(.readerPrefs) }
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
        .buttonStyle(TactileButtonStyle())
        .accessibilityLabel(title)
    }

    // MARK: - TTS Floating Capsule

    private var ttsCapsule: some View {
        HStack(spacing: 10) {
            Button { tts.togglePause() } label: {
                Image(systemName: tts.isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(MoliTheme.crimson)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel(tts.isPaused ? "继续朗读" : "暂停朗读")

            Text(tts.sleepRemainingText.map { "定时 \($0)" } ?? String(format: "%.1f×", tts.rate * 2.0))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())

            Button("−") {
                store.settings.ttsRate = max(0.35, store.settings.ttsRate - 0.05)
                store.save()
                if let book, let ch = currentChapter {
                    let ttsText = TextReplacementPipeline.apply(text: ch.content, rules: store.replaceRules, bookId: bookId, pass: .tts)
                    tts.start(text: ttsText, title: ch.title, author: book.title, rate: store.settings.ttsRate)
                }
            }
            .font(.system(size: 13, weight: .bold))
            .frame(width: 28, height: 28)

            Button("+") {
                store.settings.ttsRate = min(0.65, store.settings.ttsRate + 0.05)
                store.save()
                if let book, let ch = currentChapter {
                    let ttsText = TextReplacementPipeline.apply(text: ch.content, rules: store.replaceRules, bookId: bookId, pass: .tts)
                    tts.start(text: ttsText, title: ch.title, author: book.title, rate: store.settings.ttsRate)
                }
            }
            .font(.system(size: 13, weight: .bold))
            .frame(width: 28, height: 28)

            Menu {
                Button("15 分钟后停止") { tts.setSleepTimer(minutes: 15) }
                Button("30 分钟后停止") { tts.setSleepTimer(minutes: 30) }
                Button("60 分钟后停止") { tts.setSleepTimer(minutes: 60) }
                Button("取消定时") { tts.cancelSleepTimer() }
            } label: {
                Image(systemName: "timer")
                    .font(.system(size: 14))
                    .foregroundStyle(MoliTheme.crimson)
                    .frame(width: 30, height: 30)
            }
            .accessibilityLabel("睡眠定时")

            Button { tts.stop() } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
            }
            .accessibilityLabel("关闭听书")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlass(cornerRadius: 24, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
    }

    // MARK: - Non-scaling 1:1 Overlays with Independent Backdrop Fade & Directional Panel Slide

    @ViewBuilder
    private func panelOverlayLayer(book: Book, chapter: Chapter) -> some View {
        ZStack(alignment: activePanel == .moreMenu ? .topTrailing : .bottom) {
            if activePanel != .none {
                Color.black.opacity(activePanel == .moreMenu ? 0.12 : 0.30)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .onTapGesture { setPanel(.none) }
            }

            if activePanel == .moreMenu {
                VStack(alignment: .leading, spacing: 2) {
                    moreMenuRow(icon: "wand.and.stars", title: "文字净化与替换") { setPanel(.replaceRules) }
                    moreMenuRow(icon: "arrow.clockwise", title: "刷新重排本章") {
                        repaginate(anchorOffset: currentCharOffset())
                        setPanel(.none)
                    }
                    moreMenuRow(icon: "info.circle", title: "书籍详情与分章") { setPanel(.bookInfo) }
                    moreMenuRow(icon: "globe", title: "换源与书源管理") {
                        setPanel(.none)
                        onOpenBookSources()
                    }
                }
                .padding(8)
                .frame(width: 215)
                .liquidGlass(cornerRadius: 18, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
                .padding(.top, 66)
                .padding(.trailing, 14)
                .transition(.scale(scale: 0.94, anchor: .topTrailing).combined(with: .opacity))
            }

            if activePanel == .typography {
                draggableBottomSheet { TypographyPanel(onClose: { setPanel(.none) }) }
            }

            if activePanel == .readerPrefs {
                draggableBottomSheet { ReaderPrefsPanel(onClose: { setPanel(.none) }) }
            }

            if activePanel == .toc {
                draggableBottomSheet {
                    TOCPanel(book: book, currentChapterIndex: chapterIndex, onSelectChapter: { idx in
                        chapterIndex = idx
                        repaginate(anchorOffset: 0)
                        store.updateProgress(bookId: bookId, chapterIndex: idx, charOffset: 0)
                        setPanel(.none)
                    }, onSelectBookmark: { bm in
                        chapterIndex = bm.chapterIndex
                        repaginate(anchorOffset: bm.charOffset)
                        setPanel(.none)
                    }, onClose: { setPanel(.none) })
                }
            }

            if activePanel == .replaceRules {
                draggableBottomSheet {
                    ReplaceRulesPanel(bookId: bookId, onClose: {
                        repaginate(anchorOffset: currentCharOffset())
                        setPanel(.none)
                    })
                }
            }

            if activePanel == .inBookSearch {
                draggableBottomSheet {
                    InBookSearchPanel(book: book, onJump: { chIdx, offset in
                        chapterIndex = chIdx
                        repaginate(anchorOffset: offset)
                        setPanel(.none)
                    }, onClose: { setPanel(.none) })
                }
            }

            if activePanel == .bookInfo {
                draggableBottomSheet { BookInfoPanel(book: book, chapter: chapter, onClose: { setPanel(.none) }) }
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
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(TactileButtonStyle(scale: 0.98))
    }

    // MARK: - Helpers

    private func displayText(for chapter: Chapter) -> String {
        TextReplacementPipeline.apply(text: chapter.content, rules: store.replaceRules, bookId: bookId, pass: .display)
    }

    private func currentCharOffset() -> Int {
        guard pages.indices.contains(pageIndex) else { return 0 }
        return pages[pageIndex].range.location
    }

    private func draggableBottomSheet<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.secondary.opacity(0.45))
                .frame(width: 36, height: 4)
                .padding(.top, 8)
                .padding(.bottom, 4)
            content()
        }
        .offset(y: max(0, panelDragY))
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    if value.translation.height > 0 {
                        panelDragY = value.translation.height
                    }
                }
                .onEnded { value in
                    if value.translation.height > 75 || value.predictedEndTranslation.height > 140 {
                        panelDragY = 0
                        setPanel(.none)
                    } else {
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.92)) {
                            panelDragY = 0
                        }
                    }
                }
        )
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func repaginate(anchorOffset: Int) {
        guard let chapter = currentChapter, canvasSize.width > 40, canvasSize.height > 60 else { return }
        let text = displayText(for: chapter)
        let newPages = PaginationEngine.paginate(text: text, size: canvasSize, settings: store.settings)
        pages = newPages
        cachedChapterPages = [chapterIndex: newPages]
        if anchorOffset == Int.max {
            pageIndex = max(0, newPages.count - 1)
        } else {
            pageIndex = PaginationEngine.pageIndex(forCharOffset: anchorOffset, in: newPages)
        }
        prefetchAdjacentChapters()
    }

    /// 3-chapter sliding window async pre-cache for 0ms cross-chapter turns
    private func prefetchAdjacentChapters() {
        guard let book, canvasSize.width > 40, canvasSize.height > 60 else { return }
        let targets = [chapterIndex - 1, chapterIndex + 1].filter { book.chapters.indices.contains($0) }
        let size = canvasSize
        let settings = store.settings
        let rules = store.replaceRules
        let bId = bookId

        for idx in targets where cachedChapterPages[idx] == nil {
            let raw = book.chapters[idx].content
            Task.detached(priority: .userInitiated) {
                let text = TextReplacementPipeline.apply(text: raw, rules: rules, bookId: bId, pass: .display)
                let computed = PaginationEngine.paginate(text: text, size: size, settings: settings)
                await MainActor.run {
                    self.cachedChapterPages[idx] = computed
                }
            }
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
