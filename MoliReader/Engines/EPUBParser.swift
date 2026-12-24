import Foundation

enum EPUBParser {
    /// Lightweight local EPUB text extractor (strips XHTML/XML tags cleanly).
    static func parse(data: Data, fallbackTitle: String) -> [Chapter] {
        // Attempt UTF-8 scan of readable XHTML segments inside EPUB container
        let raw = String(decoding: data, as: UTF8.self)
        let stripped = stripHTMLTags(raw)
        let cleaned = stripped
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count > 4 }
            .joined(separator: "\n\n")

        if cleaned.isEmpty {
            return [
                Chapter(
                    index: 0,
                    title: fallbackTitle,
                    content: "已导入 EPUB 文件（\(fallbackTitle)）。当前版本支持直接解析未压缩文本段；如为高压缩流式 EPUB，建议转换为 TXT 后导入以获得最佳分章与排版体验。",
                    globalStartOffset: 0
                )
            ]
        }
        return TXTChapterParser.splitChapters(text: cleaned)
    }

    private static func stripHTMLTags(_ input: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "<[^>]+>", options: []) else {
            return input
        }
        let range = NSRange(location: 0, length: (input as NSString).length)
        return regex.stringByReplacingMatches(in: input, range: range, withTemplate: "\n")
    }
}
