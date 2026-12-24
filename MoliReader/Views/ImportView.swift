import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
    @Environment(AppStore.self) private var store
    var onImported: (Book) -> Void

    @State private var showFileImporter: Bool = false
    @State private var errorMessage: String? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("导入本地书籍")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(MoliTheme.inkPrimary)
                    Text("支持 TXT（自动编码识别与防误分章）及 EPUB")
                        .font(.system(size: 13))
                        .foregroundStyle(MoliTheme.inkSecondary)
                }
                .padding(.top, 8)

                Button {
                    showFileImporter = true
                } label: {
                    VStack(spacing: 14) {
                        Image(systemName: "doc.badge.plus")
                            .font(.system(size: 40))
                            .foregroundStyle(MoliTheme.crimson)
                        Text("从“文件”App 选择 TXT / EPUB")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(MoliTheme.inkPrimary)
                        Text("纯本地解析，不上传任何数据")
                            .font(.system(size: 13))
                            .foregroundStyle(MoliTheme.inkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 44)
                    .background(MoliTheme.surfaceLight, in: RoundedRectangle(cornerRadius: 22))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22)
                            .strokeBorder(MoliTheme.crimson.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                    )
                }
                .buttonStyle(.plain)

                if let err = errorMessage {
                    Text(err)
                        .font(.system(size: 13))
                        .foregroundStyle(MoliTheme.crimson)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MoliTheme.crimsonSoft, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 100)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.plainText, UTType(filenameExtension: "epub") ?? .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                do {
                    let book = try store.importLocalBook(url: url)
                    errorMessage = nil
                    onImported(book)
                } catch {
                    errorMessage = "导入失败：\(error.localizedDescription)"
                }
            case .failure(let error):
                errorMessage = "选择文件失败：\(error.localizedDescription)"
            }
        }
    }
}
