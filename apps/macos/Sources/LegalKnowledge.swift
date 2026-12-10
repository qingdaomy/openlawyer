import Foundation
import OpenLawyerCore

struct LegalArticle: Identifiable, Hashable {
    let lawName: String
    let articleNo: String
    let text: String
    let status: String

    var id: String { "\(lawName)#\(articleNo)" }
}

enum LegalKnowledge {
    static var databasePath: String {
        let repository = "/Users/Apple/Desktop/OpenLawyer/tools/legal-kb/data/laws.db"
        if FileManager.default.fileExists(atPath: repository) {
            return repository
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/legal/laws.db").path
    }

    static var isAvailable: Bool {
        FileManager.default.fileExists(atPath: databasePath)
    }

    static func search(_ query: String, limit: Int = 30) -> [LegalArticle] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let db = try? Database(path: databasePath) else { return [] }
        let pattern = "%\(trimmed)%"

        return (try? db.query("""
        SELECT law_name, article_no, article_text, status
        FROM articles
        WHERE article_text LIKE ? OR law_name LIKE ?
        ORDER BY law_name ASC, article_no_arabic ASC
        LIMIT ?
        """, [pattern, pattern, limit]) { row in
            LegalArticle(
                lawName: row.string(0),
                articleNo: row.string(1),
                text: row.string(2),
                status: row.string(3)
            )
        }) ?? []
    }
}
