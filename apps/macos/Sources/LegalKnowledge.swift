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
    private static let queue = DispatchQueue(label: "com.openlawyer.legal-kb")
    private static var cached: Database?
    private static var cachedStats: (laws: Int, articles: Int)?

    static var supportPath: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/legal/laws.db").path
    }

    static var repositoryPath: String {
        Toolbox.path("legal-kb/data/laws.db")
            ?? "/Users/Apple/Desktop/OpenLawyer/tools/legal-kb/data/laws.db"
    }

    static var databasePath: String {
        if FileManager.default.fileExists(atPath: supportPath) {
            return supportPath
        }
        if FileManager.default.fileExists(atPath: repositoryPath) {
            return repositoryPath
        }
        return supportPath
    }

    static var isAvailable: Bool {
        FileManager.default.fileExists(atPath: databasePath)
    }

    /// 启动时把法规库复制到 App Support，避免 Hub 线程首次查询时等待
    /// Desktop 的文件权限检查，也避免阻塞其他 Hub 请求。
    static func ensureInstalled() {
        queue.async {
            _ = database()
        }
    }

    static func stats() -> (laws: Int, articles: Int) {
        queue.sync {
            if let cachedStats { return cachedStats }
            guard let db = database() else { return (0, 0) }
            let laws = (try? db.scalar("SELECT COUNT(DISTINCT law_name) FROM articles")) ?? 0
            let articles = (try? db.scalar("SELECT COUNT(*) FROM articles")) ?? 0
            cachedStats = (laws, articles)
            return (laws, articles)
        }
    }

    static func search(_ query: String, limit: Int = 30) -> [LegalArticle] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return queue.sync {
            guard let db = database() else { return [] }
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

    private static func database() -> Database? {
        if let cached { return cached }
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: supportPath),
           fileManager.fileExists(atPath: repositoryPath) {
            try? fileManager.createDirectory(
                at: URL(fileURLWithPath: supportPath).deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? fileManager.copyItem(atPath: repositoryPath, toPath: supportPath)
        }
        guard fileManager.fileExists(atPath: supportPath),
              let db = try? Database(path: supportPath) else {
            return nil
        }
        cached = db
        return db
    }
}
