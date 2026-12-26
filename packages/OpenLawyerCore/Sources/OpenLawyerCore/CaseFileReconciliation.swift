import Foundation

// MARK: - 卷宗工程：分卷归组 + 卷内目录/人员花名册/L2 完整性三方 1:1 对账

public struct EvidenceVolumeGroup: Codable, Hashable, Identifiable, Sendable {
    public var id: String { title }
    public var title: String
    public var fileNames: [String]
    public var partLabels: [String]
    public var totalChars: Int
    public var totalPages: Int

    public init(title: String, fileNames: [String], partLabels: [String], totalChars: Int, totalPages: Int) {
        self.title = title
        self.fileNames = fileNames
        self.partLabels = partLabels
        self.totalChars = totalChars
        self.totalPages = totalPages
    }
}

public enum EvidenceVolumeGrouper {
    /// 识别“卷1（上）/卷1（中）/卷1（下）”“卷2-上”“卷一(续)”等拆分卷并归组，保持首次出现顺序。
    public static func group(files: [EvidenceLedgerFileSummary]) -> [EvidenceVolumeGroup] {
        struct Acc {
            var base: String
            var names: [String]
            var labels: [String]
            var chars: Int
            var pages: Int
        }
        var order: [String] = []
        var groups: [String: Acc] = [:]
        let regex = try? NSRegularExpression(pattern: #"(?i)(?:卷\s*[0-9一二三四五六七八九十]+)?[\s_\-—]*[（(]?(上|中|下|续|上卷|中卷|下卷|卷一|卷二|卷三|第一部|第二部|第三部)[）)]?$"#)
        for file in files {
            let stem = (file.name as NSString).deletingPathExtension
            var base = stem
            var part = ""
            if let regex {
                let ns = stem as NSString
                if let match = regex.firstMatch(in: stem, range: NSRange(location: 0, length: ns.length)) {
                    part = ns.substring(with: match.range(at: 1))
                    base = ns.substring(to: match.range.location).trimmingCharacters(in: CharacterSet(charactersIn: " -_—"))
                    if base.isEmpty { base = stem }
                }
            }
            // 如果是“卷1（上）”形式，去掉括号部分后标题保留卷号
            let key = base.isEmpty ? stem : base
            if groups[key] == nil { order.append(key) }
            var acc = groups[key] ?? Acc(base: key, names: [], labels: [], chars: 0, pages: 0)
            acc.names.append(file.name)
            if !part.isEmpty { acc.labels.append(part) }
            acc.chars += file.charCount
            acc.pages += file.pageCount
            groups[key] = acc
        }
        return order.compactMap { key in
            guard let acc = groups[key] else { return nil }
            return EvidenceVolumeGroup(title: acc.base, fileNames: acc.names, partLabels: acc.labels, totalChars: acc.chars, totalPages: acc.pages)
        }
    }
}

public struct CaseFileTOCEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var order: Int
    public var name: String
    public var pageStart: Int?
    public var pageEnd: Int?
    public var rawLine: String

    public init(id: String = UUID().uuidString, order: Int, name: String, pageStart: Int? = nil, pageEnd: Int? = nil, rawLine: String = "") {
        self.id = id
        self.order = order
        self.name = name
        self.pageStart = pageStart
        self.pageEnd = pageEnd
        self.rawLine = rawLine
    }
}

public enum CaseFileTOCParser {
    private static let headingPattern = try? NSRegularExpression(pattern: #"^#{1,4}\s*.*(?:卷内文件目录|卷内目录|材料目录|证据目录|目录)"#)

    public static func parse(chunks: [EvidenceLedgerChunk]) -> [CaseFileTOCEntry] {
        var entries: [CaseFileTOCEntry] = []
        var seen = Set<String>()
        for chunk in chunks {
            var inTOC = false
            let lines = chunk.text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            for line in lines {
                if line.isEmpty { continue }
                // 只有明确出现“卷内文件目录/目录”标题或表头的块才进入目录解析，避免把正文段落当目录条目。
                if line.contains("卷内文件目录") || line.contains("卷内目录") || line == "目录" {
                    inTOC = true
                    continue
                }
                if let regex = headingPattern {
                    let ns = line as NSString
                    if regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) != nil {
                        inTOC = true
                        continue
                    }
                }
                if line.hasPrefix("#") && inTOC { inTOC = false; continue }
                var name = ""
                var raw = line
                if line.hasPrefix("|") {
                    let cells = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    guard cells.count >= 2 else { continue }
                    if cells.allSatisfy({ $0.allSatisfy { "-: ".contains($0) } }) { continue }
                    let headerCells = Set(cells.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) })
                    if cells.first?.contains("序号") == true || headerCells.contains("名称") || headerCells.contains("文件名称") || headerCells.contains("材料名称") || headerCells.contains("文件") || headerCells.contains("材料") {
                        inTOC = true
                        continue
                    }
                    guard inTOC else { continue }
                    if cells.count >= 3, let first = cells.first, Int(first) != nil {
                        name = cells[1]
                        raw = line
                    } else if cells.count >= 2, let first = cells.first, Int(first) != nil {
                        name = cells[1]
                    }
                } else if inTOC, line.range(of: #"^\s*[0-9一二三四五六七八九十]+\s*[.、．)）]\s*\S+"#, options: .regularExpression) != nil {
                    name = line
                        .replacingOccurrences(of: #"^\s*[0-9一二三四五六七八九十]+\s*[.、．)）]\s*"#, with: "", options: .regularExpression)
                        .replacingOccurrences(of: #"\s*(?:第\s*)?\d+\s*(?:[-—~至]\s*\d+)?\s*页?\s*$"#, with: "", options: .regularExpression)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                } else {
                    continue
                }
                guard name.count >= 2, name.count <= 60 else { continue }
                let ns = raw as NSString
                var pageStart: Int?
                var pageEnd: Int?
                if let rangeRegex = try? NSRegularExpression(pattern: #"(\d+)\s*[-—~至]\s*(\d+)"#),
                   let m = rangeRegex.firstMatch(in: raw, range: NSRange(location: 0, length: ns.length)) {
                    pageStart = Int(ns.substring(with: m.range(at: 1)))
                    pageEnd = Int(ns.substring(with: m.range(at: 2)))
                } else if let singleRegex = try? NSRegularExpression(pattern: #"(?:第\s*)?(\d+)\s*页"#),
                          let m = singleRegex.firstMatch(in: raw, range: NSRange(location: 0, length: ns.length)) {
                    pageStart = Int(ns.substring(with: m.range(at: 1)))
                    pageEnd = pageStart
                }
                let key = name.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
                guard seen.insert(key).inserted else { continue }
                entries.append(CaseFileTOCEntry(
                    order: entries.count + 1,
                    name: name,
                    pageStart: pageStart,
                    pageEnd: pageEnd,
                    rawLine: raw
                ))
            }
        }
        return entries
    }
}

public struct PersonnelRosterEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var role: String
    public var coordinate: String

    public init(name: String, role: String = "", coordinate: String = "") {
        self.name = name
        self.role = role
        self.coordinate = coordinate
    }
}

public enum PersonnelRosterExtractor {
    private static let rolePattern = try? NSRegularExpression(pattern: #"(犯罪嫌疑人|被告人|被害人|证人|原告|被告|第三人|甲方|乙方|出借人|借款人|申请人|被申请人|法定代表人|委托人|联系人)(?:[（(][^）)]{1,10}[）)])?[：:]\s*([\u4e00-\u9fa5]{2,6})"#)

    /// 从卷宗中提取人员花名册（含角色来源），用于漏人核对。
    public static func extract(chunks: [EvidenceLedgerChunk]) -> [PersonnelRosterEntry] {
        var result: [PersonnelRosterEntry] = []
        var seen = Set<String>()
        for chunk in chunks {
            if let regex = rolePattern {
                let ns = chunk.text as NSString
                for m in regex.matches(in: chunk.text, range: NSRange(location: 0, length: ns.length)) {
                    let role = ns.substring(with: m.range(at: 1))
                    let name = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard name.count >= 2, !["某某", "本人", "不详"].contains(name), seen.insert(name).inserted else { continue }
                    result.append(PersonnelRosterEntry(name: name, role: role, coordinate: chunk.locationLabel))
                }
            }
            // 表格行：| 姓名 | 张三 | 角色 | 被告人 |
            for rawLine in chunk.text.components(separatedBy: .newlines) {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                guard line.hasPrefix("|") else { continue }
                let cells = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                guard let nameIdx = cells.firstIndex(where: { $0.contains("姓名") || $0.contains("名称") }) else { continue }
                _ = nameIdx
                if cells.count >= 2 {
                    for (i, cell) in cells.enumerated() where cell == "姓名" || cell == "人员" {
                        if i + 1 < cells.count {
                            let name = cells[i + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                            if name.count >= 2, name.count <= 6, !name.contains("姓名"), seen.insert(name).inserted {
                                let role = i + 2 < cells.count ? cells[i + 2] : ""
                                result.append(PersonnelRosterEntry(name: name, role: role, coordinate: chunk.locationLabel))
                            }
                        }
                    }
                }
            }
        }
        // 若角色提取为空，使用实体图 person 节点兜底
        if result.isEmpty {
            let graph = EvidenceEntityGraph.build(from: chunks)
            for node in graph.nodes where node.kind == "person" {
                if seen.insert(node.name).inserted {
                    result.append(PersonnelRosterEntry(name: node.name, role: "材料主体", coordinate: node.chunkIDs.first ?? ""))
                }
            }
        }
        return result
    }
}

public struct L2FileManifestEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: String { fileName }
    public var fileName: String
    public var expectedPages: Int
    public var coveredPages: [Int]
    public var missingPages: [Int]
    public var chunkCount: Int
    public var complete: Bool

    public init(fileName: String, expectedPages: Int, coveredPages: [Int], missingPages: [Int], chunkCount: Int, complete: Bool) {
        self.fileName = fileName
        self.expectedPages = expectedPages
        self.coveredPages = coveredPages
        self.missingPages = missingPages
        self.chunkCount = chunkCount
        self.complete = complete
    }
}

public struct EvidenceReconciliationReport: Codable, Hashable, Sendable {
    public var generatedAt: Date
    public var volumeGroups: [EvidenceVolumeGroup]
    public var tocEntries: [CaseFileTOCEntry]
    public var tocMissingInSource: [String]
    public var tocMissingInReport: [String]
    public var filesMissingInTOC: [String]
    public var roster: [PersonnelRosterEntry]
    public var rosterMissingInSource: [String]
    public var rosterMissingInReport: [String]
    public var l2Manifest: [L2FileManifestEntry]
    public var summaryText: String

    public init(
        generatedAt: Date = Date(),
        volumeGroups: [EvidenceVolumeGroup],
        tocEntries: [CaseFileTOCEntry],
        tocMissingInSource: [String],
        tocMissingInReport: [String],
        filesMissingInTOC: [String],
        roster: [PersonnelRosterEntry],
        rosterMissingInSource: [String],
        rosterMissingInReport: [String],
        l2Manifest: [L2FileManifestEntry],
        summaryText: String
    ) {
        self.generatedAt = generatedAt
        self.volumeGroups = volumeGroups
        self.tocEntries = tocEntries
        self.tocMissingInSource = tocMissingInSource
        self.tocMissingInReport = tocMissingInReport
        self.filesMissingInTOC = filesMissingInTOC
        self.roster = roster
        self.rosterMissingInSource = rosterMissingInSource
        self.rosterMissingInReport = rosterMissingInReport
        self.l2Manifest = l2Manifest
        self.summaryText = summaryText
    }

    public var l2Complete: Bool { l2Manifest.allSatisfy(\.complete) }
}

public enum CaseFileReconciler {
    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "《》“”\"'（）()【】[]"))
    }

    public static func reconcile(ledger: EvidenceLedger, report: String) -> EvidenceReconciliationReport {
        let chunks = ledger.chunks
        // 对账源文排除卷内目录本身的条目，避免目录里的“不存在材料”被误当成正文证据。
        let sourceChunks = chunks.filter { chunk in
            !chunk.text.contains("卷内文件目录") && !chunk.text.contains("卷内目录") && !chunk.text.contains("| 序号 | 文件名称")
        }
        let sourceAll = sourceChunks.map(\.text).joined(separator: "\n")
        let sourceNorm = normalized(sourceAll)
        let reportNorm = normalized(report)
        let toc = CaseFileTOCParser.parse(chunks: chunks)
        var tocMissingSource: [String] = []
        var tocMissingReport: [String] = []
        for entry in toc {
            let key = normalized(entry.name)
            let tokens = key.components(separatedBy: CharacterSet(charactersIn: "：:，,、;；")).filter { $0.count >= 2 }
            let inSource = !key.isEmpty && (sourceNorm.contains(key) || tokens.contains { sourceNorm.contains($0) })
            let inReport = !key.isEmpty && (reportNorm.contains(key) || tokens.contains { reportNorm.contains($0) })
            if !inSource { tocMissingSource.append(entry.name) }
            if !inReport { tocMissingReport.append(entry.name) }
        }
        // 文件未出现在目录中
        var filesMissingTOC: [String] = []
        if !toc.isEmpty {
            for file in ledger.files {
                let stem = normalized((file.name as NSString).deletingPathExtension)
                let matched = toc.contains { entry in
                    let k = normalized(entry.name)
                    return !k.isEmpty && (k.contains(stem) || stem.contains(k) || k.contains(file.name) || tokensOverlap(k, stem))
                }
                if !matched { filesMissingTOC.append(file.name) }
            }
        }
        let roster = PersonnelRosterExtractor.extract(chunks: chunks)
        var rosterMissingSource: [String] = []
        var rosterMissingReport: [String] = []
        for person in roster {
            let key = normalized(person.name)
            if !sourceNorm.contains(key) { rosterMissingSource.append(person.name) }
            if !reportNorm.contains(key) { rosterMissingReport.append(person.name) }
        }
        let manifest: [L2FileManifestEntry] = ledger.files.map { file in
            let fileChunks = chunks.filter { $0.fileName == file.name }
            let pages = Array(Set(fileChunks.map(\.pageNumber))).sorted()
            let expected = max(1, file.pageCount)
            let missing = (1...expected).filter { !pages.contains($0) }
            return L2FileManifestEntry(
                fileName: file.name,
                expectedPages: expected,
                coveredPages: pages,
                missingPages: missing,
                chunkCount: fileChunks.count,
                complete: !fileChunks.isEmpty && missing.isEmpty
            )
        }
        let groups = EvidenceVolumeGrouper.group(files: ledger.files)
        let l2OK = manifest.filter(\.complete).count
        let summary = "分卷 \(groups.count) 组；L2 完整性 \(l2OK)/\(manifest.count) 个文件；目录条目 \(toc.count) 条（源文缺失 \(tocMissingSource.count)，报告缺失 \(tocMissingReport.count)）；未入目录文件 \(filesMissingTOC.count) 个；花名册 \(roster.count) 人（源文缺失 \(rosterMissingSource.count)，报告未提及 \(rosterMissingReport.count)）。"
        return EvidenceReconciliationReport(
            volumeGroups: groups,
            tocEntries: toc,
            tocMissingInSource: tocMissingSource,
            tocMissingInReport: tocMissingReport,
            filesMissingInTOC: filesMissingTOC,
            roster: roster,
            rosterMissingInSource: rosterMissingSource,
            rosterMissingInReport: rosterMissingReport,
            l2Manifest: manifest,
            summaryText: summary
        )
    }

    private static func tokensOverlap(_ a: String, _ b: String) -> Bool {
        guard a.count >= 2, b.count >= 2 else { return false }
        var i = a.startIndex
        while i < a.index(a.endIndex, offsetBy: -1, limitedBy: a.startIndex) ?? a.endIndex {
            let next = a.index(i, offsetBy: 2)
            if next <= a.endIndex, b.contains(String(a[i..<next])) { return true }
            i = a.index(after: i)
        }
        return false
    }
}
