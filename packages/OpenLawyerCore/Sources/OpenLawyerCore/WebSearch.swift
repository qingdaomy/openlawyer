import Foundation

public struct WebSearchResult: Sendable {
    public let title: String
    public let snippet: String
    public let url: String

    public init(title: String, snippet: String, url: String) {
        self.title = title
        self.snippet = snippet
        self.url = url
    }
}

public enum WebSearch {
    private static let directSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 40
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    public static func search(_ query: String, limit: Int = 5) async -> [WebSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var components = URLComponents(string: "https://www.bing.com/search")
        components?.queryItems = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "setlang", value: "zh-Hans"),
            URLQueryItem(name: "count", value: "10")
        ]
        guard let url = components?.url else { return [] }

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )

        var loaded: (Data, URLResponse)?
        if let pair = try? await directSession.data(for: request) {
            loaded = pair
        } else if let pair = try? await URLSession.shared.data(for: request) {
            loaded = pair
        }
        guard let loaded,
              let http = loaded.1 as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let html = String(data: loaded.0, encoding: .utf8) else {
            return []
        }

        let chunks = html.components(separatedBy: "<li class=\"b_algo\"")
        var results: [WebSearchResult] = []
        for chunk in chunks.dropFirst() {
            guard let titleMatch = firstMatch(
                in: chunk,
                pattern: "<h2[^>]*>.*?<a[^>]*href=\"([^\"]+)\"[^>]*>(.*?)</a>"
            ) else { continue }
            let url = titleMatch.count > 1 ? titleMatch[1] : ""
            let title = titleMatch.count > 2 ? clean(titleMatch[2]) : ""
            let snippetMatch = firstMatch(in: chunk, pattern: "<p[^>]*>(.*?)</p>")
            let snippet = snippetMatch.flatMap { $0.count > 1 ? clean($0[1]) : nil } ?? ""
            guard !title.isEmpty, !url.isEmpty else { continue }
            results.append(WebSearchResult(title: title, snippet: snippet, url: url))
            if results.count >= limit { break }
        }
        return results
    }

    private static func firstMatch(in text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.dotMatchesLineSeparators, .caseInsensitive]
        ) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range) else { return nil }
        var groups: [String] = []
        for index in 0..<match.numberOfRanges {
            let r = match.range(at: index)
            if let range = Range(r, in: text) {
                groups.append(String(text[range]))
            } else {
                groups.append("")
            }
        }
        return groups
    }

    private static func clean(_ html: String) -> String {
        var text = html.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )
        let entities = [
            "&amp;": "&", "&quot;": "\"", "&#x27;": "'", "&#39;": "'",
            "&lt;": "<", "&gt;": ">", "&nbsp;": " "
        ]
        for (key, value) in entities {
            text = text.replacingOccurrences(of: key, with: value)
        }
        text = text.replacingOccurrences(
            of: "&#x([0-9A-Fa-f]+);",
            with: "",
            options: .regularExpression
        )
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
