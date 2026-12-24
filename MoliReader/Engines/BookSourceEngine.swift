import Foundation

enum BookSourceEngine {
    /// Parse Legado 3.0 JSON (single object or array) into BookSource models.
    static func parseLegadoJSON(_ jsonString: String) throws -> [BookSource] {
        guard let data = jsonString.data(using: .utf8) else {
            throw NSError(domain: "BookSource", code: 1, userInfo: [NSLocalizedDescriptionKey: "无效的 UTF-8 文本"])
        }
        let obj = try JSONSerialization.jsonObject(with: data)
        var dicts: [[String: Any]] = []
        if let arr = obj as? [[String: Any]] {
            dicts = arr
        } else if let single = obj as? [String: Any] {
            dicts = [single]
        } else {
            throw NSError(domain: "BookSource", code: 2, userInfo: [NSLocalizedDescriptionKey: "JSON 格式需为书源对象或数组"])
        }

        return dicts.compactMap { d in
            guard let name = d["bookSourceName"] as? String,
                  let url = d["bookSourceUrl"] as? String,
                  !name.isEmpty, !url.isEmpty else { return nil }
            let group = (d["bookSourceGroup"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let searchUrl = d["searchUrl"] as? String ?? ""
            let pretty = (try? JSONSerialization.data(withJSONObject: d, options: [.prettyPrinted]))
                .flatMap { String(data: $0, encoding: .utf8) } ?? ""
            return BookSource(
                bookSourceName: name,
                bookSourceUrl: url,
                bookSourceGroup: (group?.isEmpty == false) ? group! : "默认分组",
                searchUrl: searchUrl,
                enabled: (d["enabled"] as? Bool) ?? true,
                rawJSON: pretty
            )
        }
    }

    /// 4-way concurrent TaskGroup ping with 8s timeout per source.
    static func batchPing(sources: [BookSource]) async -> [UUID: (ok: Bool, ms: Int)] {
        var results: [UUID: (Bool, Int)] = [:]
        let batchSize = 4
        for start in stride(from: 0, to: sources.count, by: batchSize) {
            let chunk = Array(sources[start..<min(start + batchSize, sources.count)])
            await withTaskGroup(of: (UUID, Bool, Int).self) { group in
                for src in chunk {
                    group.addTask {
                        let (ok, ms) = await pingSingle(urlString: src.bookSourceUrl)
                        return (src.id, ok, ms)
                    }
                }
                for await (id, ok, ms) in group {
                    results[id] = (ok, ms)
                }
            }
        }
        return results
    }

    static func pingSingle(urlString: String) async -> (Bool, Int) {
        guard let url = URL(string: urlString) else { return (false, 0) }
        var req = URLRequest(url: url, timeoutInterval: 8.0)
        req.httpMethod = "HEAD"
        let t0 = Date()
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            return ((200..<400).contains(code), ms)
        } catch {
            let ms = Int(Date().timeIntervalSince(t0) * 1000)
            return (false, ms)
        }
    }
}
