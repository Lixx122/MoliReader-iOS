import Foundation

enum TextReplacementPipeline {
    enum Pass {
        case display
        case tts
    }

    static func apply(text: String, rules: [ReplaceRule], bookId: UUID?, pass: Pass) -> String {
        var result = text
        for rule in rules where rule.isEnabled {
            if let scope = rule.scopeBookId, scope != bookId { continue }
            if pass == .display && rule.ttsOnly { continue }
            guard !rule.pattern.isEmpty else { continue }

            if rule.isRegex {
                if let regex = try? NSRegularExpression(pattern: rule.pattern, options: []) {
                    let ns = result as NSString
                    let range = NSRange(location: 0, length: ns.length)
                    result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: rule.replacement)
                }
            } else {
                result = result.replacingOccurrences(of: rule.pattern, with: rule.replacement)
            }
        }
        return result
    }
}
