import Foundation

// MARK: - L0 / L1 / L2 证据总分账

public struct EvidenceLedgerSourceFile: Sendable, Equatable {
    public var name: String
    public var text: String

    public init(name: String, text: String) {
        self.name = name
        self.text = text
    }
}

public struct EvidenceLedgerFileSummary: Codable, Hashable, Identifiable, Sendable {
    public var id: String { "\(order)-\(name)" }
    public var order: Int
    public var name: String
    public var charCount: Int
    public var pageCount: Int
    public var chunkCount: Int
    public var fingerprint: String

    public init(order: Int, name: String, charCount: Int, pageCount: Int, chunkCount: Int, fingerprint: String) {
        self.order = order
        self.name = name
        self.charCount = charCount
        self.pageCount = pageCount
        self.chunkCount = chunkCount
        self.fingerprint = fingerprint
    }
}

public struct EvidenceLedgerChunk: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var order: Int
    public var fileIndex: Int
    public var fileName: String
    public var pageNumber: Int
    public var paragraphIndex: Int
    public var text: String
    public var modelText: String
    public var charCount: Int

    public var locationLabel: String {
        "\(fileName) · 第\(pageNumber)页 · 段落\(paragraphIndex)"
    }

    public init(
        id: String,
        order: Int,
        fileIndex: Int,
        fileName: String,
        pageNumber: Int,
        paragraphIndex: Int,
        text: String,
        modelText: String
    ) {
        self.id = id
        self.order = order
        self.fileIndex = fileIndex
        self.fileName = fileName
        self.pageNumber = pageNumber
        self.paragraphIndex = paragraphIndex
        self.text = text
        self.modelText = modelText
        self.charCount = text.count
    }
}

public struct EvidenceLedgerIndexItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var category: String
    public var chunkIDs: [String]
    public var fileNames: [String]
    public var charCount: Int
    public var summary: String

    public init(id: String, category: String, chunkIDs: [String], fileNames: [String], charCount: Int, summary: String) {
        self.id = id
        self.category = category
        self.chunkIDs = chunkIDs
        self.fileNames = fileNames
        self.charCount = charCount
        self.summary = summary
    }
}

public struct EvidenceTimelineItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var dateText: String
    public var event: String
    public var coordinate: String
    public var chunkID: String

    public init(id: String, dateText: String, event: String, coordinate: String, chunkID: String) {
        self.id = id
        self.dateText = dateText
        self.event = event
        self.coordinate = coordinate
        self.chunkID = chunkID
    }
}

public struct EvidenceLedgerAuditItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var evidenceType: String
    public var source: String
    public var purpose: String
    public var excerpt: String
    public var risk: String
    public var coordinate: String
    public var chunkIDs: [String]
    public var verifiedInSource: Bool
    public var highlight: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        evidenceType: String = "",
        source: String,
        purpose: String,
        excerpt: String,
        risk: String,
        coordinate: String,
        chunkIDs: [String],
        verifiedInSource: Bool,
        highlight: Bool
    ) {
        self.id = id
        self.name = name
        self.evidenceType = evidenceType
        self.source = source
        self.purpose = purpose
        self.excerpt = excerpt
        self.risk = risk
        self.coordinate = coordinate
        self.chunkIDs = chunkIDs
        self.verifiedInSource = verifiedInSource
        self.highlight = highlight
    }
}

public struct EvidenceLedgerIncrementalDiff: Codable, Hashable, Sendable {
    public var addedFiles: [String]
    public var removedFiles: [String]
    public var changedFiles: [String]
    public var unchangedFiles: [String]
    public var addedChunkCount: Int

    public init(addedFiles: [String], removedFiles: [String], changedFiles: [String], unchangedFiles: [String], addedChunkCount: Int) {
        self.addedFiles = addedFiles
        self.removedFiles = removedFiles
        self.changedFiles = changedFiles
        self.unchangedFiles = unchangedFiles
        self.addedChunkCount = addedChunkCount
    }

    public var isEmpty: Bool {
        addedFiles.isEmpty && removedFiles.isEmpty && changedFiles.isEmpty
    }

    public var summary: String {
        if addedFiles.isEmpty && removedFiles.isEmpty && changedFiles.isEmpty && unchangedFiles.isEmpty {
            return "首次建立证据总账"
        }
        var parts: [String] = []
        if !addedFiles.isEmpty { parts.append("新增材料 \(addedFiles.count) 个") }
        if !changedFiles.isEmpty { parts.append("变更材料 \(changedFiles.count) 个") }
        if !removedFiles.isEmpty { parts.append("移除材料 \(removedFiles.count) 个") }
        if !unchangedFiles.isEmpty { parts.append("未变材料 \(unchangedFiles.count) 个") }
        return parts.joined(separator: "，")
    }
}

public struct EvidenceLedgerAudit: Codable, Hashable, Sendable {
    public var generatedAt: Date
    public var coverageRate: Double
    public var totalReportItems: Int
    public var verifiedItems: Int
    public var pendingVerificationCount: Int
    public var items: [EvidenceLedgerAuditItem]
    public var warnings: [String]
    public var missingFiles: [String]
    public var unverifiedReportItems: [String]
    public var incremental: EvidenceLedgerIncrementalDiff?

    public init(
        generatedAt: Date,
        coverageRate: Double,
        totalReportItems: Int,
        verifiedItems: Int,
        pendingVerificationCount: Int,
        items: [EvidenceLedgerAuditItem],
        warnings: [String],
        missingFiles: [String],
        unverifiedReportItems: [String],
        incremental: EvidenceLedgerIncrementalDiff?
    ) {
        self.generatedAt = generatedAt
        self.coverageRate = coverageRate
        self.totalReportItems = totalReportItems
        self.verifiedItems = verifiedItems
        self.pendingVerificationCount = pendingVerificationCount
        self.items = items
        self.warnings = warnings
        self.missingFiles = missingFiles
        self.unverifiedReportItems = unverifiedReportItems
        self.incremental = incremental
    }

    public var issueCount: Int { warnings.count + unverifiedReportItems.count }
    public var coveragePercent: Int { Int((min(1, max(0, coverageRate)) * 100).rounded()) }
}

public struct EvidenceLedger: Codable, Equatable, Sendable {
    public var id: String
    public var caseTypeRaw: String
    public var createdAt: Date
    public var updatedAt: Date
    public var facts: String
    public var files: [EvidenceLedgerFileSummary]
    public var chunks: [EvidenceLedgerChunk]
    public var indexItems: [EvidenceLedgerIndexItem]
    public var timeline: [EvidenceTimelineItem]
    public var l0Markdown: String
    public var audit: EvidenceLedgerAudit
    public var privacyRedacted: Bool
    public var redactionCount: Int
    public var totalChars: Int
    public var entityGraph: EvidenceEntityGraph?
    public var openClues: [EvidenceOpenClue]?

    public init(
        id: String = UUID().uuidString,
        caseTypeRaw: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        facts: String,
        files: [EvidenceLedgerFileSummary],
        chunks: [EvidenceLedgerChunk],
        indexItems: [EvidenceLedgerIndexItem],
        timeline: [EvidenceTimelineItem],
        l0Markdown: String,
        audit: EvidenceLedgerAudit,
        privacyRedacted: Bool,
        redactionCount: Int,
        totalChars: Int,
        entityGraph: EvidenceEntityGraph? = nil,
        openClues: [EvidenceOpenClue]? = nil
    ) {
        self.id = id
        self.caseTypeRaw = caseTypeRaw
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.facts = facts
        self.files = files
        self.chunks = chunks
        self.indexItems = indexItems
        self.timeline = timeline
        self.l0Markdown = l0Markdown
        self.audit = audit
        self.privacyRedacted = privacyRedacted
        self.redactionCount = redactionCount
        self.totalChars = totalChars
        self.entityGraph = entityGraph
        self.openClues = openClues
    }
}

public enum EvidenceLedgerBuilder {
    private static let categoryRules: [(name: String, keywords: [String])] = [
        ("合同协议", ["合同", "协议", "补充协议", "条款", "借条", "欠条"]),
        ("资金往来", ["转账", "流水", "银行", "凭证", "收据", "发票", "支付", "回单", "对账单"]),
        ("沟通记录", ["聊天", "微信", "短信", "通话", "录音", "邮件", "聊天记录"]),
        ("言词证据", ["笔录", "讯问", "询问", "陈述", "证言", "口供", "供述", "辩解"]),
        ("鉴定意见", ["鉴定", "审计", "评估", "检测", "检验", "报告"]),
        ("程序文书", ["判决", "裁定", "决定", "处罚", "复议", "通知", "送达", "程序", "起诉书", "受理"]),
        ("主体资格", ["身份证", "户籍", "工商", "登记", "营业执照", "证明", "授权"]),
        ("电子数据", ["电子数据", "数据", "服务器", "日志", "后台", "提取", "检材"])
    ]

    /// 增量补卷：旧切片编号冻结不变，新文件切片从旧最大编号继续续编。
    public static func append(
        previous: EvidenceLedger,
        newFiles: [EvidenceLedgerSourceFile],
        facts: String,
        report: String,
        privacyMapping: [String: String] = [:],
        privacyRedacted: Bool = false
    ) -> EvidenceLedger {
        let existingMax = previous.chunks.compactMap { chunk -> Int? in
            Int(chunk.id.replacingOccurrences(of: "L2-", with: ""))
        }.max() ?? 0
        var nextNumber = existingMax
        let masker = privacyMapping.isEmpty ? nil : PrivacyMasker(mapping: privacyMapping)
        var newChunks: [EvidenceLedgerChunk] = []
        var newSummaries: [EvidenceLedgerFileSummary] = []
        let startOrder = previous.files.count
        for (fileOffset, file) in newFiles.enumerated() {
            let pages = splitPages(file.text)
            var fileChunkCount = 0
            var fileChars = 0
            for (pageIndex, pageText) in pages.enumerated() {
                let paragraphs = splitParagraphs(pageText)
                for (paragraphIndex, paragraphText) in paragraphs.enumerated() {
                    nextNumber += 1
                    let modelText: String
                    if privacyMapping.isEmpty {
                        modelText = paragraphText
                    } else if privacyMapping.count <= 128 {
                        modelText = masker?.mask(paragraphText) ?? ""
                    } else {
                        // 大映射（如整批裁判文书含上千机构名）不在分账阶段逐段做正则脱敏，
                        // modelText 不参与模型调用或交付；原始正文只在本地用于检索与核验。
                        modelText = ""
                    }
                    newChunks.append(EvidenceLedgerChunk(
                        id: String(format: "L2-%05d", nextNumber),
                        order: nextNumber,
                        fileIndex: startOrder + fileOffset,
                        fileName: file.name,
                        pageNumber: pageIndex + 1,
                        paragraphIndex: paragraphIndex + 1,
                        text: paragraphText,
                        modelText: modelText
                    ))
                    fileChunkCount += 1
                    fileChars += paragraphText.count
                }
            }
            newSummaries.append(EvidenceLedgerFileSummary(
                order: startOrder + fileOffset + 1,
                name: file.name,
                charCount: fileChars,
                pageCount: pages.count,
                chunkCount: fileChunkCount,
                fingerprint: fingerprint(file.text)
            ))
        }
        let chunks = previous.chunks + newChunks
        let files = previous.files + newSummaries
        let indexItems = buildIndexItems(chunks: chunks)
        let timeline = buildTimeline(chunks: chunks)
        let incremental = diff(previous: previous, currentFiles: files, currentChunks: chunks)
        let audit = auditReport(report: report, facts: facts, chunks: chunks, files: files, incremental: incremental)
        // 补卷自动撞回 open_clues：用新切片检索未闭合线索，命中即标记 resolved 并补充关联切片。
        var clues = previous.openClues ?? []
        if !newChunks.isEmpty, !clues.isEmpty {
            for index in clues.indices where !clues[index].resolved {
                let hits = EvidenceRetriever.searchBM25(chunks: newChunks, query: clues[index].query, limit: 5)
                if !hits.isEmpty {
                    clues[index].resolved = true
                    clues[index].relatedChunkIDs = Array(Set(clues[index].relatedChunkIDs + hits.map(\.chunkID))).sorted()
                }
            }
        }
        let l0 = buildL0(
            caseTypeRaw: previous.caseTypeRaw,
            facts: facts,
            files: files,
            chunks: chunks,
            indexItems: indexItems,
            timeline: timeline,
            audit: audit,
            privacyRedacted: privacyRedacted || previous.privacyRedacted,
            redactionCount: max(previous.redactionCount, privacyMapping.count)
        )
        return EvidenceLedger(
            id: previous.id,
            caseTypeRaw: previous.caseTypeRaw,
            createdAt: previous.createdAt,
            updatedAt: Date(),
            facts: facts,
            files: files,
            chunks: chunks,
            indexItems: indexItems,
            timeline: timeline,
            l0Markdown: l0,
            audit: audit,
            privacyRedacted: privacyRedacted || previous.privacyRedacted,
            redactionCount: max(previous.redactionCount, privacyMapping.count),
            totalChars: chunks.reduce(0) { $0 + $1.charCount },
            entityGraph: EvidenceEntityGraph.build(from: chunks),
            openClues: clues
        )
    }

    public static func category(for name: String, text: String) -> String {
        let hay = (name + " " + text.prefix(220)).lowercased()
        for rule in categoryRules where rule.keywords.contains(where: { hay.contains($0) }) {
            return rule.name
        }
        return "其他材料"
    }

    public static func build(
        caseTypeRaw: String,
        facts: String,
        files: [EvidenceLedgerSourceFile],
        report: String,
        previous: EvidenceLedger? = nil,
        privacyMapping: [String: String] = [:],
        privacyRedacted: Bool = false
    ) -> EvidenceLedger {
        let now = Date()
        var summaries: [EvidenceLedgerFileSummary] = []
        var chunks: [EvidenceLedgerChunk] = []
        var totalChars = 0
        var chunkCounter = 0
        let masker = privacyMapping.isEmpty ? nil : PrivacyMasker(mapping: privacyMapping)

        for (fileIndex, file) in files.enumerated() {
            let pages = splitPages(file.text)
            var fileChunkCount = 0
            var fileChars = 0
            for (pageIndex, pageText) in pages.enumerated() {
                let paragraphs = splitParagraphs(pageText)
                for (paragraphIndex, paragraphText) in paragraphs.enumerated() {
                    chunkCounter += 1
                    let id = String(format: "L2-%05d", chunkCounter)
                    let modelText: String
                    if privacyMapping.isEmpty {
                        modelText = paragraphText
                    } else if privacyMapping.count <= 128 {
                        modelText = masker?.mask(paragraphText) ?? ""
                    } else {
                        modelText = ""
                    }
                    let chunk = EvidenceLedgerChunk(
                        id: id,
                        order: chunkCounter,
                        fileIndex: fileIndex,
                        fileName: file.name,
                        pageNumber: pageIndex + 1,
                        paragraphIndex: paragraphIndex + 1,
                        text: paragraphText,
                        modelText: modelText
                    )
                    chunks.append(chunk)
                    fileChunkCount += 1
                    fileChars += paragraphText.count
                }
            }
            totalChars += fileChars
            summaries.append(EvidenceLedgerFileSummary(
                order: fileIndex + 1,
                name: file.name,
                charCount: fileChars,
                pageCount: pages.count,
                chunkCount: fileChunkCount,
                fingerprint: fingerprint(file.text)
            ))
        }

        let indexItems = buildIndexItems(chunks: chunks)
        let timeline = buildTimeline(chunks: chunks)
        let incremental = previous.map { diff(previous: $0, currentFiles: summaries, currentChunks: chunks) }
        let audit = auditReport(report: report, facts: facts, chunks: chunks, files: summaries, incremental: incremental)
        let l0 = buildL0(
            caseTypeRaw: caseTypeRaw,
            facts: facts,
            files: summaries,
            chunks: chunks,
            indexItems: indexItems,
            timeline: timeline,
            audit: audit,
            privacyRedacted: privacyRedacted,
            redactionCount: privacyMapping.count
        )

        return EvidenceLedger(
            caseTypeRaw: caseTypeRaw,
            createdAt: now,
            updatedAt: now,
            facts: facts,
            files: summaries,
            chunks: chunks,
            indexItems: indexItems,
            timeline: timeline,
            l0Markdown: l0,
            audit: audit,
            privacyRedacted: privacyRedacted,
            redactionCount: privacyMapping.count,
            totalChars: totalChars,
            entityGraph: EvidenceEntityGraph.build(from: chunks),
            openClues: nil
        )
    }

    /// 追问更新报告后刷新 L0 与审计，不重复解析原始材料。
    public static func refresh(ledger: EvidenceLedger, report: String) -> EvidenceLedger {
        var updated = ledger
        let audit = auditReport(
            report: report,
            facts: ledger.facts,
            chunks: ledger.chunks,
            files: ledger.files,
            incremental: ledger.audit.incremental
        )
        updated.audit = audit
        updated.updatedAt = Date()
        if updated.entityGraph == nil { updated.entityGraph = EvidenceEntityGraph.build(from: updated.chunks) }
        updated.l0Markdown = buildL0(
            caseTypeRaw: ledger.caseTypeRaw,
            facts: ledger.facts,
            files: ledger.files,
            chunks: ledger.chunks,
            indexItems: ledger.indexItems,
            timeline: ledger.timeline,
            audit: audit,
            privacyRedacted: ledger.privacyRedacted,
            redactionCount: ledger.redactionCount
        )
        return updated
    }

    private static func splitPages(_ text: String) -> [String] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let pages = normalized.components(separatedBy: "\u{000C}")
        return pages.isEmpty ? [normalized] : pages
    }

    private static func splitParagraphs(_ page: String) -> [String] {
        var result: [String] = []
        var buffer: [String] = []
        var bufferLength = 0
        func flush() {
            let text = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { result.append(text) }
            buffer.removeAll(keepingCapacity: true)
            bufferLength = 0
        }
        for rawLine in page.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty {
                flush()
                continue
            }
            if bufferLength + line.count > 700, !buffer.isEmpty { flush() }
            if line.count > 1200 {
                flush()
                var index = line.startIndex
                while index < line.endIndex {
                    let end = line.index(index, offsetBy: 600, limitedBy: line.endIndex) ?? line.endIndex
                    let piece = String(line[index..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !piece.isEmpty { result.append(piece) }
                    index = end
                }
                continue
            }
            buffer.append(line)
            bufferLength += line.count + 1
            if bufferLength >= 700 { flush() }
        }
        flush()
        return result
    }

    private static func buildIndexItems(chunks: [EvidenceLedgerChunk]) -> [EvidenceLedgerIndexItem] {
        var order: [String] = []
        var grouped: [String: [EvidenceLedgerChunk]] = [:]
        for chunk in chunks {
            let cat = category(for: chunk.fileName, text: chunk.text)
            if grouped[cat] == nil { order.append(cat) }
            grouped[cat, default: []].append(chunk)
        }
        var items: [EvidenceLedgerIndexItem] = []
        for (idx, cat) in order.enumerated() {
            let list = grouped[cat] ?? []
            let fileNames = Array(NSOrderedSet(array: list.map(\.fileName))) as? [String] ?? []
            let summarySource = list.first?.text ?? ""
            let summary = summarySource
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            items.append(EvidenceLedgerIndexItem(
                id: String(format: "L1-%02d", idx + 1),
                category: cat,
                chunkIDs: list.map(\.id),
                fileNames: fileNames,
                charCount: list.reduce(0) { $0 + $1.charCount },
                summary: String(summary.prefix(90))
            ))
        }
        return items
    }

    private static func buildTimeline(chunks: [EvidenceLedgerChunk]) -> [EvidenceTimelineItem] {
        guard let regex = try? NSRegularExpression(
            pattern: #"(\d{4}\s*年\s*\d{1,2}\s*月\s*\d{1,2}\s*日|\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}\s*月\s*\d{1,2}\s*日)"#,
            options: []
        ) else { return [] }
        var seen = Set<String>()
        var result: [EvidenceTimelineItem] = []
        for chunk in chunks {
            let ns = chunk.text as NSString
            let matches = regex.matches(in: chunk.text, range: NSRange(location: 0, length: ns.length))
            guard let first = matches.first else { continue }
            let dateText = ns.substring(with: first.range).replacingOccurrences(of: " ", with: "")
            let line = chunk.text
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let event = String(line.prefix(110))
            let key = dateText + "|" + event
            guard seen.insert(key).inserted else { continue }
            result.append(EvidenceTimelineItem(
                id: "TL-\(result.count + 1)",
                dateText: dateText,
                event: event,
                coordinate: chunk.locationLabel,
                chunkID: chunk.id
            ))
            if result.count >= 80 { break }
        }
        return result
    }

    private static func auditReport(
        report: String,
        facts: String,
        chunks: [EvidenceLedgerChunk],
        files: [EvidenceLedgerFileSummary],
        incremental: EvidenceLedgerIncrementalDiff?
    ) -> EvidenceLedgerAudit {
        var items: [EvidenceLedgerAuditItem] = []
        let tables = markdownTables(report)
        for table in tables {
            guard let headers = table.first, headers.contains(where: { $0.contains("证据") }) else { continue }
            let headerText = headers.joined(separator: "|")
            guard headerText.contains("名称") || headerText.contains("清单") || headerText.contains("序号") else { continue }
            let rows = table.dropFirst().filter { row in
                !row.allSatisfy { cell in
                    let t = cell.trimmingCharacters(in: .whitespacesAndNewlines)
                    return t.isEmpty || t.allSatisfy { "-: ".contains($0) }
                }
            }
            let nameIndex = headers.firstIndex { $0.contains("证据名称") || $0.contains("名称") || $0.contains("证据") } ?? 1
            let typeIndex = headers.firstIndex { $0.contains("种类") || $0.contains("类型") || $0.contains("形式") }
            let sourceIndex = headers.firstIndex { $0.contains("来源") || $0.contains("提交方") || $0.contains("取证") } ?? typeIndex ?? 2
            let purposeIndex = headers.firstIndex { $0.contains("证明目的") || $0.contains("证明内容") || $0.contains("证明") } ?? 3
            let excerptIndex = headers.firstIndex { $0.contains("摘录") || $0.contains("关键内容") || $0.contains("内容") } ?? 4
            let riskIndex = headers.firstIndex { $0.contains("风险") || $0.contains("质证") || $0.contains("合法性") || $0.contains("审查") } ?? 5
            for row in rows {
                let name = cell(row, nameIndex).trimmingCharacters(in: .whitespacesAndNewlines)
                if name.isEmpty || name == "—" || name == "-" { continue }
                let source = cell(row, sourceIndex)
                let evidenceType = cell(row, typeIndex ?? sourceIndex)
                let purpose = cell(row, purposeIndex)
                let excerpt = cell(row, excerptIndex)
                let risk = cell(row, riskIndex)
                let joined = ([name, source, purpose, excerpt, risk] + row).joined(separator: " ")
                let highlight = containsConflictMarker(joined)
                let matchedChunks = matchChunks(name: name, excerpt: excerpt, chunks: chunks)
                let verified = !matchedChunks.isEmpty
                items.append(EvidenceLedgerAuditItem(
                    id: "EV-\(String(format: "%03d", items.count + 1))",
                    name: name,
                    evidenceType: evidenceType,
                    source: source,
                    purpose: purpose,
                    excerpt: excerpt,
                    risk: risk,
                    coordinate: matchedChunks.prefix(2).map(\.locationLabel).joined(separator: "；"),
                    chunkIDs: matchedChunks.prefix(4).map(\.id),
                    verifiedInSource: verified,
                    highlight: highlight
                ))
                if items.count >= 80 { break }
            }
            if !items.isEmpty { break }
        }
        if items.isEmpty {
            // 报告里没有可解析的证据表格时，按原始文件生成基础台账行，保证 Excel 可用。
            for file in files {
                let fileChunks = chunks.filter { $0.fileName == file.name }
                let excerpt = fileChunks.first?.text.replacingOccurrences(of: "\n", with: " ") ?? ""
                items.append(EvidenceLedgerAuditItem(
                    id: "EV-\(String(format: "%03d", items.count + 1))",
                    name: file.name,
                    evidenceType: "原始材料",
                    source: "原始材料",
                    purpose: "材料收录（模型报告未提供结构化证据表）",
                    excerpt: String(excerpt.prefix(120)),
                    risk: "建议由律师补全证明目的与质证要点",
                    coordinate: fileChunks.first?.locationLabel ?? "\(file.name) · 第1页 · 段落1",
                    chunkIDs: fileChunks.prefix(4).map(\.id),
                    verifiedInSource: true,
                    highlight: false
                ))
            }
        }

        let allText = chunks.map(\.text).joined(separator: "\n")
        let compactAll = allText.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        var missingFiles: [String] = []
        for file in files {
            let stem = (file.name as NSString).deletingPathExtension
            let candidates = [file.name, stem].filter { $0.count >= 2 }
            let inReport = candidates.contains { report.contains($0) }
            if !inReport, !compactAll.isEmpty {
                missingFiles.append(file.name)
            }
        }
        let unverifiedNames = items.filter { !$0.verifiedInSource }.map(\.name)
        var warnings: [String] = []
        if !missingFiles.isEmpty {
            warnings.append("报告未体现的材料 \(missingFiles.count) 个：" + missingFiles.prefix(6).joined(separator: "、"))
        }
        if !unverifiedNames.isEmpty {
            warnings.append("报告证据项未能在原材料中定位 \(unverifiedNames.count) 项：" + unverifiedNames.prefix(6).joined(separator: "、"))
        }
        let pending = countOccurrences(of: "待核实", in: report)
        if pending > 0 {
            warnings.append("报告中仍有 \(pending) 处【待核实】标注，需核对原件")
        }
        let highlightCount = items.filter(\.highlight).count
        if highlightCount > 0 {
            warnings.append("证据台账中有 \(highlightCount) 行含冲突/缺口/风险标记（黄色高亮）")
        }
        let verifiedCount = items.filter(\.verifiedInSource).count
        let total = items.count
        let coverage = total > 0 ? Double(verifiedCount) / Double(total) : 1.0
        return EvidenceLedgerAudit(
            generatedAt: Date(),
            coverageRate: coverage,
            totalReportItems: total,
            verifiedItems: verifiedCount,
            pendingVerificationCount: pending,
            items: items,
            warnings: warnings,
            missingFiles: missingFiles,
            unverifiedReportItems: unverifiedNames,
            incremental: incremental
        )
    }

    private static func cell(_ row: [String], _ index: Int) -> String {
        guard index >= 0, index < row.count else { return "" }
        return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func matchChunks(name: String, excerpt: String, chunks: [EvidenceLedgerChunk]) -> [EvidenceLedgerChunk] {
        let rawTokens = [name, excerpt]
            .flatMap { $0.components(separatedBy: CharacterSet(charactersIn: " \n\t，。；：、（）()【】[]《》“”\"'—-")) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 }
        let tokens = Array(Set(rawTokens)).sorted { $0.count > $1.count }
        guard !tokens.isEmpty else { return [] }
        var matches: [EvidenceLedgerChunk] = []
        for chunk in chunks {
            if tokens.contains(where: { chunk.text.contains($0) }) {
                matches.append(chunk)
                if matches.count >= 4 { break }
            }
        }
        return matches
    }

    private static func containsConflictMarker(_ text: String) -> Bool {
        ["待核实", "矛盾", "冲突", "不一致", "缺口", "未提取", "非法", "存疑", "瑕疵", "风险较高"].contains { text.contains($0) }
    }

    private static func countOccurrences(of needle: String, in text: String) -> Int {
        guard !needle.isEmpty else { return 0 }
        return text.components(separatedBy: needle).count - 1
    }

    private static func markdownTables(_ text: String) -> [[[String]]] {
        var tables: [[[String]]] = []
        var current: [[String]] = []
        func flush() {
            if current.count >= 2 {
                let cleaned = current.filter { row in
                    !row.allSatisfy { cell in
                        let t = cell.trimmingCharacters(in: .whitespacesAndNewlines)
                        return t.isEmpty || t.allSatisfy { "-: ".contains($0) }
                    }
                }
                if cleaned.count >= 1 { tables.append(cleaned) }
            }
            current.removeAll()
        }
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("|") {
                var parts = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                if parts.first?.isEmpty == true { parts.removeFirst() }
                if parts.last?.isEmpty == true { parts.removeLast() }
                if !parts.isEmpty { current.append(parts) }
            } else if !current.isEmpty {
                flush()
            }
        }
        flush()
        return tables
    }

    private static func buildL0(
        caseTypeRaw: String,
        facts: String,
        files: [EvidenceLedgerFileSummary],
        chunks: [EvidenceLedgerChunk],
        indexItems: [EvidenceLedgerIndexItem],
        timeline: [EvidenceTimelineItem],
        audit: EvidenceLedgerAudit,
        privacyRedacted: Bool,
        redactionCount: Int
    ) -> String {
        let caseName: String
        switch caseTypeRaw.lowercased() {
        case "criminal", "刑事": caseName = "刑事案件"
        case "admin", "行政": caseName = "行政案件"
        default: caseName = "民商事案件"
        }
        var lines: [String] = []
        lines.append("# 证据总账（L0）")
        lines.append("")
        lines.append("- 案件类型：\(caseName)")
        lines.append("- 材料文件：\(files.count) 个；L2 原文切片：\(chunks.count) 条；入库字数：\(chunks.reduce(0) { $0 + $1.charCount }) 字")
        lines.append("- 本地脱敏：\(privacyRedacted ? "已开启（脱敏 \(redactionCount) 项，映射仅保存在本机）" : "未开启")")
        lines.append("- 证据对账：报告证据项 \(audit.totalReportItems) 项，原材料可定位 \(audit.verifiedItems) 项，覆盖率 \(audit.coveragePercent)%")
        lines.append("- 风险提示：\(audit.warnings.isEmpty ? "暂无" : audit.warnings.joined(separator: "；"))")
        lines.append("")
        lines.append("## 材料目录（按原卷顺序）")
        if files.isEmpty { lines.append("- 暂无材料") }
        for file in files {
            lines.append("- \(file.order). \(file.name)（\(file.pageCount) 页 / \(file.chunkCount) 条切片 / \(file.charCount) 字）")
        }
        lines.append("")
        lines.append("## 分类证据索引（L1）")
        if indexItems.isEmpty { lines.append("- 暂无索引") }
        for item in indexItems {
            lines.append("- [\(item.id)] \(item.category)：\(item.fileNames.joined(separator: "、"))（\(item.chunkIDs.count) 条切片）— \(item.summary)")
        }
        lines.append("")
        lines.append("## 关键时间线（自动抽取）")
        if timeline.isEmpty { lines.append("- 未识别到明确日期节点，请结合原文核对。") }
        for item in timeline.prefix(30) {
            lines.append("- \(item.dateText)｜\(item.event)｜\(item.coordinate)｜\(item.chunkID)")
        }
        lines.append("")
        lines.append("## 案情说明")
        lines.append(facts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "（律师未填写案情说明）" : facts)
        return lines.joined(separator: "\n")
    }

    private static func diff(previous: EvidenceLedger, currentFiles: [EvidenceLedgerFileSummary], currentChunks: [EvidenceLedgerChunk]) -> EvidenceLedgerIncrementalDiff {
        let prevByName = Dictionary(uniqueKeysWithValues: previous.files.map { ($0.name, $0) })
        let currByName = Dictionary(uniqueKeysWithValues: currentFiles.map { ($0.name, $0) })
        var added: [String] = []
        var removed: [String] = []
        var changed: [String] = []
        var unchanged: [String] = []
        for file in currentFiles {
            if let old = prevByName[file.name] {
                if old.fingerprint == file.fingerprint { unchanged.append(file.name) } else { changed.append(file.name) }
            } else {
                added.append(file.name)
            }
        }
        for file in previous.files where currByName[file.name] == nil {
            removed.append(file.name)
        }
        let changedSet = Set(added + changed)
        let addedChunks = currentChunks.filter { changedSet.contains($0.fileName) }.count
        return EvidenceLedgerIncrementalDiff(
            addedFiles: added,
            removedFiles: removed,
            changedFiles: changed,
            unchangedFiles: unchanged,
            addedChunkCount: addedChunks
        )
    }

    private static func fingerprint(_ text: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(format: "%016llx", hash)
    }
}
