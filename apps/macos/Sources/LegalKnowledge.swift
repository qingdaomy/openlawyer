import Foundation
import OpenLawyerCore

struct LegalArticle: Identifiable, Hashable {
    let lawName: String
    let articleNo: String
    let text: String
    let status: String
    var department: String = ""
    var level: String = ""

    var id: String { "\(lawName)#\(articleNo)" }
}

func articleNumber(from text: String) -> Int? {
    // 兼容 “第五百六十三条”“第563条”“第十条” 等写法
    let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let digits = raw.filter(\.isNumber)
    if !digits.isEmpty, let n = Int(digits) { return n }
    let map: [Character: Int] = ["零": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
    let units: [Character: Int] = ["十": 10, "百": 100, "千": 1000]
    var total = 0
    var current = 0
    var sawNumber = false
    for ch in raw {
        if let d = map[ch] {
            current = current * 10 + d
            sawNumber = true
        } else if let unit = units[ch] {
            if current == 0 { current = 1 }
            total += current * unit
            current = 0
            sawNumber = true
        } else if ch == "条" || ch == "款" {
            break
        }
    }
    if !sawNumber { return nil }
    return total + current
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
            SELECT law_name, article_no, article_text, status, law_department, level
            FROM articles
            WHERE article_text LIKE ? OR law_name LIKE ?
            ORDER BY law_name ASC, article_no_arabic ASC
            LIMIT ?
            """, [pattern, pattern, limit]) { row in
                LegalArticle(
                    lawName: row.string(0),
                    articleNo: row.string(1),
                    text: row.string(2),
                    status: row.string(3),
                    department: row.string(4),
                    level: row.string(5)
                )
            }) ?? []
        }
    }

    /// 按法规名与条号在离线法规库中核验法条（用于文书/阅卷报告法源快照核验）。
    static func article(lawName: String, articleNo: String) -> LegalArticle? {
        guard let number = articleNumber(from: articleNo) else { return nil }
        let rawName = lawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let shortName = rawName.replacingOccurrences(of: "中华人民共和国", with: "")
        return queue.sync {
            guard let db = database() else { return nil }
            let candidates = [rawName, shortName].filter { !$0.isEmpty }
            let patternA = "%\(shortName)%"
            let patternB = "%\(rawName)%"
            let rows = (try? db.query("""
            SELECT law_name, article_no, article_text, status, law_department, level
            FROM articles
            WHERE article_no_arabic = ?
              AND (law_name = ? OR law_name LIKE ? OR law_name LIKE ?)
            LIMIT 1
            """, [number, rawName, patternA, patternB]) { row in
                LegalArticle(
                    lawName: row.string(0),
                    articleNo: row.string(1),
                    text: row.string(2),
                    status: row.string(3),
                    department: row.string(4),
                    level: row.string(5)
                )
            }) ?? []
            return rows.first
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
