import Foundation

// MARK: - 交付质量强校验（16 列台账字段级）、补正指引、大白话手册、红军挑刺复核

public struct DeliveryQualityIssue: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let severity: String // error / warning / info
    public let code: String
    public let message: String

    public init(id: String = UUID().uuidString, severity: String, code: String, message: String) {
        self.id = id
        self.severity = severity
        self.code = code
        self.message = message
    }
}

public struct DeliveryQualityReport: Codable, Hashable, Sendable {
    public var passed: Bool
    public var errors: [DeliveryQualityIssue]
    public var warnings: [DeliveryQualityIssue]
    public var transcriptFieldCoverage: Double
    public var transcriptColumnsChecked: Int
    public var summary: String
    public var generatedAt: Date

    public init(passed: Bool, errors: [DeliveryQualityIssue], warnings: [DeliveryQualityIssue], transcriptFieldCoverage: Double, transcriptColumnsChecked: Int, summary: String, generatedAt: Date = Date()) {
        self.passed = passed
        self.errors = errors
        self.warnings = warnings
        self.transcriptFieldCoverage = transcriptFieldCoverage
        self.transcriptColumnsChecked = transcriptColumnsChecked
        self.summary = summary
        self.generatedAt = generatedAt
    }

    public var issueCount: Int { errors.count + warnings.count }
    public var fieldCoveragePercent: Int { Int((min(1, max(0, transcriptFieldCoverage)) * 100).rounded()) }
}

public enum EvidenceDeliveryValidator {
    /// 固定 16 列笔录台账字段映射：对每个审计证据项检查核心字段是否完整（空值/占位值视为未完成）。
    public static func validate(ledger: EvidenceLedger, legalSnapshot: LegalSourceSnapshot? = nil) -> DeliveryQualityReport {
        var errors: [DeliveryQualityIssue] = []
        var warnings: [DeliveryQualityIssue] = []

        if ledger.chunks.isEmpty {
            errors.append(.init(severity: "error", code: "L2_EMPTY", message: "L2 原文切片为空，无法生成可校对台账"))
        }
        let chunkIDs = ledger.chunks.map(\.id)
        if Set(chunkIDs).count != chunkIDs.count {
            errors.append(.init(severity: "error", code: "L2_ID_DUPLICATE", message: "L2 切片编号存在重复"))
        }
        if ledger.audit.items.isEmpty {
            errors.append(.init(severity: "error", code: "AUDIT_EMPTY", message: "证据总台账没有可校验的证据项"))
        }

        // 16 列固定台账中可由审计项直接校验的核心字段（其余列由台账模板固定填充/待核实）。
        var filled = 0
        var total = 0
        let placeholders: Set<String> = ["", "待核实", "—", "-", "无"]
        for item in ledger.audit.items {
            let fields: [(String, String, String)] = [
                ("证据编号", item.id, "error"),
                ("证据名称", item.name, "error"),
                ("证据种类/形式", item.evidenceType, "warning"),
                ("来源/取证程序", item.source, "warning"),
                ("卷页/段落坐标", item.coordinate, "error"),
                ("关键摘录/核心内容", item.excerpt, "warning"),
                ("证明目的/证明内容", item.purpose, "warning"),
                ("风险/待核实", item.risk, "warning")
            ]
            for (column, value, severity) in fields {
                total += 1
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !placeholders.contains(trimmed) {
                    filled += 1
                } else {
                    let issue = DeliveryQualityIssue(
                        severity: severity,
                        code: "TRANSCRIPT_FIELD_EMPTY",
                        message: "16 列台账「\(item.name.isEmpty ? item.id : item.name)」的「\(column)」为空或仍为占位值"
                    )
                    if severity == "error" { errors.append(issue) } else { warnings.append(issue) }
                }
            }
            if !item.verifiedInSource {
                warnings.append(.init(severity: "warning", code: "ITEM_UNVERIFIED", message: "报告证据项未在原材料定位：\(item.name)"))
            }
            if item.highlight {
                warnings.append(.init(severity: "warning", code: "ITEM_HIGHLIGHT", message: "证据项含冲突/缺口/待核实标记：\(item.name)"))
            }
        }
        let coverage = total > 0 ? Double(filled) / Double(total) : 0
        if ledger.audit.items.isEmpty == false, coverage < 0.85 {
            warnings.append(.init(severity: "warning", code: "TRANSCRIPT_COVERAGE_LOW", message: "16 列台账核心字段完整率 \(Int((coverage * 100).rounded()))%，低于 85%，建议补充来源/证明目的/质证风险"))
        }
        if ledger.audit.pendingVerificationCount > 0 {
            warnings.append(.init(severity: "warning", code: "PENDING_VERIFICATION", message: "报告仍有 \(ledger.audit.pendingVerificationCount) 处【待核实】标注"))
        }
        if let checklist = ledger.volumeDistillationChecklist() {
            if !checklist.uncoveredElements.isEmpty {
                warnings.append(.init(severity: "warning", code: "CHECKLIST_UNCOVERED", message: "案由要件 Checklist 未覆盖：\(checklist.uncoveredElements.joined(separator: "、"))"))
            }
        }
        if let snapshot = legalSnapshot {
            let unverifiedLaws = snapshot.laws.filter { !$0.verificationStatus.contains("已核验") }
            let unverifiedCases = snapshot.cases.filter { !$0.verificationStatus.contains("已核验") }
            if !unverifiedLaws.isEmpty {
                warnings.append(.init(severity: "warning", code: "LAW_UNVERIFIED", message: "有 \(unverifiedLaws.count) 条法条引用未在本地法规库核验"))
            }
            if !unverifiedCases.isEmpty {
                warnings.append(.init(severity: "warning", code: "CASE_UNVERIFIED", message: "有 \(unverifiedCases.count) 条案例引用待裁判文书原文核验"))
            }
        }
        let passed = errors.isEmpty
        let summary = "16 列台账校验：\(passed ? "通过" : "未通过")；核心字段完整率 \(Int((coverage * 100).rounded()))%，错误 \(errors.count) 项，提示 \(warnings.count) 项。"
        return DeliveryQualityReport(passed: passed, errors: errors, warnings: warnings, transcriptFieldCoverage: coverage, transcriptColumnsChecked: 8, summary: summary)
    }
}

private extension EvidenceLedger {
    func volumeDistillationChecklist() -> ChecklistCoverageReport? {
        // 仅作为可选依赖：ledger 本身不存储 volumeDistillation；保留扩展点给上层注入
        nil
    }
}

// MARK: - 证据补正指引 / 大白话手册

public enum EvidenceAuxiliaryGuidesBuilder {
    public static func supplementGuide(caseTypeTitle: String, ledger: EvidenceLedger) -> String {
        let audit = ledger.audit
        var lines: [String] = []
        lines.append("# 证据补正实操指引")
        lines.append("")
        lines.append("- 案件类型：\(caseTypeTitle)")
        lines.append("- 生成时间：\(ledger.updatedAt.formatted(date: .abbreviated, time: .shortened))")
        lines.append("- 对账覆盖率：\(audit.coveragePercent)%（\(audit.verifiedItems)/\(audit.totalReportItems)）")
        lines.append("")
        lines.append("## 一、当前证据缺口与风险")
        if audit.warnings.isEmpty && audit.pendingVerificationCount == 0 && audit.unverifiedReportItems.isEmpty {
            lines.append("- 暂未发现明显缺口；仍请核对原件。")
        }
        for warning in audit.warnings {
            lines.append("- \(warning)")
        }
        if !audit.unverifiedReportItems.isEmpty {
            lines.append("- 报告中存在但原材料未定位的证据项：" + audit.unverifiedReportItems.joined(separator: "、"))
        }
        if !audit.missingFiles.isEmpty {
            lines.append("- 报告未体现的原材料：" + audit.missingFiles.joined(separator: "、"))
        }
        if audit.pendingVerificationCount > 0 {
            lines.append("- 报告仍有 \(audit.pendingVerificationCount) 处【待核实】标注，需逐项核对原件。")
        }
        lines.append("")
        lines.append("## 二、建议补正材料（按风险排序）")
        let risky = audit.items.filter { $0.highlight || !$0.verifiedInSource }
        if risky.isEmpty {
            lines.append("- 重点核对原件与页码，补充证据来源说明。")
        } else {
            for (idx, item) in risky.enumerated() {
                lines.append("\(idx + 1). \(item.name)（\(item.coordinate.isEmpty ? "坐标待核实" : item.coordinate)）：\(item.risk.isEmpty ? "补充原件/来源及质证说明" : item.risk)")
            }
        }
        let missingPurpose = audit.items.filter { $0.purpose.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.purpose == "待核实" }
        if !missingPurpose.isEmpty {
            lines.append("")
            lines.append("## 三、待补充证明目的的证据项")
            for item in missingPurpose { lines.append("- \(item.name)（\(item.coordinate)）") }
        }
        lines.append("")
        lines.append("## 四、补正操作指引")
        lines.append("- 原件核对：逐项核对原件、完整性、签章、日期与页码，形成核对笔录。")
        lines.append("- 证据链补强：优先补齐交付凭证、资金流水、沟通记录、送达凭证及主体资格材料。")
        lines.append("- 程序性措施：视情况申请法院调取证据、申请调查令、申请证人/鉴定人出庭、申请鉴定或审计。")
        lines.append("- 电子数据：保留原始载体与提取记录，核对提取过程合法性与完整性。")
        lines.append("- 补卷后将新材料加入证据总分账，系统会冻结旧 L2 编号并续编新切片，并自动撞回 open_clues。")
        lines.append("")
        lines.append("> 本指引为本地证据对账辅助结果，不替代律师对原件、证据合法性与案件策略的独立判断。")
        return lines.joined(separator: "\n")
    }

    public static func plainHandbook(caseTypeTitle: String, ledger: EvidenceLedger, l1Summaries: [L1DisputeSummary] = []) -> String {
        var lines: [String] = []
        lines.append("# 大白话案情解读与庭审应对手册")
        lines.append("")
        lines.append("- 案件类型：\(caseTypeTitle)")
        lines.append("- 材料文件：\(ledger.files.count) 个；原文切片：\(ledger.chunks.count) 条；总字数：\(ledger.totalChars)")
        lines.append("")
        lines.append("## 一、用大白话说清这个案子")
        let facts = ledger.facts.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append(facts.isEmpty ? "（律师未填写案情说明，以下仅按现有证据材料梳理；具体案情需结合原件补充。）" : facts)
        lines.append("")
        lines.append("## 二、事情的关键时间点")
        if ledger.timeline.isEmpty {
            lines.append("- 材料中暂未自动识别到明确日期，请按原件补齐时间线。")
        } else {
            for item in ledger.timeline.prefix(30) {
                lines.append("- \(item.dateText)：\(item.event)（\(item.coordinate)）")
            }
        }
        lines.append("")
        lines.append("## 三、主要证据和证明目的")
        for item in ledger.audit.items.prefix(30) {
            lines.append("- \(item.name)：\(item.purpose.isEmpty ? "证明目的待补充" : item.purpose)（\(item.coordinate.isEmpty ? "坐标待核实" : item.coordinate)）")
        }
        lines.append("")
        lines.append("## 四、目前最大的风险点")
        if ledger.audit.warnings.isEmpty {
            lines.append("- 暂未发现明显冲突/缺口，但仍需核对原件。")
        } else {
            for warning in ledger.audit.warnings { lines.append("- \(warning)") }
        }
        lines.append("")
        lines.append("## 五、如果上庭，可能会被问什么")
        let disputes = l1Summaries.isEmpty ? ledger.audit.unverifiedReportItems.map { "\($0)是否有原件/来源佐证？" } : l1Summaries.map { "关于「\($0.category)」，我方的证据是否足以支撑？对方可能如何反驳？" }
        if disputes.isEmpty {
            lines.append("- 该证据的来源、形成时间、原件在哪里？")
            lines.append("- 该证据能否与其他证据相互印证？")
            lines.append("- 金额、日期、主体是否存在不一致？")
        } else {
            for q in disputes.prefix(8) { lines.append("- \(q)") }
        }
        lines.append("")
        lines.append("## 六、需要准备/携带的材料")
        lines.append("- 证据原件及复印件、身份证明/主体资格材料、授权委托材料。")
        lines.append("- 与争议焦点相关的合同、转账流水、聊天记录原始载体、录音录像原始文件。")
        lines.append("- 需要补充的证据清单（见《证据补正实操指引》）。")
        lines.append("")
        lines.append("> 本手册用于帮助当事人理解案情和准备材料，不构成正式法律意见；具体诉讼策略由承办律师决定。")
        return lines.joined(separator: "\n")
    }
}

// MARK: - 证据交付红军挑刺复核

public enum EvidenceRedTeamReviewBuilder {
    public static func build(caseTypeTitle: String, ledger: EvidenceLedger, report: String, legalSnapshot: LegalSourceSnapshot?, checklist: ChecklistCoverageReport? = nil) -> String {
        let audit = ledger.audit
        var lines: [String] = []
        lines.append("# 红军挑刺复核报告")
        lines.append("")
        lines.append("- 案件类型：\(caseTypeTitle)")
        lines.append("- 复核对象：证据总台账、案件提纲、阅卷报告及法源快照")
        lines.append("- 生成时间：\(Date().formatted(date: .abbreviated, time: .shortened))")
        lines.append("- 说明：本复核模拟对方律师/严格法官视角进行攻击性检查，只提示风险，不替代律师终审。")
        lines.append("")
        lines.append("## 一、事实与时间线漏洞")
        if ledger.timeline.isEmpty { lines.append("- 未抽取到明确时间线：事实经过缺少时间锚点，对方可能攻击事实不清。") }
        for warning in audit.warnings where warning.contains("待核实") || warning.contains("未体现") || warning.contains("未定位") { lines.append("- \(warning)") }
        let highlighted = audit.items.filter(\.highlight)
        if highlighted.isEmpty && ledger.timeline.isEmpty == false { lines.append("- 未发现明显冲突标记；仍需核对原件与时间线前后一致。") }
        for item in highlighted.prefix(8) { lines.append("- 【\(item.name)】\(item.risk.isEmpty ? "存在冲突/缺口标记" : item.risk)（\(item.coordinate.isEmpty ? "坐标待核实" : item.coordinate)）") }
        lines.append("")
        lines.append("## 二、证据链与证明力缺口")
        for item in audit.items.filter({ !$0.verifiedInSource }).prefix(10) {
            lines.append("- 报告证据项「\(item.name)」在原材料中未定位，可能被质疑真实性与来源。")
        }
        if !audit.missingFiles.isEmpty { lines.append("- 报告未体现原材料：" + audit.missingFiles.joined(separator: "、")) }
        lines.append("")
        lines.append("## 三、法源与案例引用风险")
        if let snapshot = legalSnapshot {
            let badLaws = snapshot.laws.filter { !$0.verificationStatus.contains("已核验") }
            let badCases = snapshot.cases.filter { !$0.verificationStatus.contains("已核验") }
            if badLaws.isEmpty && badCases.isEmpty { lines.append("- 已识别引用均已通过本地核验快照。") }
            for item in badLaws.prefix(8) { lines.append("- 法条未核验：\(item.citation)（\(item.note)）") }
            for item in badCases.prefix(8) { lines.append("- 案例待原文核验：\(item.citation)") }
        } else {
            lines.append("- 尚未生成法源核验快照。")
        }
        lines.append("")
        lines.append("## 四、对方可能的抗辩与我方弱点")
        if let checklist, !checklist.uncoveredElements.isEmpty {
            lines.append("- 要件覆盖不足：\(checklist.uncoveredElements.joined(separator: "、"))")
        }
        if ledger.audit.pendingVerificationCount > 0 { lines.append("- 报告存在 \(ledger.audit.pendingVerificationCount) 处待核实，对方可据此否认事实。") }
        if ledger.audit.warnings.isEmpty && ledger.audit.pendingVerificationCount == 0 { lines.append("- 暂未发现显著弱点；仍应准备原件与原始载体。") }
        lines.append("")
        lines.append("## 五、金额、日期与表达歧义")
        let duplicateAmounts = Dictionary(grouping: ledger.chunks, by: { _ in "" })
        _ = duplicateAmounts
        lines.append("- 核对金额大小写、币种、日期与利率是否一致，避免“左右/大约/若干”等模糊表述。")
        lines.append("- 核对当事人在不同材料中的姓名/名称/身份证号/统一社会信用代码是否一致。")
        lines.append("- 核对摘要是否把推断写成事实，所有推断应标注依据或【待核实】。")
        lines.append("")
        lines.append("## 六、优先补强清单")
        let priorities = Array((audit.missingFiles + audit.unverifiedReportItems + (checklist?.uncoveredElements ?? [])).prefix(10))
        if priorities.isEmpty {
            lines.append("1. 复核原件与页码；2. 核对所有法条现行有效；3. 准备庭审应对口径。")
        } else {
            for (i, item) in priorities.enumerated() { lines.append("\(i + 1). 补强/\(i == 0 ? "优先核对" : "核对")：\(item)") }
        }
        lines.append("")
        lines.append("> 复核包应与律师终审意见结合使用；本报告不构成对案件结果的承诺。")
        return lines.joined(separator: "\n")
    }
}
