import SwiftUI
import AppKit
import OpenLawyerCore

// MARK: - 法源核验

enum LegalSourceVerifier {
    static func verify(_ snapshot: LegalSourceSnapshot) -> LegalSourceSnapshot {
        LegalSourceSnapshot.verify(snapshot) { lawName, articleNo in
            guard let hit = LegalKnowledge.article(lawName: lawName, articleNo: articleNo) else { return nil }
            return .init(lawName: hit.lawName, articleNo: hit.articleNo, text: hit.text, status: hit.status)
        }
    }

    static func snapshot(for report: String) -> LegalSourceSnapshot {
        verify(LegalSourceSnapshot.extract(from: report))
    }
}

// MARK: - 证据总台账 Excel 导出

enum EvidenceLedgerExporter {
    static func buildWorkbook(record: EvidenceReviewRecord, ledger: EvidenceLedger) -> Data? {
        let caseName = record.caseTypeTitle
        let isCriminal = record.caseType == .criminal
        let audit = ledger.audit

        var infoRows: [[XLSXCell]] = [
            [XLSXCell("项目", style: .header), XLSXCell("内容", style: .header)],
            [XLSXCell("案件类型"), XLSXCell(caseName)],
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

        let sheets: [XLSXSheet] = [
            XLSXSheet(name: "案件信息", columns: ["项目", "内容"], rows: Array(infoRows.dropFirst()), columnWidths: [22, 80]),
            XLSXSheet(name: "证据总台账", columns: ledgerColumns, rows: ledgerRows, columnWidths: isCriminal ? [6, 12, 24, 20, 22, 26, 30, 34, 28, 22] : [6, 12, 24, 22, 26, 30, 34, 28, 22]),
            XLSXSheet(name: "L1分类索引", columns: ["索引编号", "证据类别", "涉及文件", "切片数", "字数", "摘要"], rows: indexRows, columnWidths: [10, 16, 30, 8, 8, 60]),
            XLSXSheet(name: "L2原文切片", columns: ["切片编号", "文件", "页", "段落", "字数", "原文"], rows: chunkRows, columnWidths: [12, 24, 6, 6, 8, 90]),
            XLSXSheet(name: "关键时间线", columns: ["序号", "时间", "事件", "坐标", "切片编号"], rows: timelineRows, columnWidths: [6, 16, 60, 30, 12]),
            XLSXSheet(name: "对账审计", columns: ["检查项", "结果"], rows: auditRows, columnWidths: [22, 80]),
            XLSXSheet(name: "法源核验", columns: ["类型", "引用", "来源类型", "核验状态", "备注"], rows: legalRows, columnWidths: [8, 30, 16, 24, 60])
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
    @State private var exportedURL: URL?

    enum Tab: String, CaseIterable, Identifiable {
        case overview = "总览 L0"
        case index = "分类索引 L1"
        case chunks = "原文切片 L2"
        case audit = "对账审计"
        case legal = "法源核验"
        var id: String { rawValue }
    }

    private var ledger: EvidenceLedger? { record.ledger }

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
                Text("\(record.caseTypeTitle) · \(ledger.files.count) 个文件 · \(ledger.chunks.count) 条切片 · 覆盖率 \(ledger.audit.coveragePercent)% · 告警 \(ledger.audit.warnings.count) 项")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if let exportedURL {
                Text("已导出：\(exportedURL.lastPathComponent)")
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.green)
                    .lineLimit(1)
            }
            Button {
                if let url = EvidenceLedgerExporter.export(record: record, ledger: ledger) {
                    exportedURL = url
                    app.showToast("已导出证据总台账：\(url.lastPathComponent)")
                    NSWorkspace.shared.open(url.deletingLastPathComponent())
                } else {
                    app.showToast("导出证据总台账失败")
                }
            } label: {
                Label("导出 Excel 总台账", systemImage: "tablecells")
                    .scaledFont(size: 11, weight: .medium)
            }
            .buttonStyle(PrimaryButtonStyle())
            .help("导出 7 个工作表：案件信息、证据总台账、L1 索引、L2 原文、时间线、对账审计、法源核验")
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Theme.panel)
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
        case .audit: audit(ledger)
        case .legal: legal(record)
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
                HStack(spacing: 8) {
                    Text("本地脱敏：\(ledger.privacyRedacted ? "已开启，共 \(ledger.redactionCount) 项（映射仅保存在本机，模型只收到代号）" : "未开启")")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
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

    private func audit(_ ledger: EvidenceLedger) -> some View {
        let audit = ledger.audit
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
                Text("法源与案例引用核验（本地离线法规库）")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("法条引用自动匹配离线法规库并标注现行效力；未命中的条文和案例均标记待核验，正式提交前须人工核对现行文本。")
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
