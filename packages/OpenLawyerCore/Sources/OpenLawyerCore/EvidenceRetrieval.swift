import Foundation

// MARK: - 证据蒸馏库检索：BM25 + 反向探针 + 实体图多跳

public struct EvidenceEntityNode: Codable, Hashable, Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var kind: String
    public var occurrences: Int
    public var chunkIDs: [String]

    public init(name: String, kind: String, occurrences: Int, chunkIDs: [String]) {
        self.name = name
        self.kind = kind
        self.occurrences = occurrences
        self.chunkIDs = chunkIDs
    }
}

public struct EvidenceEntityEdge: Codable, Hashable, Identifiable, Sendable {
    public var id: String { "\(from)->\(to):\(relation)" }
    public var from: String
    public var to: String
    public var relation: String
    public var weight: Int
    public var chunkIDs: [String]

    public init(from: String, to: String, relation: String, weight: Int, chunkIDs: [String]) {
        self.from = from
        self.to = to
        self.relation = relation
        self.weight = weight
        self.chunkIDs = chunkIDs
    }
}

public struct EvidenceEntityGraph: Codable, Hashable, Sendable {
    public var nodes: [EvidenceEntityNode]
    public var edges: [EvidenceEntityEdge]

    public init(nodes: [EvidenceEntityNode], edges: [EvidenceEntityEdge]) {
        self.nodes = nodes
        self.edges = edges
    }

    public static func build(from chunks: [EvidenceLedgerChunk]) -> EvidenceEntityGraph {
        let personRegex = try? NSRegularExpression(pattern: #"(?:甲方|乙方|原告|被告|第三人|犯罪嫌疑人|被告人|被害人|证人|出借人|借款人|申请人|被申请人|法定代表人|委托人|联系人)(?:[（(][^）)]{1,10}[）)])?[：:]\s*([\u4e00-\u9fa5]{2,8})"#)
        let orgRegex = try? NSRegularExpression(pattern: #"[\u4e00-\u9fa5A-Za-z0-9（）()·]{2,30}(?:有限责任公司|股份有限公司|有限公司|公司|银行|支行|分行|律师事务所|个体工商户|合伙企业)"#)
        let amountRegex = try? NSRegularExpression(pattern: #"\d[\d,，]*(?:\.\d+)?\s*(?:万元|元|亿元|万|亿)"#)
        let dateRegex = try? NSRegularExpression(pattern: #"\d{4}\s*[年\-/.]\s*\d{1,2}\s*[月\-/.]\s*\d{1,2}\s*日?"#)

        struct NodeAcc {
            var kind: String
            var count: Int
            var chunks: [String]
        }
        var nodes: [String: NodeAcc] = [:]
        var edges: [String: (from: String, to: String, relation: String, chunkIDs: [String])] = [:]

        func addNode(_ raw: String, kind: String, chunkID: String) {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard name.count >= 2 else { return }
            var acc = nodes[name] ?? NodeAcc(kind: kind, count: 0, chunks: [])
            if !acc.chunks.contains(chunkID) { acc.chunks.append(chunkID) }
            acc.count += 1
            nodes[name] = acc
        }

        func matches(_ regex: NSRegularExpression?, in text: String, group: Int) -> [String] {
            guard let regex else { return [] }
            let ns = text as NSString
            return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
                guard match.numberOfRanges > group else { return nil }
                return ns.substring(with: match.range(at: group)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        for chunk in chunks {
            let text = chunk.text
            var chunkPersons: [String] = []
            var chunkOrgs: [String] = []
            for name in matches(personRegex, in: text, group: 1) {
                addNode(name, kind: "person", chunkID: chunk.id)
                if !chunkPersons.contains(name) { chunkPersons.append(name) }
            }
            for org in matches(orgRegex, in: text, group: 0) {
                addNode(org, kind: "org", chunkID: chunk.id)
                if !chunkOrgs.contains(org) { chunkOrgs.append(org) }
            }
            for amount in matches(amountRegex, in: text, group: 0) {
                addNode(amount.replacingOccurrences(of: " ", with: ""), kind: "amount", chunkID: chunk.id)
            }
            for date in matches(dateRegex, in: text, group: 0) {
                addNode(date.replacingOccurrences(of: " ", with: ""), kind: "date", chunkID: chunk.id)
            }
            // 同一片段中共现的人-人 / 人-机构关系
            for i in 0..<chunkPersons.count {
                for j in (i + 1)..<max(i + 1, chunkPersons.count) where j < chunkPersons.count {
                    let a = chunkPersons[i], b = chunkPersons[j]
                    let key = "\(a)->\(b):同片段共现"
                    var edge = edges[key] ?? (a, b, "同片段共现", [])
                    if !edge.chunkIDs.contains(chunk.id) { edge.chunkIDs.append(chunk.id) }
                    edges[key] = edge
                }
                for org in chunkOrgs {
                    let a = chunkPersons[i]
                    let key = "\(a)->\(org):关联"
                    var edge = edges[key] ?? (a, org, "关联", [])
                    if !edge.chunkIDs.contains(chunk.id) { edge.chunkIDs.append(chunk.id) }
                    edges[key] = edge
                }
            }
        }
        let nodeList = nodes.map { name, acc in
            EvidenceEntityNode(name: name, kind: acc.kind, occurrences: acc.count, chunkIDs: acc.chunks)
        }.sorted { $0.occurrences > $1.occurrences }
        let edgeList: [EvidenceEntityEdge] = edges.values.map { e in
            EvidenceEntityEdge(from: e.from, to: e.to, relation: e.relation, weight: e.chunkIDs.count, chunkIDs: e.chunkIDs)
        }.sorted { $0.weight > $1.weight }
        return EvidenceEntityGraph(nodes: nodeList, edges: edgeList)
    }
}

public struct EvidenceOpenClue: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var query: String
    public var reason: String
    public var relatedChunkIDs: [String]
    public var resolved: Bool
    public var createdAt: Date

    public init(id: String = UUID().uuidString, query: String, reason: String, relatedChunkIDs: [String] = [], resolved: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.query = query
        self.reason = reason
        self.relatedChunkIDs = relatedChunkIDs
        self.resolved = resolved
        self.createdAt = createdAt
    }
}

public struct EvidenceSearchHit: Codable, Hashable, Identifiable, Sendable {
    public var id: String { chunkID }
    public var chunkID: String
    public var fileName: String
    public var pageNumber: Int
    public var paragraphIndex: Int
    public var coordinate: String
    public var text: String
    public var score: Double
    public var matchedTerms: [String]
    public var route: String
    public var hops: Int

    public init(chunkID: String, fileName: String, pageNumber: Int, paragraphIndex: Int, coordinate: String, text: String, score: Double, matchedTerms: [String], route: String, hops: Int = 0) {
        self.chunkID = chunkID
        self.fileName = fileName
        self.pageNumber = pageNumber
        self.paragraphIndex = paragraphIndex
        self.coordinate = coordinate
        self.text = text
        self.score = score
        self.matchedTerms = matchedTerms
        self.route = route
        self.hops = hops
    }
}

public enum EvidenceRetriever {
    public static let synonymGroups: [[String]] = [
        ["借款", "借贷", "欠款", "贷款"],
        ["还款", "偿还", "归还", "偿付", "清偿", "抵债", "冲抵"],
        ["转账", "支付", "付款", "汇款", "交付", "流水", "走账"],
        ["利息", "利率", "逾期利息", "违约金", "罚息", "砍头息"],
        ["合同", "协议", "条款", "约定", "补充协议"],
        ["聊天", "微信", "短信", "通话", "录音", "聊天记录"],
        ["担保", "抵押", "质押", "保证", "连带责任"],
        ["违约", "解除", "终止", "赔偿", "损失"],
        ["身份", "主体", "户籍", "身份证", "法人", "法定代表人"],
        ["扣押", "查封", "冻结", "搜查", "提取", "电子数据", "检材"],
        ["讯问", "询问", "供述", "笔录", "证言", "陈述", "辩解", "翻供"],
        ["转账凭证", "银行流水", "回单", "对账单", "收据", "发票"]
    ]

    public static func tokenize(_ text: String) -> [String] {
        let clean = text
            .lowercased()
            .replacingOccurrences(of: "[，。；：、,.!?！？\\s“”\"'（）()【】\\[\\]{}<>《》—\\-_:：;；]+", with: " ", options: .regularExpression)
        var tokens: [String] = []
        for part in clean.split(separator: " ").map(String.init) {
            if part.count <= 2 {
                if part.count >= 2 { tokens.append(part) }
                continue
            }
            let chars = Array(part)
            for n in [2, 3] {
                guard chars.count >= n else { continue }
                for i in 0...(chars.count - n) {
                    tokens.append(String(chars[i..<(i + n)]))
                }
            }
            // 金额/日期/字母数字整体保留
            if part.contains(where: { $0.isNumber }) { tokens.append(part) }
        }
        // 同义词扩展
        var expanded = Set(tokens)
        for group in synonymGroups where group.contains(where: { text.contains($0) }) {
            for word in group { expanded.insert(word) }
        }
        return Array(expanded)
    }

    public static func searchBM25(chunks: [EvidenceLedgerChunk], query: String, limit: Int = 12) -> [EvidenceSearchHit] {
        let qTokens = Set(tokenize(query))
        guard !qTokens.isEmpty, !chunks.isEmpty else { return [] }
        let docs = chunks.map { tokenize($0.text) }
        let docFreq: [String: Int] = qTokens.reduce(into: [:]) { acc, token in
            acc[token] = docs.filter { $0.contains(token) }.count
        }
        let avgLen = Double(docs.reduce(0) { $0 + $1.count }) / Double(max(1, docs.count))
        let k1 = 1.2, b = 0.75
        var hits: [EvidenceSearchHit] = []
        for (index, chunk) in chunks.enumerated() {
            let tokens = docs[index]
            let len = Double(tokens.count)
            var score = 0.0
            var matched: [String] = []
            for token in qTokens {
                let tf = Double(tokens.filter { $0 == token }.count)
                guard tf > 0 else { continue }
                let df = Double(docFreq[token] ?? 0)
                let idf = log(1.0 + (Double(chunks.count) - df + 0.5) / (df + 0.5))
                score += idf * (tf * (k1 + 1)) / (tf + k1 * (1 - b + b * len / max(1, avgLen)))
                if token.count >= 2 { matched.append(token) }
            }
            guard score > 0 else { continue }
            hits.append(EvidenceSearchHit(
                chunkID: chunk.id,
                fileName: chunk.fileName,
                pageNumber: chunk.pageNumber,
                paragraphIndex: chunk.paragraphIndex,
                coordinate: chunk.locationLabel,
                text: chunk.text,
                score: score,
                matchedTerms: Array(Set(matched)).sorted().prefix(6).map { $0 },
                route: "BM25",
                hops: 0
            ))
        }
        return hits.sorted { $0.score > $1.score }
    }

    /// 两跳反向探针：从首轮命中片段提取日期/金额/人物/关键词，回搜前序相关片段，防漏项。
    public static func reverseProbe(chunks: [EvidenceLedgerChunk], seedHits: [EvidenceSearchHit], limit: Int = 8) -> [EvidenceSearchHit] {
        guard !seedHits.isEmpty else { return [] }
        let seedIDs = Set(seedHits.map(\.chunkID))
        let probeRegex = try? NSRegularExpression(pattern: #"(?:\d{4}\s*[年\-/.]\s*\d{1,2}(?:\s*[月\-/.]\s*\d{1,2})?|\d[\d,，]*(?:\.\d+)?\s*(?:万元|元|亿元)|[\u4e00-\u9fa5]{2,4}(?:合同|协议|公司|银行))"#)
        var probeTerms = Set<String>()
        for hit in seedHits.prefix(3) {
            if let regex = probeRegex {
                let ns = hit.text as NSString
                for m in regex.matches(in: hit.text, range: NSRange(location: 0, length: ns.length)) {
                    let term = ns.substring(with: m.range).replacingOccurrences(of: " ", with: "")
                    if term.count >= 2 { probeTerms.insert(term) }
                }
            }
            for token in tokenize(hit.text) where token.count >= 3 { probeTerms.insert(token) }
        }
        guard !probeTerms.isEmpty else { return [] }
        let query = Array(probeTerms).sorted { $0.count > $1.count }.prefix(8).joined(separator: " ")
        return searchBM25(chunks: chunks, query: query, limit: limit)
            .filter { !seedIDs.contains($0.chunkID) }
            .map { hit in
                var copy = hit
                copy.route = "反向探针"
                copy.hops = 1
                copy.score *= 0.6
                return copy
            }
    }

    /// 实体图 2–4 跳路径回溯：从查询命中实体出发沿边扩散，返回关联片段。
    public static func multiHopTrace(graph: EvidenceEntityGraph, chunks: [EvidenceLedgerChunk], query: String, maxHops: Int = 4, limit: Int = 8) -> [EvidenceSearchHit] {
        let q = query.lowercased()
        let seedNodes = graph.nodes.filter { node in
            q.contains(node.name.lowercased()) || node.name.lowercased().contains(q) && q.count >= 2
        }.prefix(6)
        guard !seedNodes.isEmpty else { return [] }
        var visited = Set(seedNodes.map(\.name))
        var frontier = Array(seedNodes.map(\.name))
        var reachedChunks: [String: Int] = [:]
        for name in frontier {
            if let node = graph.nodes.first(where: { $0.name == name }) {
                for cid in node.chunkIDs { reachedChunks[cid] = min(reachedChunks[cid] ?? 99, 0) }
            }
        }
        var hop = 0
        while hop < maxHops, !frontier.isEmpty {
            hop += 1
            var next: [String] = []
            for name in frontier {
                let neighbors = graph.edges.filter { $0.from == name || $0.to == name }
                for edge in neighbors {
                    let other = edge.from == name ? edge.to : edge.from
                    if !visited.contains(other) {
                        visited.insert(other)
                        next.append(other)
                    }
                    let node = graph.nodes.first { $0.name == other }
                    for cid in (edge.chunkIDs + (node?.chunkIDs ?? [])) {
                        if let old = reachedChunks[cid], old <= hop { continue }
                        reachedChunks[cid] = hop
                    }
                }
            }
            frontier = next
        }
        let chunkMap = Dictionary(uniqueKeysWithValues: chunks.map { ($0.id, $0) })
        let hits: [EvidenceSearchHit] = reachedChunks.compactMap { cid, h in
            guard let chunk = chunkMap[cid] else { return nil }
            return EvidenceSearchHit(
                chunkID: chunk.id,
                fileName: chunk.fileName,
                pageNumber: chunk.pageNumber,
                paragraphIndex: chunk.paragraphIndex,
                coordinate: chunk.locationLabel,
                text: chunk.text,
                score: Double(max(1, maxHops + 1 - h)),
                matchedTerms: Array(visited).prefix(4).map { $0 },
                route: h == 0 ? "实体图命中" : "实体图 \(h) 跳",
                hops: h
            )
        }
        return hits.sorted { $0.score > $1.score }.prefix(limit).map { $0 }
    }

    /// 电子数据 SQLite 底表统一检索：命中脱敏后底表中与查询相关的行，返回可回溯坐标。
    public static func searchElectronicDatabase(path: String?, query: String, limit: Int = 8) -> [EvidenceSearchHit] {
        guard let path, !path.isEmpty, FileManager.default.fileExists(atPath: path) else { return [] }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard let db = try? Database(path: path) else { return [] }
        let tokens = Set(tokenize(trimmed)).filter { $0.count >= 2 }
        let rows = (try? db.query("SELECT id, source_file, row_index, redacted_text, matched_keywords FROM electronic_records LIMIT 20000") { row in
            (row.int(0), row.string(1), row.int(2), row.string(3), row.string(4))
        }) ?? []
        var hits: [EvidenceSearchHit] = []
        for (id, source, rowIndex, text, matchedKeywords) in rows {
            let lower = text.lowercased()
            let queryHit = lower.contains(trimmed.lowercased())
            let tokenHits = tokens.filter { lower.contains($0) }
            guard queryHit || !tokenHits.isEmpty else { continue }
            let score = Double(tokenHits.count) + (queryHit ? 5.0 : 0.0)
            hits.append(EvidenceSearchHit(
                chunkID: "ET-\(id)",
                fileName: source,
                pageNumber: 1,
                paragraphIndex: rowIndex,
                coordinate: "\(source) · 第\(rowIndex)行",
                text: text,
                score: score,
                matchedTerms: Array(tokenHits).sorted() + (queryHit ? [trimmed] : []),
                route: "电子数据 SQLite",
                hops: 0
            ))
        }
        return hits.sorted { $0.score > $1.score }.prefix(limit).map { $0 }
    }

    /// 四路融合检索：BM25 + 反向探针 + 实体图 2–4 跳 + 电子数据 SQLite；返回去重结果与命中数，未命中写入 open clues。
    public static func search(
        ledger: EvidenceLedger,
        query: String,
        limit: Int = 12,
        maxChars: Int = 3_000,
        electronicDBPath: String? = nil
    ) -> (hits: [EvidenceSearchHit], openClues: [EvidenceOpenClue], summary: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ([], [], "请输入检索关键词或问题。") }
        let bm25 = searchBM25(chunks: ledger.chunks, query: trimmed, limit: limit)
        let probe = reverseProbe(chunks: ledger.chunks, seedHits: bm25, limit: 6)
        let graph = ledger.entityGraph ?? EvidenceEntityGraph.build(from: ledger.chunks)
        let hops = multiHopTrace(graph: graph, chunks: ledger.chunks, query: trimmed, maxHops: 4, limit: 6)
        let electronicHits = searchElectronicDatabase(path: electronicDBPath, query: trimmed, limit: 6)
        var best: [String: EvidenceSearchHit] = [:]
        for hit in bm25 + probe + hops + electronicHits {
            if let existing = best[hit.chunkID] {
                if hit.score > existing.score {
                    var combined = hit
                    combined.score += existing.score * 0.25
                    if existing.route == "BM25" && combined.route != "BM25" { combined.route += " + BM25" }
                    best[hit.chunkID] = combined
                }
            } else {
                best[hit.chunkID] = hit
            }
        }
        var ordered = best.values.sorted { $0.score > $1.score }
        // 单次返回硬熔断 ≤ maxChars
        var total = 0
        var clipped: [EvidenceSearchHit] = []
        for hit in ordered {
            if clipped.count >= limit { break }
            if total + hit.text.count > maxChars, !clipped.isEmpty { break }
            total += hit.text.count
            clipped.append(hit)
        }
        ordered = clipped
        var clues: [EvidenceOpenClue] = []
        if ordered.isEmpty {
            clues.append(EvidenceOpenClue(query: trimmed, reason: "蒸馏库暂未命中，已写入未闭合线索；补卷或换关键词后可再次回溯。"))
        }
        if bm25.isEmpty && ordered.isEmpty == false {
            clues.append(EvidenceOpenClue(query: trimmed, reason: "BM25 未直接命中，由反向探针或实体图多跳召回。", relatedChunkIDs: ordered.map(\.chunkID)))
        }
        let routeCounts = Dictionary(grouping: ordered, by: { $0.route.components(separatedBy: " + ").last ?? $0.route }).mapValues(\.count)
        let summary = ordered.isEmpty
            ? "未命中 L2 蒸馏库，已生成待补线索。"
            : "命中 \(ordered.count) 条（" + routeCounts.map { "\($0.key) \($0.value)" }.sorted().joined(separator: "、") + "）"
        return (ordered, clues, summary)
    }
}
