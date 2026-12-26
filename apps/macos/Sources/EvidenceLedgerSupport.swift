import SwiftUI
import AppKit
import OpenLawyerCore

// MARK: - 法源核验

enum LegalSourceVerifier {
    struct CacheEntry: Codable {
        var lawName: String
        var articleNo: String
        var text: String
        var status: String
        var versionDate: String?
        var sourceURL: String?
        var sourceLevel: String?
    }

    struct CaseCacheEntry: Codable {
        var citation: String
        var caseName: String?
        var court: String?
        var decisionDate: String?
        var summary: String?
        var sourceURL: String?
        var status: String?
        var sourceLevel: String?
    }

    static var cacheURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/legal/legal-source-cache.json")
    }

    static var caseCacheURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/legal/case-source-cache.json")
    }

    private static func caseCacheEntries() -> [CaseCacheEntry] {
        guard let data = try? Data(contentsOf: caseCacheURL),
              let list = try? JSONDecoder().decode([CaseCacheEntry].self, from: data) else { return [] }
        return list
    }

    private static func cacheEntries() -> [CacheEntry] {
        guard let data = try? Data(contentsOf: cacheURL),
              let list = try? JSONDecoder().decode([CacheEntry].self, from: data) else { return [] }
        return list
    }

    /// 四级渐进降级法源核验：L1 离线法规库 → L2 本地快照缓存 →（可选）L3 官方在线源 → L4 待原文核验。
    static func verify(_ snapshot: LegalSourceSnapshot, regionCode: String? = nil) -> LegalSourceSnapshot {
        let region = LegalRegions.region(code: regionCode ?? snapshot.regionCode ?? LegalRegions.currentCode)
        let cache = cacheEntries().filter { entry in
            // 缓存条目按法域隔离；旧缓存默认中国大陆
            let value = UserDefaults.standard.string(forKey: "openlawyer.legal_cache_region_\(entry.lawName)_\(entry.articleNo)") ?? (region.code == "cn" ? "cn" : "")
            return value.isEmpty ? region.code == "cn" : value == region.code
        }
        let verifiedLaws = LegalSourceSnapshot.verify(snapshot) { lawName, articleNo in
            // 非中国大陆法域：只查该法域自己的本地法规库，绝不回退使用中国法条替代
            if let hit = LegalKnowledge.article(lawName: lawName, articleNo: articleNo, regionCode: region.code) {
                let versionDate = !hit.versionDate.isEmpty ? hit.versionDate : (!hit.publishDate.isEmpty ? hit.publishDate : "版本日期待核验")
                return .init(
                    lawName: hit.lawName,
                    articleNo: hit.articleNo,
                    text: hit.text,
                    status: hit.status,
                    sourceLevel: hit.level.isEmpty ? "L1 离线法规库" : "L1 离线法规库（\(hit.level)）",
                    versionDate: versionDate,
                    validity: hit.status,
                    sourceURL: "local://laws.db/\(region.code)/\(hit.lawName)/\(hit.articleNo)"
                )
            }
            // L2 本地快照缓存（可写入官方来源版本日期/URL）
            if let hit = cache.first(where: { entry in
                (entry.lawName.contains(lawName) || lawName.contains(entry.lawName.replacingOccurrences(of: "中华人民共和国", with: "")) || entry.lawName.replacingOccurrences(of: "中华人民共和国", with: "") == lawName.replacingOccurrences(of: "中华人民共和国", with: ""))
                && entry.articleNo == articleNo
            }) {
                return .init(
                    lawName: hit.lawName,
                    articleNo: hit.articleNo,
                    text: hit.text,
                    status: hit.status,
                    sourceLevel: hit.sourceLevel ?? "L2 本地快照缓存",
                    versionDate: hit.versionDate ?? "快照日期待核验",
                    validity: hit.status,
                    sourceURL: hit.sourceURL ?? ""
                )
            }
            // L3 在线官方源本次未配置时直接落入 L4 待核验（绝不伪造已核验）
            return nil
        }
        let cases = caseCacheEntries()
        return LegalSourceSnapshot.verifyCases(verifiedLaws) { citation in
            guard let hit = cases.first(where: { $0.citation == citation }) else { return nil }
            return .init(
                citation: hit.citation,
                caseName: hit.caseName ?? "",
                court: hit.court ?? "",
                decisionDate: hit.decisionDate ?? "",
                summary: hit.summary ?? "",
                sourceURL: hit.sourceURL ?? "",
                status: hit.status ?? "现行有效",
                sourceLevel: hit.sourceLevel ?? "L2 本地案例快照"
            )
        }
    }

    static func snapshot(for report: String, regionCode: String? = nil) -> LegalSourceSnapshot {
        let region = LegalRegions.region(code: regionCode ?? LegalRegions.currentCode)
        return verify(LegalSourceSnapshot.extract(from: report, regionCode: region.code), regionCode: region.code)
    }

    @discardableResult
    static func mergeCaseCache(_ entries: [CaseCacheEntry]) -> Int {
        guard !entries.isEmpty else { return 0 }
        var combined = caseCacheEntries()
        for entry in entries {
            if let idx = combined.firstIndex(where: { $0.citation == entry.citation }) {
                combined[idx] = entry
            } else {
                combined.append(entry)
            }
        }
        if let data = try? JSONEncoder().encode(combined) {
            try? FileManager.default.createDirectory(at: caseCacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: caseCacheURL, options: .atomic)
        }
        return entries.count
    }

    /// 供律师/导入数据补充本地法源缓存（L2/L3 来源），返回写入条数。
    @discardableResult
    static func mergeCache(_ entries: [CacheEntry]) -> Int {
        guard !entries.isEmpty else { return 0 }
        var combined = cacheEntries()
        for entry in entries {
            if let idx = combined.firstIndex(where: { $0.lawName == entry.lawName && $0.articleNo == entry.articleNo }) {
                combined[idx] = entry
            } else {
                combined.append(entry)
            }
        }
        if let data = try? JSONEncoder().encode(combined) {
            try? FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: cacheURL, options: .atomic)
        }
        return entries.count
    }
}

// MARK: - 证据总台账 Excel 导出

enum EvidenceLedgerExporter {
    static func visualPrivacyTitle(_ raw: String?) -> String {
        "本机本地 OCR/解析 + 用户指定模型接口（不提供其他云端选项）"
    }

    static func buildWorkbook(record: EvidenceReviewRecord, ledger: EvidenceLedger) -> Data? {
        let caseName = record.caseTypeTitle
        let isCriminal = record.caseType == .criminal
        let audit = ledger.audit

        var infoRows: [[XLSXCell]] = [
            [XLSXCell("项目", style: .header), XLSXCell("内容", style: .header)],
            [XLSXCell("案件类型"), XLSXCell(caseName)],
            [XLSXCell("适用法域"), XLSXCell("\(record.legalRegion.flag) \(record.legalRegion.name)（\(record.legalRegion.legalSystem)）")],
            [XLSXCell("生成时间"), XLSXCell(ledger.updatedAt.formatted(date: .abbreviated, time: .shortened))],
            [XLSXCell("材料文件数"), XLSXCell("\(ledger.files.count)")],
            [XLSXCell("L2 原文切片数"), XLSXCell("\(ledger.chunks.count)")],
            [XLSXCell("L1 分类索引数"), XLSXCell("\(ledger.indexItems.count)")],
            [XLSXCell("入库字数"), XLSXCell("\(ledger.totalChars)")],
            [XLSXCell("本地脱敏"), XLSXCell(ledger.privacyRedacted ? "已开启（脱敏 \(ledger.redactionCount) 项，映射仅保存在本机）" : "未开启")],
            [XLSXCell("报告证据项"), XLSXCell("\(audit.totalReportItems) 项")],
            [XLSXCell("原材料可定位"), XLSXCell("\(audit.verifiedItems) 项（覆盖率 \(audit.coveragePercent)%）")],
            [XLSXCell("待核实标注"), XLSXCell("\(audit.pendingVerificationCount) 处")],
            [XLSXCell("风险提示"), XLSXCell(audit.warnings.isEmpty ? "暂无" : audit.warnings.joined(separator: "；"), style: audit.warnings.isEmpty ? .ok : .warn)],
            [XLSXCell("增量对比"), XLSXCell(audit.incremental?.summary ?? "首次建立证据总账")],
            [XLSXCell("电子数据治理"), XLSXCell(record.electronicSummary?.summaryText ?? "本次未发现电子数据文件")],
            [XLSXCell("大案卷按卷蒸馏"), XLSXCell(record.volumeDistillation?.summaryText ?? "未触发（材料体量未达到大案卷阈值）")],
            [XLSXCell("案由要件Checklist"), XLSXCell(record.volumeDistillation?.checklistAudit?.summary ?? "未生成")],
            [XLSXCell("本地脱敏映射"), XLSXCell(record.privacyVaultFile.map { ".lawmap 加密保存：\($0)" } ?? (ledger.privacyRedacted ? "已脱敏（映射保存在本机阅卷记录）" : "未开启"))],
            [XLSXCell("处理方式"), XLSXCell(visualPrivacyTitle(record.visualPrivacyMode))],
            [XLSXCell("沉淀技能"), XLSXCell(record.learnedSkillName ?? "无")],
            [XLSXCell("案情说明"), XLSXCell(ledger.facts.isEmpty ? "（未填写）" : ledger.facts, style: .wrap)]
        ]
        _ = infoRows

        let ledgerColumns: [String]
        if isCriminal {
            ledgerColumns = ["序号", "证据编号", "证据名称", "法定证据种类/形式", "来源/取证程序", "卷页/段落坐标", "证明内容/证明目的", "关键摘录", "合法性/质证/风险", "状态"]
        } else {
            ledgerColumns = ["序号", "证据编号", "证据名称", "证据来源/形式", "卷页/段落坐标", "证明目的", "关键摘录", "质证要点/风险", "状态"]
        }
        var ledgerRows: [[XLSXCell]] = []
        for (idx, item) in audit.items.enumerated() {
            let status = !item.verifiedInSource
                ? "报告中存在，原材料未定位"
                : (item.highlight ? "含冲突/缺口/待核实" : "已定位原文")
            let style: XLSXStyle = (!item.verifiedInSource || item.highlight) ? .warn : .wrap
            if isCriminal {
                ledgerRows.append([
                    XLSXCell("\(idx + 1)"),
                    XLSXCell(item.id),
                    XLSXCell(item.name, style: style),
                    XLSXCell(item.evidenceType.isEmpty ? item.source : item.evidenceType, style: style),
                    XLSXCell(item.source, style: style),
                    XLSXCell(item.coordinate, style: style),
                    XLSXCell(item.purpose, style: style),
                    XLSXCell(item.excerpt, style: style),
                    XLSXCell(item.risk, style: style),
                    XLSXCell(status, style: style)
                ])
            } else {
                ledgerRows.append([
                    XLSXCell("\(idx + 1)"),
                    XLSXCell(item.id),
                    XLSXCell(item.name, style: style),
                    XLSXCell(item.source.isEmpty ? item.evidenceType : item.source, style: style),
                    XLSXCell(item.coordinate, style: style),
                    XLSXCell(item.purpose, style: style),
                    XLSXCell(item.excerpt, style: style),
                    XLSXCell(item.risk, style: style),
                    XLSXCell(status, style: style)
                ])
            }
        }
        if ledgerRows.isEmpty {
            ledgerRows.append(ledgerColumns.map { _ in XLSXCell("") })
        }

        let indexRows: [[XLSXCell]] = ledger.indexItems.map { item in
            [
                XLSXCell(item.id),
                XLSXCell(item.category, style: .wrap),
                XLSXCell(item.fileNames.joined(separator: "、"), style: .wrap),
                XLSXCell("\(item.chunkIDs.count)"),
                XLSXCell("\(item.charCount)"),
                XLSXCell(item.summary, style: .wrap)
            ]
        }
        let chunkRows: [[XLSXCell]] = ledger.chunks.map { chunk in
            [
                XLSXCell(chunk.id),
                XLSXCell(chunk.fileName, style: .wrap),
                XLSXCell("\(chunk.pageNumber)"),
                XLSXCell("\(chunk.paragraphIndex)"),
                XLSXCell("\(chunk.charCount)"),
                XLSXCell(String(chunk.text.prefix(32000)), style: .wrap)
            ]
        }
        let timelineRows: [[XLSXCell]] = ledger.timeline.enumerated().map { idx, item in
            [
                XLSXCell("\(idx + 1)"),
                XLSXCell(item.dateText),
                XLSXCell(item.event, style: .wrap),
                XLSXCell(item.coordinate, style: .wrap),
                XLSXCell(item.chunkID)
            ]
        }
        var auditRows: [[XLSXCell]] = []
        auditRows.append([XLSXCell("检查项", style: .header), XLSXCell("结果", style: .header)])
        auditRows.append([XLSXCell("证据项覆盖率"), XLSXCell("\(audit.coveragePercent)%（\(audit.verifiedItems)/\(audit.totalReportItems)）", style: audit.verifiedItems == audit.totalReportItems ? .ok : .warn)])
        auditRows.append([XLSXCell("待核实标注"), XLSXCell("\(audit.pendingVerificationCount) 处", style: audit.pendingVerificationCount == 0 ? .ok : .warn)])
        for item in audit.warnings {
            auditRows.append([XLSXCell("风险提示", style: .warn), XLSXCell(item, style: .warn)])
        }
        for name in audit.missingFiles {
            auditRows.append([XLSXCell("报告未体现材料", style: .warn), XLSXCell(name, style: .warn)])
        }
        for item in audit.items where !item.verifiedInSource {
            auditRows.append([XLSXCell("未定位证据项", style: .warn), XLSXCell(item.name, style: .warn)])
        }
        for item in audit.items where item.highlight {
            auditRows.append([XLSXCell("冲突/缺口高亮", style: .warn), XLSXCell("\(item.name) · \(item.coordinate)", style: .warn)])
        }

        var legalRows: [[XLSXCell]] = []
        if let snapshot = record.legalSnapshot, !snapshot.items.isEmpty {
            for item in snapshot.items {
                let verified = item.verificationStatus.contains("已核验")
                legalRows.append([
                    XLSXCell(item.kind == "law" ? "法条" : "案例"),
                    XLSXCell(item.citation, style: .wrap),
                    XLSXCell(item.sourceType),
                    XLSXCell(item.verificationStatus, style: verified ? .ok : .warn),
                    XLSXCell(item.note, style: .wrap)
                ])
            }
        } else {
            legalRows.append([XLSXCell("—"), XLSXCell("未识别到法条/案例引用"), XLSXCell("—"), XLSXCell("—"), XLSXCell("—")])
        }

        // 第 3 表：固定 16 列笔录/证据校对台账（刑事/民商事均保留固定列头，便于律所统一校对）
        let transcriptColumns = ["序号", "证据编号", "证据名称", "证据种类/形式", "来源/取证程序", "时间", "地点", "人员", "方式/载体", "页码/段落坐标", "核心内容/原话摘录", "证明目的", "合法性审查", "真实性审查", "关联性/矛盾标记", "风险/待核实"]
        var transcriptRows: [[XLSXCell]] = []
        for (idx, item) in audit.items.enumerated() {
            let coordinate = item.coordinate.isEmpty ? "坐标待核验" : item.coordinate
            let time = ledger.timeline.first(where: { item.chunkIDs.contains($0.chunkID) })?.dateText ?? "待核实"
            let riskText = item.risk.isEmpty ? (item.highlight ? "待核实" : "无") : item.risk
            let style: XLSXStyle = (!item.verifiedInSource || item.highlight) ? .warn : .wrap
            transcriptRows.append([
                XLSXCell("\(idx + 1)"),
                XLSXCell(item.id),
                XLSXCell(item.name, style: style),
                XLSXCell(item.evidenceType.isEmpty ? "证据材料" : item.evidenceType, style: style),
                XLSXCell(item.source.isEmpty ? "待核实" : item.source, style: style),
                XLSXCell(time),
                XLSXCell("待核实", style: .muted),
                XLSXCell("待核实", style: .muted),
                XLSXCell("电子/书面材料", style: .muted),
                XLSXCell(coordinate, style: style),
                XLSXCell(item.excerpt.isEmpty ? "待核实" : item.excerpt, style: style),
                XLSXCell(item.purpose.isEmpty ? "待核实" : item.purpose, style: style),
                XLSXCell(item.highlight ? "需重点核查" : "待核实", style: style),
                XLSXCell(item.verifiedInSource ? "已定位原文" : "未定位原文", style: style),
                XLSXCell(item.highlight ? "含矛盾/缺口/待核实" : "待关联审查", style: style),
                XLSXCell(riskText, style: style)
            ])
        }
        if transcriptRows.isEmpty {
            transcriptRows.append(transcriptColumns.map { _ in XLSXCell("") })
        }
        var legalColumns = ["类型", "引用", "来源层级", "来源类型", "核验状态", "效力状态", "版本日期", "备注"]
        var legalRows8: [[XLSXCell]] = [[XLSXCell("—"), XLSXCell("未识别到法条/案例引用"), XLSXCell("—"), XLSXCell("—"), XLSXCell("—"), XLSXCell("—"), XLSXCell("—"), XLSXCell("—")]]
        if let snapshot = record.legalSnapshot, !snapshot.items.isEmpty {
            legalRows8 = snapshot.items.map { item in
                let verified = item.verificationStatus.contains("已核验")
                return [
                    XLSXCell(item.kind == "law" ? "法条" : "案例"),
                    XLSXCell(item.citation, style: .wrap),
                    XLSXCell(item.sourceLevel),
                    XLSXCell(item.sourceType),
                    XLSXCell(item.verificationStatus, style: verified ? .ok : .warn),
                    XLSXCell(item.validity),
                    XLSXCell(item.versionDate),
                    XLSXCell(item.note, style: .wrap)
                ]
            }
        }
        _ = legalColumns
        legalColumns = ["类型", "引用", "来源层级", "来源类型", "核验状态", "效力状态", "版本日期", "备注"]
        let sheets: [XLSXSheet] = [
            XLSXSheet(name: "案件信息", columns: ["项目", "内容"], rows: Array(infoRows.dropFirst()), columnWidths: [22, 80]),
            XLSXSheet(name: "证据总台账", columns: ledgerColumns, rows: ledgerRows, columnWidths: isCriminal ? [6, 12, 24, 20, 22, 26, 30, 34, 28, 22] : [6, 12, 24, 22, 26, 30, 34, 28, 22]),
            XLSXSheet(name: "笔录台账16列", columns: transcriptColumns, rows: transcriptRows, columnWidths: [6, 12, 22, 16, 18, 14, 10, 12, 14, 26, 34, 28, 18, 18, 20, 22]),
            XLSXSheet(name: "L1分类索引", columns: ["索引编号", "证据类别", "涉及文件", "切片数", "字数", "摘要"], rows: indexRows, columnWidths: [10, 16, 30, 8, 8, 60]),
            XLSXSheet(name: "L2原文切片", columns: ["切片编号", "文件", "页", "段落", "字数", "原文"], rows: chunkRows, columnWidths: [12, 24, 6, 6, 8, 90]),
            XLSXSheet(name: "关键时间线", columns: ["序号", "时间", "事件", "坐标", "切片编号"], rows: timelineRows, columnWidths: [6, 16, 60, 30, 12]),
            XLSXSheet(name: "对账审计", columns: ["检查项", "结果"], rows: auditRows, columnWidths: [22, 80]),
            XLSXSheet(name: "法源核验", columns: legalColumns, rows: legalRows8, columnWidths: [8, 30, 18, 18, 22, 12, 16, 60])
        ]
        return XLSXBuilder.build(sheets: sheets)
    }

    @discardableResult
    static func export(record: EvidenceReviewRecord, ledger: EvidenceLedger, to directory: URL? = nil) -> URL? {
        guard let data = buildWorkbook(record: record, ledger: ledger) else { return nil }
        WorkDocumentsFolder.prepare()
        let dir = directory ?? WorkDocumentsFolder.exports
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let baseName = "证据总台账-\(record.caseTypeTitle)-\(formatter.string(from: Date()))"
        var url = dir.appendingPathComponent("\(baseName).xlsx")
        var seq = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("\(baseName)-\(seq).xlsx")
            seq += 1
        }
        do {
            try data.write(to: url, options: .atomic)
            WorkDocumentHistoryStore.shared.scanNow()
            return url
        } catch {
            return nil
        }
    }
}

// MARK: - 证据总分账 UI

struct EvidenceLedgerSheetView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let record: EvidenceReviewRecord
    @State private var tab: Tab = .overview
    @State private var chunkQuery = ""
    @State private var retrievalQuery = ""
    @State private var exportedURL: URL?
    @State private var showPatchSheet = false
    @State private var supplementReading = false
    @State private var supplementMessage = ""

    enum Tab: String, CaseIterable, Identifiable {
        case overview = "总览 L0"
        case index = "分类索引 L1"
        case chunks = "原文切片 L2"
        case retrieval = "证据检索"
        case audit = "对账审计"
        case legal = "法源核验"
        var id: String { rawValue }
    }

    private var activeRecord: EvidenceReviewRecord { app.evidenceReview ?? record }
    private var ledger: EvidenceLedger? { activeRecord.ledger }

    var body: some View {
        VStack(spacing: 0) {
            if let ledger {
                header(ledger: ledger)
                Divider().overlay(Theme.border)
                tabBar(ledger)
                Divider().overlay(Theme.border)
                content(ledger)
            } else {
                headerPlaceholder
                Divider().overlay(Theme.border)
                VStack(spacing: 10) {
                    Image(systemName: "books.vertical")
                        .scaledFont(size: 28, weight: .light)
                        .foregroundStyle(Theme.muted)
                    Text("当前阅卷记录尚未生成证据总分账")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("重新阅卷或追加一次追问后，会自动建立 L0/L1/L2 证据总分账与对账审计。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(30)
            }
        }
        .frame(width: 1060, height: 740)
        .background(Theme.bg)
        .sheet(isPresented: $showPatchSheet) {
            OOXMLPatchSheet()
                .environmentObject(app)
        }
    }

    private var headerPlaceholder: some View {
        HStack(spacing: 10) {
            Text("证据总分账 · L0 / L1 / L2")
                .scaledFont(size: 14.5, weight: .semibold)
                .foregroundStyle(Theme.text)
            Spacer()
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(Theme.panel)
    }

    private func header(ledger: EvidenceLedger) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accent.opacity(0.14))
                Image(systemName: "books.vertical.fill")
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("证据总分账 · L0 / L1 / L2")
                    .scaledFont(size: 14.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("\(activeRecord.caseTypeTitle) · \(ledger.files.count) 个文件 · \(ledger.chunks.count) 条切片 · 覆盖率 \(ledger.audit.coveragePercent)% · 告警 \(ledger.audit.warnings.count) 项")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if !supplementMessage.isEmpty {
                Text(supplementMessage)
                    .scaledFont(size: 9)
                    .foregroundStyle(supplementMessage.contains("失败") ? Theme.red : Theme.green)
                    .lineLimit(1)
            }
            if let exportedURL {
                Text("已导出：\(exportedURL.lastPathComponent)")
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.green)
                    .lineLimit(1)
            }
            Button {
                if let result = EvidenceDeliveryMatrix.export(record: activeRecord, ledger: ledger) {
                    exportedURL = result.urls.first
                    app.showToast(result.message)
                    NSWorkspace.shared.open(result.urls[0].deletingLastPathComponent())
                } else {
                    app.showToast("导出交付矩阵失败")
                }
            } label: {
                Label("导出交付矩阵", systemImage: "shippingbox.fill")
                    .scaledFont(size: 11, weight: .semibold)
            }
            .buttonStyle(PrimaryButtonStyle())
            .help("一键导出：案件提纲 Word（黄色底纹标冲突）+ 8 表 16 列 Excel 总台账 + 法源/案例快照 + .lawmap + SHA-256 交付清单")
            Button {
                if let url = EvidenceLedgerExporter.export(record: activeRecord, ledger: ledger) {
                    exportedURL = url
                    EvidenceDeliveryManifest.append(type: "xlsx", fileName: url.lastPathComponent, url: url, caseType: activeRecord.caseTypeTitle)
                    app.showToast("已导出证据总台账：\(url.lastPathComponent)")
                    NSWorkspace.shared.open(url.deletingLastPathComponent())
                } else {
                    app.showToast("导出证据总台账失败")
                }
            } label: {
                Label("仅导出 Excel", systemImage: "tablecells")
                    .scaledFont(size: 11, weight: .medium)
            }
            .buttonStyle(GhostButtonStyle())
            .help("导出 8 个工作表：案件信息、证据总台账、16 列笔录台账、L1 索引、L2 原文、时间线、对账审计、法源核验")
            Button(supplementReading ? "补卷读取中…" : "追加补卷") { pickSupplementFiles() }
                .buttonStyle(GhostButtonStyle())
                .disabled(supplementReading)
                .help("追加新证据材料：旧 L2 编号冻结不变，新切片续编；自动更新对账并撞回 open_clues 未闭合线索")
            Button("原位修补") { showPatchSheet = true }
                .buttonStyle(GhostButtonStyle())
                .help("只改目标 Excel 单元格 / Word 段落，保留律师手改格式，输出 _Vn 新版本")
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.panel)
    }

    private func pickSupplementFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = EvidenceFileReader.allowedTypes
        panel.prompt = "选择要追加补卷的证据文件"
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        let urls = panel.urls
        supplementReading = true
        supplementMessage = "正在读取补卷文件…"
        Task {
            var files: [EvidenceLedgerSourceFile] = []
            for url in urls {
                let outcome = await Task.detached(priority: .userInitiated) {
                    EvidenceFileReader.read(url: url)
                }.value
                if case .success(let (text, _)) = outcome, !text.isEmpty {
                    files.append(EvidenceLedgerSourceFile(name: url.lastPathComponent, text: text))
                }
            }
            await MainActor.run {
                supplementReading = false
                if files.isEmpty {
                    supplementMessage = "补卷读取失败：没有可读取的证据文件"
                    app.showToast(supplementMessage)
                } else if app.appendEvidenceSupplement(files: files) {
                    supplementMessage = "已追加补卷 \(files.count) 个文件：旧 L2 编号冻结，新切片续编；已撞回 open_clues"
                    app.showToast(supplementMessage)
                } else {
                    supplementMessage = "追加补卷失败：当前阅卷记录没有证据总分账"
                    app.showToast(supplementMessage)
                }
            }
        }
    }

    private func tabBar(_ ledger: EvidenceLedger) -> some View {
        HStack(spacing: 6) {
            ForEach(Tab.allCases) { item in
                let selected = tab == item
                Button {
                    tab = item
                } label: {
                    HStack(spacing: 5) {
                        Text(item.rawValue)
                            .scaledFont(size: 11, weight: .medium)
                        if item == .audit, ledger.audit.warnings.count > 0 {
                            Text("\(ledger.audit.warnings.count)")
                                .scaledMono(8)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Theme.amber.opacity(0.2)))
                                .foregroundStyle(Theme.amber)
                        }
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Theme.accent.opacity(0.16) : Theme.panelAlt))
                    .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(selected ? Theme.accent.opacity(0.4) : Theme.border.opacity(0.7), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.panel)
    }

    @ViewBuilder
    private func content(_ ledger: EvidenceLedger) -> some View {
        switch tab {
        case .overview: overview(ledger)
        case .index: index(ledger)
        case .chunks: chunks(ledger)
        case .retrieval: retrieval(ledger)
        case .audit: audit(ledger)
        case .legal: legal(activeRecord)
        }
    }

    private func overview(_ ledger: EvidenceLedger) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    metricCard("材料文件", "\(ledger.files.count)", "doc.fill", Theme.accent)
                    metricCard("L2 切片", "\(ledger.chunks.count)", "square.stack.3d.up.fill", Theme.teal)
                    metricCard("L1 分类", "\(ledger.indexItems.count)", "list.bullet.rectangle.fill", Theme.purple)
                    metricCard("对账覆盖率", "\(ledger.audit.coveragePercent)%", "checkmark.shield.fill", ledger.audit.coveragePercent >= 90 ? Theme.green : Theme.amber)
                    metricCard("风险/待核实", "\(ledger.audit.warnings.count + ledger.audit.pendingVerificationCount)", "exclamationmark.triangle.fill", (ledger.audit.warnings.isEmpty && ledger.audit.pendingVerificationCount == 0) ? Theme.green : Theme.amber)
                }
                if let volume = activeRecord.volumeDistillation {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "square.stack.3d.down.right.fill")
                                .scaledFont(size: 10, weight: .semibold)
                                .foregroundStyle(Theme.purple)
                            Text("大案卷按卷蒸馏")
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            Spacer()
                            Text(volume.barrierPassed ? "L2 硬门禁通过" : "L2 硬门禁未通过")
                                .scaledMono(8.5)
                                .foregroundStyle(volume.barrierPassed ? Theme.green : Theme.red)
                        }
                        Text(volume.summaryText)
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let name = activeRecord.learnedSkillName {
                            HStack(spacing: 5) {
                                Image(systemName: "sparkles")
                                    .scaledFont(size: 9)
                                    .foregroundStyle(Theme.amber)
                                Text("已从本次大案卷沉淀技能：\(name)（可在 知识 → 技能 → 我的技能 复用）")
                                    .scaledFont(size: 9.5)
                                    .foregroundStyle(Theme.amber)
                            }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.purple.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.purple.opacity(0.25), lineWidth: 1))
                }
                if let checklist = activeRecord.volumeDistillation?.checklistAudit {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Image(systemName: "checklist.checked")
                                .scaledFont(size: 10, weight: .semibold)
                                .foregroundStyle(Theme.teal)
                            Text("案由要件 Checklist 覆盖率：\(checklist.causeName)")
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            Spacer()
                            Text("\(checklist.coveragePercent)%")
                                .scaledMono(9)
                                .foregroundStyle(checklist.coveragePercent >= 80 ? Theme.green : Theme.amber)
                        }
                        Text(checklist.summary)
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        let uncovered = checklist.elements.filter { !$0.covered }
                        if !uncovered.isEmpty {
                            Text("未覆盖要件：" + uncovered.map(\.element).joined(separator: "、"))
                                .scaledFont(size: 9.5)
                                .foregroundStyle(Theme.amber)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.teal.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.teal.opacity(0.22), lineWidth: 1))
                }
                if let electronic = activeRecord.electronicSummary, electronic.totalFiles > 0 {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: "tablecells.badge.ellipsis")
                                .scaledFont(size: 10, weight: .semibold)
                                .foregroundStyle(Theme.teal)
                            Text("电子数据治理")
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(Theme.text)
                        }
                        Text(electronic.summaryText)
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if !electronic.storedPath.isEmpty {
                            Text("SQLite 底表：\(electronic.storedPath)")
                                .scaledMono(8.5)
                                .foregroundStyle(Theme.muted)
                                .textSelection(.enabled)
                                .lineLimit(1)
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.teal.opacity(0.06)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.teal.opacity(0.22), lineWidth: 1))
                }
                HStack(spacing: 8) {
                    Text("本地脱敏：\(ledger.privacyRedacted ? "已开启，共 \(ledger.redactionCount) 项（映射仅保存在本机，模型只收到代号）" : "未开启")")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                    if let vault = activeRecord.privacyVaultFile {
                        Text("· .lawmap：\(vault)")
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.green)
                    }
                    Text("· 处理方式：本机本地 OCR/解析 + 用户指定模型接口")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Spacer()
                    if let inc = ledger.audit.incremental {
                        Text("增量：\(inc.summary)")
                            .scaledFont(size: 10)
                            .foregroundStyle(inc.isEmpty ? Theme.muted : Theme.accent)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt.opacity(0.7)))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("L0 全局总账")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text("\(ledger.files.count) 个文件 · \(ledger.totalChars) 字")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                    }
                    Text(ledger.l0Markdown)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(Theme.text.opacity(0.9))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                }
            }
            .padding(16)
        }
    }

    private func metricCard(_ title: String, _ value: String, _ symbol: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(tint)
                Text(title)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }
            Text(value)
                .scaledFont(size: 19, weight: .semibold)
                .foregroundStyle(Theme.text)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    private func index(_ ledger: EvidenceLedger) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(ledger.indexItems) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(item.id)
                                .scaledMono(9)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.purple.opacity(0.14)))
                                .foregroundStyle(Theme.purple)
                            Text(item.category)
                                .scaledFont(size: 12, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            Text("\(item.chunkIDs.count) 条切片 · \(item.charCount) 字")
                                .scaledMono(8.5)
                                .foregroundStyle(Theme.muted)
                            Spacer()
                        }
                        Text("文件：\(item.fileNames.joined(separator: "、"))")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.secondary)
                        Text(item.summary)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.text.opacity(0.85))
                            .lineLimit(2)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                }
            }
            .padding(16)
        }
    }

    private func chunks(_ ledger: EvidenceLedger) -> some View {
        let query = chunkQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = query.isEmpty ? ledger.chunks : ledger.chunks.filter {
            $0.text.localizedCaseInsensitiveContains(query) || $0.fileName.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query)
        }
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                TextField("按原文、文件名或 L2 编号搜索…", text: $chunkQuery)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11.5)
                Text("\(filtered.count) / \(ledger.chunks.count) 条")
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt))
            .padding(12)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(filtered.prefix(400)) { chunk in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(chunk.id)
                                    .scaledMono(9)
                                    .foregroundStyle(Theme.accent)
                                Text(chunk.locationLabel)
                                    .scaledFont(size: 10, weight: .medium)
                                    .foregroundStyle(Theme.text)
                                Spacer()
                                Text("\(chunk.charCount) 字")
                                    .scaledMono(8.5)
                                    .foregroundStyle(Theme.muted)
                            }
                            Text(chunk.text)
                                .scaledFont(size: 10.5)
                                .foregroundStyle(Theme.secondary)
                                .lineSpacing(2.5)
                                .textSelection(.enabled)
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border.opacity(0.8), lineWidth: 1))
                    }
                    if filtered.count > 400 {
                        Text("仅显示前 400 条，请使用搜索缩小范围；完整 L2 原文可在导出的 Excel 中查看。")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
            }
        }
    }

    private func retrieval(_ ledger: EvidenceLedger) -> some View {
        let query = retrievalQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let electronicPath = activeRecord.electronicSummary?.storedPath
        let result = EvidenceRetriever.search(ledger: ledger, query: query, limit: 12, electronicDBPath: electronicPath)
        let savedClues = ledger.openClues ?? []
        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                TextField("输入问题/关键词，例如：张三借款转账、某合同违约金…（BM25 + 反向探针 + 实体图 2–4 跳）", text: $retrievalQuery)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11.5)
                if !query.isEmpty {
                    Text(result.summary)
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt))
            .padding(12)
            if query.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .scaledFont(size: 26, weight: .light)
                        .foregroundStyle(Theme.muted)
                    Text("四路融合检索 L2 蒸馏库")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(Theme.secondary)
                    Text("BM25 关键词检索 + 反向探针回搜 + 实体图 2–4 跳路径回溯；单次返回硬熔断 ≤3,000 字，未命中自动写入待补线索。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(30)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if !savedClues.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("已保存的待补线索 open_clues（补卷时自动撞回）")
                                    .scaledFont(size: 10.5, weight: .semibold)
                                    .foregroundStyle(Theme.secondary)
                                ForEach(savedClues) { clue in
                                    HStack(alignment: .top, spacing: 6) {
                                        Image(systemName: clue.resolved ? "checkmark.circle.fill" : "circle.dotted")
                                            .scaledFont(size: 9.5)
                                            .foregroundStyle(clue.resolved ? Theme.green : Theme.amber)
                                            .padding(.top, 1)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(clue.query)
                                                .scaledFont(size: 10, weight: .medium)
                                                .foregroundStyle(Theme.text)
                                            Text(clue.resolved ? "已由补卷撞回：\(clue.relatedChunkIDs.prefix(4).joined(separator: "、"))" : clue.reason)
                                                .scaledFont(size: 9.5)
                                                .foregroundStyle(clue.resolved ? Theme.green : Theme.muted)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                        Spacer()
                                    }
                                    .padding(8)
                                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill((clue.resolved ? Theme.green : Theme.amber).opacity(0.06)))
                                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke((clue.resolved ? Theme.green : Theme.amber).opacity(0.25), lineWidth: 1))
                                }
                            }
                        }
                        if !result.openClues.isEmpty {
                            ForEach(result.openClues) { clue in
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "questionmark.circle.fill")
                                        .scaledFont(size: 10)
                                        .foregroundStyle(Theme.amber)
                                    Text("\(clue.query)：\(clue.reason)")
                                        .scaledFont(size: 10.5)
                                        .foregroundStyle(Theme.amber)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.amber.opacity(0.08)))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.amber.opacity(0.3), lineWidth: 1))
                            }
                        }
                        ForEach(result.hits) { hit in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(hit.route)
                                        .scaledMono(8)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Theme.accent.opacity(0.14)))
                                        .foregroundStyle(Theme.accent)
                                    Text(hit.chunkID)
                                        .scaledMono(8.5)
                                        .foregroundStyle(Theme.muted)
                                    Text(hit.coordinate)
                                        .scaledFont(size: 10, weight: .medium)
                                        .foregroundStyle(Theme.text)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(String(format: "score %.2f", hit.score))
                                        .scaledMono(8)
                                        .foregroundStyle(Theme.muted)
                                }
                                if !hit.matchedTerms.isEmpty {
                                    Text("命中：\(hit.matchedTerms.joined(separator: "、"))")
                                        .scaledFont(size: 9.5)
                                        .foregroundStyle(Theme.purple)
                                }
                                Text(hit.text)
                                    .scaledFont(size: 10.5)
                                    .foregroundStyle(Theme.secondary)
                                    .lineSpacing(2.5)
                                    .textSelection(.enabled)
                            }
                            .padding(9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border.opacity(0.8), lineWidth: 1))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 14)
                }
            }
        }
        .task(id: query) {
            guard !query.isEmpty else { return }
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            let res = EvidenceRetriever.search(ledger: ledger, query: query, limit: 12, electronicDBPath: electronicPath)
            if !res.openClues.isEmpty {
                app.recordEvidenceOpenClues(res.openClues)
            }
        }
    }

    private func audit(_ ledger: EvidenceLedger) -> some View {
        let audit = ledger.audit
        let reconciliation = CaseFileReconciler.reconcile(ledger: ledger, report: activeRecord.result)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("卷内目录 / 原文定位对账")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text("覆盖率 \(audit.coveragePercent)%（\(audit.verifiedItems)/\(audit.totalReportItems)）")
                            .scaledMono(9)
                            .foregroundStyle(audit.verifiedItems == audit.totalReportItems ? Theme.green : Theme.amber)
                    }
                    ProgressView(value: min(1, max(0, audit.coverageRate)))
                        .tint(audit.coverageRate >= 0.9 ? Theme.green : Theme.amber)
                    Text("待核实标注：\(audit.pendingVerificationCount) 处 · 未定位报告证据项：\(audit.unverifiedReportItems.count) 项 · 风险提示：\(audit.warnings.count) 项")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))

                let quality = EvidenceDeliveryValidator.validate(ledger: ledger, legalSnapshot: activeRecord.legalSnapshot)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("交付质量强校验（16 列台账字段级）")
                            .scaledFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text(quality.passed ? "通过" : "未通过")
                            .scaledMono(8.5)
                            .foregroundStyle(quality.passed ? Theme.green : Theme.red)
                    }
                    Text(quality.summary)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                    ForEach((quality.errors + quality.warnings).prefix(6)) { issue in
                        HStack(alignment: .top, spacing: 5) {
                            Image(systemName: issue.severity == "error" ? "xmark.octagon.fill" : "exclamationmark.triangle.fill")
                                .scaledFont(size: 8.5)
                                .foregroundStyle(issue.severity == "error" ? Theme.red : Theme.amber)
                            Text(issue.message)
                                .scaledFont(size: 9.5)
                                .foregroundStyle(issue.severity == "error" ? Theme.red : Theme.amber)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))

                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("卷宗工程三方 1:1 对账（卷内目录 / 花名册 / L2 完整性）")
                            .scaledFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text(reconciliation.l2Complete ? "L2 页码完整" : "L2 存在缺页")
                            .scaledMono(8.5)
                            .foregroundStyle(reconciliation.l2Complete ? Theme.green : Theme.amber)
                    }
                    Text(reconciliation.summaryText)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !reconciliation.volumeGroups.isEmpty {
                        Text("分卷归组：" + reconciliation.volumeGroups.map { "\($0.title)（\($0.fileNames.count) 份/\($0.totalPages) 页）" }.joined(separator: "；"))
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(3)
                    }
                    if !reconciliation.tocEntries.isEmpty {
                        Text("卷内目录命中 \(reconciliation.tocEntries.count) 条" + (reconciliation.tocMissingInSource.isEmpty ? "" : "；目录有但源文缺失：" + reconciliation.tocMissingInSource.prefix(5).joined(separator: "、")) + (reconciliation.tocMissingInReport.isEmpty ? "" : "；报告未体现目录项：" + reconciliation.tocMissingInReport.prefix(5).joined(separator: "、")))
                            .scaledFont(size: 9.5)
                            .foregroundStyle(reconciliation.tocMissingInSource.isEmpty && reconciliation.tocMissingInReport.isEmpty ? Theme.secondary : Theme.amber)
                    }
                    if !reconciliation.filesMissingInTOC.isEmpty {
                        Text("未入目录文件：\(reconciliation.filesMissingInTOC.prefix(6).joined(separator: "、"))")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.amber)
                    }
                    if !reconciliation.roster.isEmpty {
                        Text("人员花名册 \(reconciliation.roster.count) 人" + (reconciliation.rosterMissingInSource.isEmpty ? "" : "；源文未定位：" + reconciliation.rosterMissingInSource.prefix(5).joined(separator: "、")) + (reconciliation.rosterMissingInReport.isEmpty ? "" : "；报告未提及：" + reconciliation.rosterMissingInReport.prefix(5).joined(separator: "、")))
                            .scaledFont(size: 9.5)
                            .foregroundStyle(reconciliation.rosterMissingInSource.isEmpty && reconciliation.rosterMissingInReport.isEmpty ? Theme.secondary : Theme.amber)
                    }
                    let incomplete = reconciliation.l2Manifest.filter { !$0.complete }
                    if !incomplete.isEmpty {
                        Text("L2 缺页文件：" + incomplete.map { "\($0.fileName)（缺第\($0.missingPages.map(String.init).joined(separator: ","))页）" }.joined(separator: "；"))
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.amber)
                            .lineLimit(3)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))

                if !audit.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("风险提示")
                            .scaledFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(Theme.amber)
                        ForEach(audit.warnings, id: \.self) { warning in
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .scaledFont(size: 9)
                                    .foregroundStyle(Theme.amber)
                                Text(warning)
                                    .scaledFont(size: 10.5)
                                    .foregroundStyle(Theme.text.opacity(0.9))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.amber.opacity(0.08)))
                    .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.amber.opacity(0.3), lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("报告证据项与原材料定位")
                        .scaledFont(size: 11.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    ForEach(audit.items) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(item.id)
                                    .scaledMono(8.5)
                                    .foregroundStyle(Theme.accent)
                                Text(item.name)
                                    .scaledFont(size: 11, weight: .semibold)
                                    .foregroundStyle(Theme.text)
                                    .lineLimit(2)
                                Spacer()
                                Text(item.verifiedInSource ? (item.highlight ? "含风险标记" : "已定位原文") : "原材料未定位")
                                    .scaledMono(8)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill((item.verifiedInSource && !item.highlight ? Theme.green : Theme.amber).opacity(0.14)))
                                    .foregroundStyle(item.verifiedInSource && !item.highlight ? Theme.green : Theme.amber)
                            }
                            if !item.coordinate.isEmpty {
                                Text("坐标：\(item.coordinate)")
                                    .scaledFont(size: 9.5)
                                    .foregroundStyle(Theme.muted)
                            }
                            if !item.purpose.isEmpty {
                                Text("证明目的：\(item.purpose)")
                                    .scaledFont(size: 10)
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(2)
                            }
                            if !item.risk.isEmpty {
                                Text("质证/风险：\(item.risk)")
                                    .scaledFont(size: 10)
                                    .foregroundStyle(item.highlight ? Theme.amber : Theme.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(item.highlight ? Theme.amber.opacity(0.06) : Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(item.highlight ? Theme.amber.opacity(0.35) : Theme.border.opacity(0.8), lineWidth: 1))
                    }
                }
            }
            .padding(16)
        }
    }

    private func legal(_ record: EvidenceReviewRecord) -> some View {
        let snapshot = record.legalSnapshot ?? LegalSourceVerifier.snapshot(for: record.result)
        let items = snapshot.items
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("法源与案例引用核验 · \(record.legalRegion.flag) \(record.legalRegion.name)")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text(record.legalRegion.code == "cn" ? "法条引用自动匹配中国大陆离线法规库并标注现行效力；未命中的条文和案例均标记待核验，正式提交前须人工核对现行文本。" : "本案适用法域为\(record.legalRegion.name)（\(record.legalRegion.legalSystem)）：仅使用该法域本地法规库核验，绝不回退使用中国大陆法条替代；未导入或未命中时统一标记待核验，须核对当地官方法律文本/判例或由当地律师确认。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                if items.isEmpty {
                    Text("当前报告未识别到《法名》第X条或案号引用。")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 10)
                } else {
                    ForEach(items) { item in
                        let verified = item.verificationStatus.contains("已核验")
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(item.kind == "law" ? "法条" : "案例")
                                    .scaledMono(8.5)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Theme.accent.opacity(0.14)))
                                    .foregroundStyle(Theme.accent)
                                Text(item.citation)
                                    .scaledFont(size: 11.5, weight: .semibold)
                                    .foregroundStyle(Theme.text)
                                Spacer()
                                Text(item.verificationStatus)
                                    .scaledMono(8.5)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill((verified ? Theme.green : Theme.amber).opacity(0.14)))
                                    .foregroundStyle(verified ? Theme.green : Theme.amber)
                            }
                            let metaParts = [item.sourceLevel, item.validity, item.versionDate].filter { !$0.isEmpty }
                            if !metaParts.isEmpty {
                                Text(metaParts.joined(separator: " · "))
                                    .scaledMono(8.5)
                                    .foregroundStyle(Theme.muted)
                            }
                            if !item.note.isEmpty {
                                Text(item.note)
                                    .scaledFont(size: 10)
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(4)
                            }
                        }
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border.opacity(0.8), lineWidth: 1))
                    }
                }
                Text(snapshot.declaration)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.secondary)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt.opacity(0.7)))
            }
            .padding(16)
        }
    }
}


private struct OOXMLPatchSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0
    @State private var filePath = ""
    @State private var sheetIndex = "1"
    @State private var cellRef = "B2"
    @State private var oldText = ""
    @State private var newText = ""
    @State private var message = ""
    @State private var outputURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("OpenXML 原位修补")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }
            Text("只修改指定的 Excel 单元格或 Word 段落文字，保留律师手调的列宽、批注、页眉页脚、图片和未改段落；原文件不覆盖，输出 _Vn 新版本。")
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
            Picker("类型", selection: $mode) {
                Text("Excel 单元格").tag(0)
                Text("Word 段落").tag(1)
            }
            .pickerStyle(.segmented)
            HStack(spacing: 8) {
                TextField("选择 .xlsx / .docx 文件", text: $filePath)
                    .textFieldStyle(.roundedBorder)
                Button("选择文件…") {
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = mode == 0
                        ? [.init(filenameExtension: "xlsx")!]
                        : [.init(filenameExtension: "docx")!]
                    panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url { filePath = url.path }
                }
                .buttonStyle(GhostButtonStyle())
            }
            if mode == 0 {
                HStack(spacing: 8) {
                    TextField("工作表序号", text: $sheetIndex)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                    TextField("单元格，如 B3", text: $cellRef)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 120)
                    TextField("新内容", text: $newText)
                        .textFieldStyle(.roundedBorder)
                }
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    TextField("原段落文字（需与文档中文字一致）", text: $oldText)
                        .textFieldStyle(.roundedBorder)
                    TextField("替换后的文字", text: $newText)
                        .textFieldStyle(.roundedBorder)
                }
            }
            HStack {
                Button("生成 _Vn 新版本") {
                    runPatch()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(filePath.isEmpty || newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (mode == 1 && oldText.isEmpty))
                Spacer()
            }
            if !message.isEmpty {
                Text(message)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(message.contains("成功") ? Theme.green : Theme.amber)
                    .textSelection(.enabled)
            }
            if let outputURL {
                Button("在 Finder 中显示新版本") {
                    NSWorkspace.shared.activateFileViewerSelecting([outputURL])
                }
                .buttonStyle(GhostButtonStyle())
            }
        }
        .padding(20)
        .frame(width: 620)
        .background(Theme.bg)
    }

    private func runPatch() {
        let url = URL(fileURLWithPath: filePath)
        do {
            let output: URL
            if mode == 0 {
                output = try OOXMLInPlacePatcher.patchXLSXCell(
                    fileURL: url,
                    sheetIndex: Int(sheetIndex) ?? 1,
                    cellRef: cellRef.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
                    newText: newText
                )
            } else {
                output = try OOXMLInPlacePatcher.patchDOCXParagraph(
                    fileURL: url,
                    oldText: oldText,
                    newText: newText
                )
            }
            outputURL = output
            message = "原位修补成功，已生成新版本：\(output.lastPathComponent)（原文件未改动）"
            app.showToast("已生成原位修补新版本：\(output.lastPathComponent)")
        } catch {
            outputURL = nil
            message = "原位修补失败：\(error.localizedDescription)"
        }
    }
}
