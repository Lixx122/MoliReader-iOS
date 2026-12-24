import SwiftUI

// MARK: - Rule 5: Typography Panel (Steppers for all distances, Letter Spacing, 4 Weight Buttons, Header/Footer Y-offset)

struct TypographyPanel: View {
    @Environment(AppStore.self) private var store
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("排版与版面位置")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button("完成", action: onClose)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MoliTheme.crimson)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Theme Picker
                    HStack(spacing: 10) {
                        ForEach(ReaderTheme.allCases) { theme in
                            let selected = store.settings.theme == theme
                            Button {
                                store.settings.theme = theme
                                store.save()
                            } label: {
                                Text(theme.displayName)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(theme.textColor)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(theme.backgroundColor, in: RoundedRectangle(cornerRadius: 10))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .strokeBorder(selected ? MoliTheme.crimson : Color.gray.opacity(0.25), lineWidth: selected ? 2 : 1)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Brightness Stepper
                    stepperRow(
                        title: "阅读亮度",
                        valueText: "\(Int(store.settings.brightness * 100))%",
                        onMinus: {
                            store.settings.brightness = max(0.1, (store.settings.brightness - 0.1).rounded(toPlaces: 1))
                            UIScreen.main.brightness = CGFloat(store.settings.brightness)
                            store.save()
                        },
                        onPlus: {
                            store.settings.brightness = min(1.0, (store.settings.brightness + 0.1).rounded(toPlaces: 1))
                            UIScreen.main.brightness = CGFloat(store.settings.brightness)
                            store.save()
                        }
                    )

                    // Font Family Picker (苹方 / 宋体 / 楷体)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("字体")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ForEach(FontFamilyOption.allCases) { family in
                                let active = store.settings.fontFamily == family
                                Button {
                                    store.settings.fontFamily = family
                                    store.save()
                                } label: {
                                    Text(family.displayName)
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(active ? .white : .primary)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(active ? MoliTheme.crimson : Color.gray.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 4 Discrete Font Weight Buttons (Rule 5)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("字重")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            ForEach(FontWeightOption.allCases) { opt in
                                let active = store.settings.fontWeight == opt
                                Button {
                                    store.settings.fontWeight = opt
                                    store.save()
                                } label: {
                                    Text(opt.displayName)
                                        .font(.system(size: 13, weight: opt.swiftUIWeight))
                                        .foregroundStyle(active ? .white : .primary)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(active ? MoliTheme.crimson : Color.gray.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // All Distance Controls as - / + Stepper Buttons (Rule 5)
                    stepperRow(title: "字号", valueText: "\(Int(store.settings.fontSize)) pt",
                               onMinus: { store.settings.fontSize = max(13, store.settings.fontSize - 1); store.save() },
                               onPlus: { store.settings.fontSize = min(32, store.settings.fontSize + 1); store.save() })

                    stepperRow(title: "字距", valueText: String(format: "%.1f pt", store.settings.letterSpacing),
                               onMinus: { store.settings.letterSpacing = max(-0.6, (store.settings.letterSpacing - 0.2).rounded(toPlaces: 1)); store.save() },
                               onPlus: { store.settings.letterSpacing = min(3.0, (store.settings.letterSpacing + 0.2).rounded(toPlaces: 1)); store.save() })

                    stepperRow(title: "行距", valueText: "\(Int(store.settings.lineSpacing)) pt",
                               onMinus: { store.settings.lineSpacing = max(2, store.settings.lineSpacing - 1); store.save() },
                               onPlus: { store.settings.lineSpacing = min(24, store.settings.lineSpacing + 1); store.save() })

                    stepperRow(title: "段距", valueText: "\(Int(store.settings.paragraphSpacing)) pt",
                               onMinus: { store.settings.paragraphSpacing = max(4, store.settings.paragraphSpacing - 2); store.save() },
                               onPlus: { store.settings.paragraphSpacing = min(32, store.settings.paragraphSpacing + 2); store.save() })

                    stepperRow(title: "左右页边距", valueText: "\(Int(store.settings.horizontalMargin)) pt",
                               onMinus: { store.settings.horizontalMargin = max(12, store.settings.horizontalMargin - 2); store.save() },
                               onPlus: { store.settings.horizontalMargin = min(44, store.settings.horizontalMargin + 2); store.save() })

                    stepperRow(title: "正文上下边距", valueText: "\(Int(store.settings.verticalMargin)) pt",
                               onMinus: { store.settings.verticalMargin = max(8, store.settings.verticalMargin - 2); store.save() },
                               onPlus: { store.settings.verticalMargin = min(40, store.settings.verticalMargin + 2); store.save() })

                    Divider()

                    // Header & Footer Vertical Position Steppers (Rule 5)
                    stepperRow(title: "上方小标题栏位置", valueText: "\(Int(store.settings.headerOffsetY)) pt",
                               minusLabel: "上移", plusLabel: "下移",
                               onMinus: { store.settings.headerOffsetY = max(-6, store.settings.headerOffsetY - 2); store.save() },
                               onPlus: { store.settings.headerOffsetY = min(28, store.settings.headerOffsetY + 2); store.save() })

                    stepperRow(title: "下方信息栏位置", valueText: "\(Int(store.settings.footerOffsetY)) pt",
                               minusLabel: "上移", plusLabel: "下移",
                               onMinus: { store.settings.footerOffsetY = max(-6, store.settings.footerOffsetY - 2); store.save() },
                               onPlus: { store.settings.footerOffsetY = min(28, store.settings.footerOffsetY + 2); store.save() })
                }
            }
            .frame(maxHeight: 420)
        }
        .padding(18)
        .liquidGlass(cornerRadius: 26, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }

    private func stepperRow(
        title: String,
        valueText: String,
        minusLabel: String = "−",
        plusLabel: String = "+",
        onMinus: @escaping () -> Void,
        onPlus: @escaping () -> Void
    ) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .medium))
            Spacer()
            Button(action: onMinus) {
                Text(minusLabel)
                    .font(.system(size: 13, weight: .bold))
                    .frame(minWidth: 44, minHeight: 34)
                    .background(Color.gray.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)

            Text(valueText)
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .frame(width: 58)

            Button(action: onPlus) {
                Text(plusLabel)
                    .font(.system(size: 13, weight: .bold))
                    .frame(minWidth: 44, minHeight: 34)
                    .background(MoliTheme.crimsonSoft, in: RoundedRectangle(cornerRadius: 9))
                    .foregroundStyle(MoliTheme.crimson)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Rule 6: Reader Prefs Panel (Bottom "设置" Button)

struct ReaderPrefsPanel: View {
    @Environment(AppStore.self) private var store
    var onClose: () -> Void

    var body: some View {
        @Bindable var bindableStore = store
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("阅读设置")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button("完成", action: onClose)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MoliTheme.crimson)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("翻页方式")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(PageTurnMode.allCases) { mode in
                        let active = store.settings.pageTurnMode == mode
                        Button {
                            store.settings.pageTurnMode = mode
                            store.save()
                        } label: {
                            Text(mode.displayName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(active ? .white : .primary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                                .background(active ? MoliTheme.crimson : Color.gray.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("点击热区")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                ForEach(TapZoneMode.allCases) { zone in
                    let active = store.settings.tapZoneMode == zone
                    Button {
                        store.settings.tapZoneMode = zone
                        store.save()
                    } label: {
                        HStack {
                            Text(zone.displayName)
                                .font(.system(size: 13))
                            Spacer()
                            if active {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(MoliTheme.crimson)
                            }
                        }
                        .padding(10)
                        .background(Color.gray.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }
            }

            Toggle("显示上方小标题栏", isOn: $bindableStore.settings.showHeader)
                .onChange(of: store.settings.showHeader) { _, _ in store.save() }
            Toggle("显示下方页码与进度栏", isOn: $bindableStore.settings.showFooter)
                .onChange(of: store.settings.showFooter) { _, _ in store.save() }
            Toggle("降低玻璃透明度（无障碍）", isOn: $bindableStore.settings.reduceTransparency)
                .onChange(of: store.settings.reduceTransparency) { _, _ in store.save() }
            Toggle("减弱翻页与界面动效", isOn: $bindableStore.settings.reduceMotion)
                .onChange(of: store.settings.reduceMotion) { _, _ in store.save() }
        }
        .padding(18)
        .liquidGlass(cornerRadius: 26, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

// MARK: - TOC & Bookmarks Panel

struct TOCPanel: View {
    @Environment(AppStore.self) private var store
    let book: Book
    let currentChapterIndex: Int
    var onSelectChapter: (Int) -> Void
    var onSelectBookmark: (Bookmark) -> Void
    var onClose: () -> Void

    @State private var tab: Int = 0

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Picker("", selection: $tab) {
                    Text("目录 (\(book.chapters.count))").tag(0)
                    Text("书签").tag(1)
                }
                .pickerStyle(.segmented)
                Button("关闭", action: onClose)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MoliTheme.crimson)
                    .padding(.leading, 8)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if tab == 0 {
                            ForEach(book.chapters) { ch in
                                Button {
                                    onSelectChapter(ch.index)
                                } label: {
                                    HStack {
                                        Text(ch.title)
                                            .font(.system(size: 14, weight: ch.index == currentChapterIndex ? .bold : .regular))
                                            .foregroundStyle(ch.index == currentChapterIndex ? MoliTheme.crimson : .primary)
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 8)
                                }
                                .buttonStyle(.plain)
                                .id(ch.index)
                                Divider()
                            }
                        } else {
                        let bookMarks = store.bookmarks.filter { $0.bookId == book.id }
                        if bookMarks.isEmpty {
                            Text("本书暂无书签，点击右上角书签图标即可添加")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 30)
                        } else {
                            ForEach(bookMarks) { bm in
                                Button {
                                    onSelectBookmark(bm)
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(bm.chapterTitle)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(MoliTheme.crimson)
                                        Text(bm.excerpt)
                                            .font(.system(size: 12))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 8)
                                }
                                .buttonStyle(.plain)
                                Divider()
                            }
                        }
                        }
                    }
                }
                .onAppear {
                    if tab == 0 {
                        proxy.scrollTo(currentChapterIndex, anchor: .center)
                    }
                }
            }
            .frame(maxHeight: 380)
        }
        .padding(18)
        .liquidGlass(cornerRadius: 26, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

// MARK: - Replace Rules Panel (Moved into Three-dot Menu per Rule 4)

struct ReplaceRulesPanel: View {
    @Environment(AppStore.self) private var store
    let bookId: UUID
    var onClose: () -> Void

    @State private var name: String = ""
    @State private var pattern: String = ""
    @State private var replacement: String = ""
    @State private var isRegex: Bool = false
    @State private var ttsOnly: Bool = false

    var body: some View {
        @Bindable var bindableStore = store
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("文字净化与替换")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button("完成", action: onClose)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MoliTheme.crimson)
            }

            HStack(spacing: 8) {
                TextField("规则名", text: $name)
                    .textFieldStyle(.roundedBorder)
                TextField("匹配文本", text: $pattern)
                    .textFieldStyle(.roundedBorder)
                TextField("替换为", text: $replacement)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Toggle("正则", isOn: $isRegex).labelsHidden()
                Text("正则").font(.system(size: 12))
                Toggle("仅听书", isOn: $ttsOnly).labelsHidden()
                Text("仅听书").font(.system(size: 12))
                Spacer()
                Button("添加规则") {
                    guard !pattern.isEmpty else { return }
                    let rule = ReplaceRule(
                        name: name.isEmpty ? pattern : name,
                        pattern: pattern,
                        replacement: replacement,
                        isRegex: isRegex,
                        isEnabled: true,
                        ttsOnly: ttsOnly
                    )
                    store.replaceRules.insert(rule, at: 0)
                    store.save()
                    name = ""; pattern = ""; replacement = ""
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(MoliTheme.crimson, in: Capsule())
            }

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach($bindableStore.replaceRules) { $rule in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rule.name)
                                    .font(.system(size: 13, weight: .semibold))
                                Text("\(rule.pattern) → \(rule.replacement.isEmpty ? "（删除）" : rule.replacement)\(rule.ttsOnly ? " · 仅听书" : "")")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Toggle("", isOn: $rule.isEnabled)
                                .labelsHidden()
                                .onChange(of: rule.isEnabled) { _, _ in store.save() }
                        }
                        .padding(10)
                        .background(Color.gray.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
            .frame(maxHeight: 220)
        }
        .padding(18)
        .liquidGlass(cornerRadius: 26, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

// MARK: - In-Book Search Panel

struct InBookSearchPanel: View {
    @Environment(AppStore.self) private var store
    let book: Book
    var onJump: (Int, Int) -> Void
    var onClose: () -> Void

    @State private var query: String = ""

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                TextField("在《\(book.title)》中搜索...", text: $query)
                    .textFieldStyle(.roundedBorder)
                Button("关闭", action: onClose)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MoliTheme.crimson)
            }

            let matches = FullTextSearchEngine.search(query: query, in: [book], limit: 50)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(matches) { m in
                        Button {
                            onJump(m.chapterIndex, m.charOffset)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(m.chapterTitle)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(MoliTheme.crimson)
                                Text(m.snippet)
                                    .font(.system(size: 13))
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(Color.gray.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxHeight: 300)
        }
        .padding(18)
        .liquidGlass(cornerRadius: 26, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

// MARK: - Book Info Panel

struct BookInfoPanel: View {
    @Environment(AppStore.self) private var store
    let book: Book
    let chapter: Chapter
    var onClose: () -> Void

    var body: some View {
        @Bindable var bindableStore = store
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("书籍详情与分章")
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                Button("关闭", action: onClose)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MoliTheme.crimson)
            }
            Text("书名：\(book.title)").font(.system(size: 14))
            Text("作者：\(book.author)").font(.system(size: 14))
            Text("格式：\(book.format) · 共 \(book.chapters.count) 章 · 约 \(book.totalChars) 字")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
            Text("当前章节：\(chapter.title)")
                .font(.system(size: 13))
                .foregroundStyle(MoliTheme.crimson)
        }
        .padding(18)
        .liquidGlass(cornerRadius: 26, reduceTransparency: store.settings.reduceTransparency, isDark: store.settings.theme.isDark)
        .padding(.horizontal, 12)
        .padding(.bottom, 12)
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let divisor = pow(10.0, Double(places))
        return (self * divisor).rounded() / divisor
    }
}
