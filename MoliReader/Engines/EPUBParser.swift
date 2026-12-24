import Foundation
import Compression

enum EPUBParser {
    /// Zero-dependency ZIP + OPF + XHTML EPUB parser using Apple's native Compression framework.
    static func parse(data: Data, fallbackTitle: String) -> [Chapter] {
        let entries = unzipEntries(data: data)
        if !entries.isEmpty {
            // 1. Locate OPF path via META-INF/container.xml
            let opfPath = findOPFPath(in: entries)
            let opfDir = opfPath.map { ($0 as NSString).deletingLastPathComponent } ?? ""

            // 2. Parse spine HTML paths from OPF if available
            var htmlPaths: [String] = []
            if let opfPath, let opfData = entries[opfPath], let opfStr = String(data: opfData, encoding: .utf8) {
                htmlPaths = parseSpinePaths(opfXML: opfStr, baseDir: opfDir)
            }

            // Fallback: sorted .xhtml/.html entries
            if htmlPaths.isEmpty {
                htmlPaths = entries.keys
                    .filter { $0.lowercased().hasSuffix(".xhtml") || $0.lowercased().hasSuffix(".html") || $0.lowercased().hasSuffix(".htm") }
                    .sorted()
            }

            var chapters: [Chapter] = []
            var globalCursor = 0
            for path in htmlPaths {
                guard let htmlData = entries[path], let html = String(data: htmlData, encoding: .utf8) else { continue }
                let title = extractTitle(from: html) ?? "第 \(chapters.count + 1) 章"
                let body = cleanXHTMLBody(html)
                guard body.count > 10 else { continue }
                chapters.append(Chapter(index: chapters.count, title: title, content: body, globalStartOffset: globalCursor))
                globalCursor += body.count
            }
            if !chapters.isEmpty {
                return chapters
            }
        }

        // Fallback for plain/uncompressed text
        let raw = String(decoding: data, as: UTF8.self)
        let cleaned = cleanXHTMLBody(raw)
        if !cleaned.isEmpty {
            return TXTChapterParser.splitChapters(text: cleaned)
        }
        return [Chapter(index: 0, title: fallbackTitle, content: "未能从 \(fallbackTitle) 提取到可读正文。", globalStartOffset: 0)]
    }

    // MARK: - Lightweight ZIP Local-Header Reader (Stored + Deflate-Raw via Compression)

    private static func unzipEntries(data: Data) -> [String: Data] {
        var result: [String: Data] = [:]
        let bytes = [UInt8](data)
        let count = bytes.count
        var offset = 0

        func u16(_ i: Int) -> Int { Int(bytes[i]) | (Int(bytes[i + 1]) << 8) }
        func u32(_ i: Int) -> Int {
            Int(bytes[i]) | (Int(bytes[i + 1]) << 8) | (Int(bytes[i + 2]) << 16) | (Int(bytes[i + 3]) << 24)
        }

        while offset + 30 <= count {
            // Local file header signature: 0x04034b50
            if bytes[offset] != 0x50 || bytes[offset + 1] != 0x4B || bytes[offset + 2] != 0x03 || bytes[offset + 3] != 0x04 {
                break
            }
            let method = u16(offset + 8)
            let compSize = u32(offset + 18)
            let uncompSize = u32(offset + 22)
            let nameLen = u16(offset + 26)
            let extraLen = u16(offset + 28)

            let nameStart = offset + 30
            let dataStart = nameStart + nameLen + extraLen
            let dataEnd = dataStart + compSize
            guard dataStart <= count, dataEnd <= count, compSize >= 0 else { break }

            let name = String(bytes: bytes[nameStart..<(nameStart + nameLen)], encoding: .utf8) ?? ""
            if !name.hasSuffix("/") && compSize > 0 {
                let slice = Data(bytes[dataStart..<dataEnd])
                if method == 0 {
                    result[name] = slice
                } else if method == 8 {
                    if let inflated = inflateRaw(slice, expectedSize: max(uncompSize, compSize * 4)) {
                        result[name] = inflated
                    }
                }
            }
            offset = dataEnd
        }
        return result
    }

    private static func inflateRaw(_ compressed: Data, expectedSize: Int) -> Data? {
        let cap = max(expectedSize + 1024, 65536)
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: cap)
        defer { dst.deallocate() }
        let decodedSize = compressed.withUnsafeBytes { srcBuf -> Int in
            guard let srcPtr = srcBuf.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(dst, cap, srcPtr, compressed.count, nil, COMPRESSION_ZLIB)
        }
        guard decodedSize > 0 else { return nil }
        return Data(bytes: dst, count: decodedSize)
    }

    private static func findOPFPath(in entries: [String: Data]) -> String? {
        guard let data = entries["META-INF/container.xml"],
              let xml = String(data: data, encoding: .utf8),
              let regex = try? NSRegularExpression(pattern: #"full-path="([^"]+)""#),
              let m = regex.firstMatch(in: xml, range: NSRange(location: 0, length: (xml as NSString).length)) else {
            return entries.keys.first { $0.lowercased().hasSuffix(".opf") }
        }
        return (xml as NSString).substring(with: m.range(at: 1))
    }

    private static func parseSpinePaths(opfXML: String, baseDir: String) -> [String] {
        var idToHref: [String: String] = [:]
        let ns = opfXML as NSString
        if let itemRegex = try? NSRegularExpression(pattern: #"<item\s+[^>]*id="([^"]+)"[^>]*href="([^"]+)""#) {
            for m in itemRegex.matches(in: opfXML, range: NSRange(location: 0, length: ns.length)) {
                idToHref[ns.substring(with: m.range(at: 1))] = ns.substring(with: m.range(at: 2))
            }
        }
        var paths: [String] = []
        if let refRegex = try? NSRegularExpression(pattern: #"<itemref\s+[^>]*idref="([^"]+)""#) {
            for m in refRegex.matches(in: opfXML, range: NSRange(location: 0, length: ns.length)) {
                let idref = ns.substring(with: m.range(at: 1))
                if let href = idToHref[idref] {
                    let full = baseDir.isEmpty ? href : "\(baseDir)/\(href)"
                    paths.append(full)
                }
            }
        }
        return paths
    }

    private static func extractTitle(from html: String) -> String? {
        let ns = html as NSString
        for tag in ["h1", "h2", "title"] {
            if let regex = try? NSRegularExpression(pattern: "<\(tag)[^>]*>(.*?)</\(tag)>", options: [.caseInsensitive, .dotMatchesLineSeparators]),
               let m = regex.firstMatch(in: html, range: NSRange(location: 0, length: ns.length)) {
                let raw = ns.substring(with: m.range(at: 1))
                let clean = raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty && clean.count <= 48 { return clean }
            }
        }
        return nil
    }

    private static func cleanXHTMLBody(_ html: String) -> String {
        var s = html
        // Remove head/style/script blocks
        s = s.replacingOccurrences(of: "(?is)<(head|style|script)[^>]*>.*?</\\1>", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?i)<(p|div|br|h[1-6]|li)[^>]*>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "&nbsp;", with: " ")
             .replacingOccurrences(of: "&lt;", with: "<")
             .replacingOccurrences(of: "&gt;", with: ">")
             .replacingOccurrences(of: "&amp;", with: "&")
             .replacingOccurrences(of: "&quot;", with: "\"")
        return s.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
