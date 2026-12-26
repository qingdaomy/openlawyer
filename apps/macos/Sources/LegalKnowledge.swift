import Foundation
import OpenLawyerCore

struct LegalArticle: Identifiable, Hashable {
    let lawName: String
    let articleNo: String
    let text: String
    let status: String
    var department: String = ""
    var level: String = ""
    var publishDate: String = ""
    var effectiveDate: String = ""
    var versionDate: String = ""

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

extension Notification.Name {
    static let openLawyerLegalStatsChanged = Notification.Name("openLawyerLegalStatsChanged")
}

enum LegalKnowledge {
    private static let queue = DispatchQueue(label: "com.openlawyer.legal-kb")
    private static let dbLock = NSLock()
    private static var cachedDBs: [String: Database] = [:]
    private static let statsLock = NSLock()
    private static var cachedStatsMap: [String: (laws: Int, articles: Int)] = [:]

    static func normalizedRegion(_ code: String? = nil) -> String {
        LegalRegions.region(code: code ?? LegalRegions.currentCode).code
    }

    static func supportPath(for regionCode: String? = nil) -> String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let code = normalizedRegion(regionCode)
        if code == "cn" {
            return base.appendingPathComponent("OpenLawyer/legal/laws.db").path
        }
        return base.appendingPathComponent("OpenLawyer/legal/regions/\(code)/laws.db").path
    }

    static func repositoryPath(for regionCode: String? = nil) -> String {
        let code = normalizedRegion(regionCode)
        let relative = code == "cn" ? "legal-kb/data/laws.db" : "legal-kb/data/regions/\(code)/laws.db"
        return Toolbox.path(relative) ?? "/Users/Apple/Desktop/OpenLawyer/tools/\(relative)"
    }

    static var supportPath: String { supportPath(for: LegalRegions.currentCode) }
    static var repositoryPath: String { repositoryPath(for: LegalRegions.currentCode) }

    static func databasePath(for regionCode: String? = nil) -> String {
        let support = supportPath(for: regionCode)
        let repo = repositoryPath(for: regionCode)
        if FileManager.default.fileExists(atPath: support) { return support }
        if FileManager.default.fileExists(atPath: repo) { return repo }
        return support
    }

    static var databasePath: String { databasePath(for: LegalRegions.currentCode) }

    static func isAvailable(regionCode: String? = nil) -> Bool {
        FileManager.default.fileExists(atPath: databasePath(for: regionCode))
    }

    static var isAvailable: Bool { isAvailable(regionCode: LegalRegions.currentCode) }

    /// 启动时把当前及已有法域法规库复制到 App Support 并在后台预计算统计，避免主线程等待。
    static func ensureInstalled() {
        queue.async {
            let current = LegalRegions.currentCode
            _ = database(region: current)
            _ = computeAndCacheStats(region: current)
            for region in LegalRegions.all where region.code != "cn" {
                let support = supportPath(for: region.code)
                let repo = repositoryPath(for: region.code)
                if !FileManager.default.fileExists(atPath: support),
                   FileManager.default.fileExists(atPath: repo) {
                    try? FileManager.default.createDirectory(at: URL(fileURLWithPath: support).deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? FileManager.default.copyItem(atPath: repo, toPath: support)
                }
            }
        }
    }

    private static func computeAndCacheStats(region code: String) -> (laws: Int, articles: Int) {
        guard let db = database(region: code) else {
            statsLock.lock(); cachedStatsMap[code] = (0, 0); statsLock.unlock()
            return (0, 0)
        }
        let laws = (try? db.scalar("SELECT COUNT(DISTINCT law_name) FROM articles")) ?? 0
        let articles = (try? db.scalar("SELECT COUNT(*) FROM articles")) ?? 0
        statsLock.lock()
        cachedStatsMap[code] = (laws, articles)
        statsLock.unlock()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .openLawyerLegalStatsChanged, object: nil)
        }
        return (laws, articles)
    }

    /// 非阻塞读取统计：命中缓存立即返回；未命中返回 (0,0) 并在后台计算后通知刷新，绝不在主线程等待 SQLite/复制。
    static func stats(regionCode: String? = nil) -> (laws: Int, articles: Int) {
        let code = normalizedRegion(regionCode)
        statsLock.lock()
        if let hit = cachedStatsMap[code] {
            statsLock.unlock()
            return hit
        }
        statsLock.unlock()
        queue.async {
            statsLock.lock()
            let already = cachedStatsMap[code] != nil
            statsLock.unlock()
            if !already { _ = computeAndCacheStats(region: code) }
        }
        return (0, 0)
    }

    static func search(_ query: String, limit: Int = 30, regionCode: String? = nil) -> [LegalArticle] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let code = normalizedRegion(regionCode)
        return queue.sync {
            guard let db = database(region: code) else { return [] }
            let pattern = "%\(trimmed)%"
            return (try? db.query("""
            SELECT a.law_name, a.article_no, a.article_text, a.status, a.law_department, a.level,
                   COALESCE(l.publish_date,''), COALESCE(l.effective_date,''), COALESCE(l.version_date,'')
            FROM articles a
            LEFT JOIN laws l ON l.law_id = a.law_id
            WHERE a.article_text LIKE ? OR a.law_name LIKE ?
            ORDER BY a.law_name ASC, a.article_no_arabic ASC
            LIMIT ?
            """, [pattern, pattern, limit]) { row in
                LegalArticle(
                    lawName: row.string(0),
                    articleNo: row.string(1),
                    text: row.string(2),
                    status: row.string(3),
                    department: row.string(4),
                    level: row.string(5),
                    publishDate: row.string(6),
                    effectiveDate: row.string(7),
                    versionDate: row.string(8)
                )
            }) ?? []
        }
    }

    /// 按法规名与条号在当前/指定法域离线法规库中核验法条。
    static func article(lawName: String, articleNo: String, regionCode: String? = nil) -> LegalArticle? {
        guard let number = articleNumber(from: articleNo) else { return nil }
        let code = normalizedRegion(regionCode)
        let rawName = lawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let shortName = rawName.replacingOccurrences(of: "中华人民共和国", with: "")
        return queue.sync {
            guard let db = database(region: code) else { return nil }
            let patternA = "%\(shortName)%"
            let patternB = "%\(rawName)%"
            let rows = (try? db.query("""
            SELECT a.law_name, a.article_no, a.article_text, a.status, a.law_department, a.level,
                   COALESCE(l.publish_date,''), COALESCE(l.effective_date,''), COALESCE(l.version_date,'')
            FROM articles a
            LEFT JOIN laws l ON l.law_id = a.law_id
            WHERE a.article_no_arabic = ?
              AND (a.law_name = ? OR a.law_name LIKE ? OR a.law_name LIKE ?)
            LIMIT 1
            """, [number, rawName, patternA, patternB]) { row in
                LegalArticle(
                    lawName: row.string(0),
                    articleNo: row.string(1),
                    text: row.string(2),
                    status: row.string(3),
                    department: row.string(4),
                    level: row.string(5),
                    publishDate: row.string(6),
                    effectiveDate: row.string(7),
                    versionDate: row.string(8)
                )
            }) ?? []
            return rows.first
        }
    }

    private static func database(region regionCode: String? = nil) -> Database? {
        let code = normalizedRegion(regionCode)
        dbLock.lock()
        if let cached = cachedDBs[code] { dbLock.unlock(); return cached }
        dbLock.unlock()
        let support = supportPath(for: code)
        let repo = repositoryPath(for: code)
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: support),
           fileManager.fileExists(atPath: repo) {
            try? fileManager.createDirectory(
                at: URL(fileURLWithPath: support).deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? fileManager.copyItem(atPath: repo, toPath: support)
        }
        guard fileManager.fileExists(atPath: support),
              let db = try? Database(path: support) else {
            return nil
        }
        dbLock.lock()
        cachedDBs[code] = db
        dbLock.unlock()
        return db
    }

    static func invalidateCache(regionCode: String? = nil) {
        queue.async {
            dbLock.lock()
            statsLock.lock()
            if let regionCode {
                let code = normalizedRegion(regionCode)
                cachedDBs.removeValue(forKey: code)
                cachedStatsMap.removeValue(forKey: code)
            } else {
                cachedDBs.removeAll()
                cachedStatsMap.removeAll()
            }
            statsLock.unlock()
            dbLock.unlock()
        }
    }
}
