import SwiftUI

struct BookSourceView: View {
    @Environment(AppStore.self) private var store
    @State private var showAddPanel: Bool = false
    @State private var jsonInput: String = ""
    @State private var statusMessage: String? = nil
    @State private var isPinging: Bool = false

    var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("书源管理")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundStyle(MoliTheme.inkPrimary)
                            Text("兼容 Legado 3.0 JSON · 零内置第三方源")
                                .font(.system(size: 13))
                                .foregroundStyle(MoliTheme.inkSecondary)
                        }
                        Spacer()
                        Button {
                            withAnimation(.easeOut(duration: 0.2)) { showAddPanel = true }
                        } label: {
                            Label("添加书源", systemImage: "plus")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(MoliTheme.crimson, in: Capsule())
                        }
                    }
                    .padding(.top, 8)

                    if !store.bookSources.isEmpty {
                        HStack {
                            Text("已配置 \(store.bookSources.count) 个书源")
                                .font(.system(size: 13))
                                .foregroundStyle(MoliTheme.inkSecondary)
                            Spacer()
                            Button {
                                runBatchPing()
                            } label: {
                                Label(isPinging ? "测速中..." : "批量连通性检测", systemImage: "bolt.horizontal.circle")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(MoliTheme.crimson)
                            }
                            .disabled(isPinging)
                        }
                    }

                    if let msg = statusMessage {
                        Text(msg)
                            .font(.system(size: 13))
                            .foregroundStyle(MoliTheme.crimson)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(MoliTheme.crimsonSoft, in: RoundedRectangle(cornerRadius: 12))
                    }

                    if store.bookSources.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "globe")
                                .font(.system(size: 36))
                                .foregroundStyle(MoliTheme.inkTertiary)
                            Text("尚未添加任何书源")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(MoliTheme.inkPrimary)
                            Text("墨璃阅读不预置任何第三方内容源。你可以点击右上角“添加书源”，粘贴标准 Legado 3.0 JSON 配置进行本地管理与连通性检测。")
                                .font(.system(size: 13))
                                .foregroundStyle(MoliTheme.inkSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(32)
                        .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 20))
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(store.bookSources) { src in
                                sourceRow(src)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100)
            }

            ZStack {
                if showAddPanel {
                    Color.black.opacity(0.28)
                        .ignoresSafeArea()
                        .transition(.opacity)
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.18)) { showAddPanel = false }
                        }

                    addSourceCard
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                }
            }
        }
    }

    private func sourceRow(_ src: BookSource) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(src.lastPingOK == true ? Color.green : (src.lastPingOK == false ? MoliTheme.crimson : MoliTheme.inkTertiary))
                .frame(width: 9, height: 9)

            VStack(alignment: .leading, spacing: 3) {
                Text(src.bookSourceName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MoliTheme.inkPrimary)
                Text(src.bookSourceUrl)
                    .font(.system(size: 12))
                    .foregroundStyle(MoliTheme.inkSecondary)
                    .lineLimit(1)
            }
            Spacer()
            if let ms = src.lastPingMs {
                Text("\(ms)ms")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(src.lastPingOK == true ? .green : MoliTheme.crimson)
            }
            Button {
                Task {
                    let logs = await BookSourceEngine.dryRun(source: src)
                    statusMessage = "【\(src.bookSourceName) 三步试跑】\n" + logs.joined(separator: "\n")
                }
            } label: {
                Image(systemName: "play.circle")
                    .font(.system(size: 16))
                    .foregroundStyle(MoliTheme.crimson)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("试跑书源")
            Button(role: .destructive) {
                store.bookSources.removeAll { $0.id == src.id }
                store.save()
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 15))
                    .foregroundStyle(MoliTheme.inkSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("删除书源")
        }
        .padding(14)
        .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 16))
    }

    private var addSourceCard: some View {
        VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("导入 Legado 3.0 书源 JSON")
                        .font(.system(size: 17, weight: .bold))
                    Spacer()
                    Button("关闭") {
                        withAnimation(.easeOut(duration: 0.18)) { showAddPanel = false }
                    }
                    .foregroundStyle(MoliTheme.crimson)
                }

                TextEditor(text: $jsonInput)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(height: 180)
                    .padding(8)
                    .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 12))

                HStack {
                    Button("填充示例模板") {
                        jsonInput = """
                        [{
                          "bookSourceName": "示例公开文学源",
                          "bookSourceUrl": "https://example.com",
                          "bookSourceGroup": "示例分组",
                          "searchUrl": "/search?q={{key}}"
                        }]
                        """
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(MoliTheme.inkSecondary)

                    Spacer()

                    Button("解析并保存") {
                        do {
                            let parsed = try BookSourceEngine.parseLegadoJSON(jsonInput)
                            store.bookSources.insert(contentsOf: parsed, at: 0)
                            store.save()
                            statusMessage = "成功导入 \(parsed.count) 个书源"
                            jsonInput = ""
                            showAddPanel = false
                        } catch {
                            statusMessage = "解析失败：\(error.localizedDescription)"
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(MoliTheme.crimson, in: Capsule())
                }
            }
        .padding(20)
        .liquidGlass(cornerRadius: 24, reduceTransparency: store.settings.reduceTransparency)
        .padding(.horizontal, 20)
    }

    private func runBatchPing() {
        isPinging = true
        let snapshot = store.bookSources
        Task {
            let results = await BookSourceEngine.batchPing(sources: snapshot)
            for idx in store.bookSources.indices {
                if let res = results[store.bookSources[idx].id] {
                    store.bookSources[idx].lastPingOK = res.ok
                    store.bookSources[idx].lastPingMs = res.ms
                }
            }
            store.save()
            isPinging = false
        }
    }
}
