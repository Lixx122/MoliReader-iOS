import Foundation

enum TXTChapterParser {
    /// Smart encoding detection: UTF-8 -> UTF-16 -> GB18030 -> fallback
    static func decodeText(data: Data) -> String {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        }
        if let utf16 = String(data: data, encoding: .utf16) {
            return utf16.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        }
        let cfEnc = CFStringEncodings.GB_18030_2000
        let gbEnc = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(cfEnc.rawValue)))
        if let gb = String(data: data, encoding: gbEnc) {
            return gb.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// Anti-false-split chaptering: skips dialogue lines and overly long lines.
    static func splitChapters(text: String) -> [Chapter] {
        let pattern = #"^\s*(第[零一二三四五六七八九十百千万两0-9]+[章回节卷集部篇]|Chapter\s+[0-9]+|序章|楔子|尾声|番外).*$"#
        let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines, .caseInsensitive])
        let nsText = text as NSString
        let matches = regex?.matches(in: text, range: NSRange(location: 0, length: nsText.length)) ?? []

        var validStarts: [(title: String, location: Int, endOfHeader: Int)] = []
        for match in matches {
            let line = nsText.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
            // Anti-false-split guards: reject dialogue quotes or lines > 42 chars
            if line.count > 42 { continue }
            if line.hasPrefix("“") || line.hasPrefix("\"") || line.hasPrefix("「") { continue }
            validStarts.append((line, match.range.location, match.range.location + match.range.length))
        }

        guard !validStarts.isEmpty else {
            return [Chapter(index: 0, title: "正文", content: text.trimmingCharacters(in: .whitespacesAndNewlines), globalStartOffset: 0)]
        }

        var chapters: [Chapter] = []
        var globalCursor = 0

        if validStarts[0].location > 30 {
            let preface = nsText.substring(to: validStarts[0].location).trimmingCharacters(in: .whitespacesAndNewlines)
            if !preface.isEmpty {
                chapters.append(Chapter(index: 0, title: "前言", content: preface, globalStartOffset: globalCursor))
                globalCursor += preface.count
            }
        }

        for i in 0..<validStarts.count {
            let start = validStarts[i]
            let contentEnd = (i + 1 < validStarts.count) ? validStarts[i + 1].location : nsText.length
            let bodyRange = NSRange(location: start.endOfHeader, length: max(0, contentEnd - start.endOfHeader))
            let body = nsText.substring(with: bodyRange).trimmingCharacters(in: .whitespacesAndNewlines)
            chapters.append(Chapter(index: chapters.count, title: start.title, content: body, globalStartOffset: globalCursor))
            globalCursor += body.count
        }

        return chapters
    }

    /// Lossless global-offset migration when re-splitting chapters.
    static func migratePosition(oldGlobalOffset: Int, newChapters: [Chapter]) -> (chapterIndex: Int, charOffset: Int) {
        for ch in newChapters {
            let end = ch.globalStartOffset + ch.content.count
            if oldGlobalOffset <= end {
                return (ch.index, max(0, oldGlobalOffset - ch.globalStartOffset))
            }
        }
        if let last = newChapters.last {
            return (last.index, max(0, last.content.count - 1))
        }
        return (0, 0)
    }
}
