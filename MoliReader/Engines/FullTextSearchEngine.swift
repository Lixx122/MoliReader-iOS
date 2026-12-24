import Foundation

struct SearchMatch: Identifiable, Hashable {
    var id: String { "\(bookId.uuidString)-\(chapterIndex)-\(charOffset)" }
    let bookId: UUID
    let bookTitle: String
    let chapterIndex: Int
    let chapterTitle: String
    let charOffset: Int
    let snippet: String
}

enum FullTextSearchEngine {
    static func search(query: String, in books: [Book], limit: Int = 120) -> [SearchMatch] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var results: [SearchMatch] = []

        for book in books {
            for chapter in book.chapters {
                let ns = chapter.content as NSString
                var searchRange = NSRange(location: 0, length: ns.length)
                while searchRange.location < ns.length && results.count < limit {
                    let found = ns.range(of: trimmed, options: .caseInsensitive, range: searchRange)
                    if found.location == NSNotFound { break }

                    let start = max(0, found.location - 18)
                    let end = min(ns.length, found.location + found.length + 34)
                    let snippet = ns.substring(with: NSRange(location: start, length: end - start))
                        .replacingOccurrences(of: "\n", with: " ")

                    results.append(SearchMatch(
                        bookId: book.id,
                        bookTitle: book.title,
                        chapterIndex: chapter.index,
                        chapterTitle: chapter.title,
                        charOffset: found.location,
                        snippet: snippet
                    ))
                    searchRange = NSRange(location: found.location + max(1, found.length), length: ns.length - (found.location + max(1, found.length)))
                }
                if results.count >= limit { break }
            }
            if results.count >= limit { break }
        }
        return results
    }
}
