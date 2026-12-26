import Foundation

// MARK: - 大案卷按卷蒸馏：L2 硬门禁 + L1 争点 Map-Reduce + L0 总账

public struct EvidenceVolumeTask: Sendable {
    public let id: String
    public let volumeIndex: Int
    public let volumeTitle: String
    public let fileNames: [String]
    public let pageRanges: [String]
    public let charCount: Int
    public let text: String

    public init(id: String, volumeIndex: Int, volumeTitle: String, fileNames: [String], pageRanges: [String], charCount: Int, text: String) {
        self.id = id
        self.volumeIndex = volumeIndex
        self.volumeTitle = volumeTitle
        self.fileNames = fileNames
        self.pageRanges = pageRanges
        self.charCount = charCount
        self.text = text
    }
}

public struct L2DistilledUnit: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var taskID: String
    public var volumeIndex: Int
    public var volumeTitle: String
    public var fileNames: [String]
    public var pageRanges: [String]
    public var distilledText: String
    public var charCount: Int
    public var createdAt: Date

    public init(id: String, taskID: String, volumeIndex: Int, volumeTitle: String, fileNames: [String], pageRanges: [String], distilledText: String, charCount: Int, createdAt: Date = Date()) {
        self.id = id
        self.taskID = taskID
        self.volumeIndex = volumeIndex
        self.volumeTitle = volumeTitle
        self.fileNames = fileNames
        self.pageRanges = pageRanges
        self.distilledText = distilledText
        self.charCount = charCount
        self.createdAt = createdAt
    }
}

public struct L1DisputeSummary: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var category: String
    public var summary: String
    public var batchCount: Int
    public var charCount: Int

    public init(id: String, category: String, summary: String, batchCount: Int, charCount: Int) {
        self.id = id
        self.category = category
        self.summary = summary
        self.batchCount = batchCount
        self.charCount = charCount
    }
}

public struct VolumeDistillationResult: Codable, Hashable, Sendable {
    public var planTaskCount: Int
    public var completedTaskCount: Int
    public var barrierPassed: Bool
    public var missingTaskIDs: [String]
    public var units: [L2DistilledUnit]
    public var l1Summaries: [L1DisputeSummary]
    public var l0MasterLedger: String
    public var totalSourceChars: Int
    public var totalDistilledChars: Int
    public var checklistAudit: ChecklistCoverageReport?
    public var elapsedSeconds: Double?
    public var fallbackTaskIDs: [String]?
    public var createdAt: Date

    public init(planTaskCount: Int, completedTaskCount: Int, barrierPassed: Bool, missingTaskIDs: [String], units: [L2DistilledUnit], l1Summaries: [L1DisputeSummary], l0MasterLedger: String, totalSourceChars: Int, totalDistilledChars: Int, checklistAudit: ChecklistCoverageReport? = nil, elapsedSeconds: Double? = nil, fallbackTaskIDs: [String]? = nil, createdAt: Date = Date()) {
        self.planTaskCount = planTaskCount
        self.completedTaskCount = completedTaskCount
        self.barrierPassed = barrierPassed
        self.missingTaskIDs = missingTaskIDs
        self.units = units
        self.l1Summaries = l1Summaries
        self.l0MasterLedger = l0MasterLedger
        self.totalSourceChars = totalSourceChars
        self.totalDistilledChars = totalDistilledChars
        self.checklistAudit = checklistAudit
        self.elapsedSeconds = elapsedSeconds
        self.fallbackTaskIDs = fallbackTaskIDs
        self.createdAt = createdAt
    }

    public var summaryText: String {
        let timePart = elapsedSeconds.map { "；耗时 \(String(format: "%.1f", $0)) 秒" } ?? ""
        let fallbackPart = (fallbackTaskIDs?.isEmpty == false) ? "；本地摘录兜底任务 \(fallbackTaskIDs?.count ?? 0) 个（\((fallbackTaskIDs ?? []).joined(separator: "、"))）" : ""
        let base = "按卷蒸馏：\(completedTaskCount)/\(planTaskCount) 个 L2 任务完成\(barrierPassed ? "（硬门禁通过）" : "（硬门禁未通过：缺失 \(missingTaskIDs.joined(separator: "、"))）")；源文 \(totalSourceChars) 字 → 蒸馏后 \(totalDistilledChars) 字；L1 争点摘要 \(l1Summaries.count) 个\(timePart)\(fallbackPart)。"
        if let audit = checklistAudit {
            return base + "\n" + audit.summary
        }
        return base
    }
}

public enum VolumeDistillationPlanner {
    public static let maxPagesPerTask = 60
    public static let maxCharsPerTask = 55_000
    public static let l1MapThreshold = 70_000
    public static let l1BatchChars = 45_000

    /// 按文件/物理页拆分蒸馏任务：单任务不超过 60 页且不超过 55,000 字，保持原卷物理顺序。
    public static func plan(files: [EvidenceLedgerSourceFile], maxPages: Int = maxPagesPerTask, maxChars: Int = maxCharsPerTask) -> [EvidenceVolumeTask] {
        guard !files.isEmpty else { return [] }
        struct PageSlice {
            let volumeIndex: Int
            let volumeTitle: String
            let fileName: String
            let pageNumber: Int
            let text: String
        }
        var pages: [PageSlice] = []
        for (fileIndex, file) in files.enumerated() {
            let normalized = file.text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            let parts = normalized.components(separatedBy: "\u{000C}")
            for (pageIndex, part) in parts.enumerated() {
                let clean = part.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !clean.isEmpty else { continue }
                pages.append(PageSlice(volumeIndex: fileIndex + 1, volumeTitle: file.name, fileName: file.name, pageNumber: pageIndex + 1, text: clean))
            }
        }
        guard !pages.isEmpty else { return [] }
        var tasks: [EvidenceVolumeTask] = []
        var currentPages: [PageSlice] = []
        var currentChars = 0
        func flush() {
            guard !currentPages.isEmpty else { return }
            let taskIndex = tasks.count + 1
            let volumeIndex = currentPages.first?.volumeIndex ?? 1
            let title = currentPages.first?.volumeTitle ?? "卷\(volumeIndex)"
            let grouped = Dictionary(grouping: currentPages, by: \.fileName)
            let fileNames = currentPages.map(\.fileName).reduce(into: [String]()) { acc, name in
                if acc.last != name, !acc.contains(name) { acc.append(name) }
            }
            var ranges: [String] = []
            for name in fileNames {
                let nums = (grouped[name] ?? []).map(\.pageNumber).sorted()
                guard let minPage = nums.first, let maxPage = nums.last else { continue }
                ranges.append(minPage == maxPage ? "\(name) 第\(minPage)页" : "\(name) 第\(minPage)-\(maxPage)页")
            }
            let text = currentPages.map { "[页码: \($0.fileName) 第\($0.pageNumber)页]\n\($0.text)" }.joined(separator: "\n\n")
            tasks.append(EvidenceVolumeTask(
                id: String(format: "T%03d", taskIndex),
                volumeIndex: volumeIndex,
                volumeTitle: title,
                fileNames: fileNames,
                pageRanges: ranges,
                charCount: text.count,
                text: text
            ))
            currentPages.removeAll(keepingCapacity: true)
            currentChars = 0
        }
        for page in pages {
            // 单页超限时按字符切片，保证仍保留页码标记。
            if currentPages.count >= maxPages || currentChars + page.text.count > maxChars {
                flush()
            }
            if page.text.count > maxChars {
                var start = page.text.startIndex
                var pieceIndex = 1
                while start < page.text.endIndex {
                    let end = page.text.index(start, offsetBy: maxChars, limitedBy: page.text.endIndex) ?? page.text.endIndex
                    let piece = String(page.text[start..<end])
                    let wrapped = "[页码: \(page.fileName) 第\(page.pageNumber)页（分段\(pieceIndex)）]\n\(piece)"
                    let taskIndex = tasks.count + 1
                    tasks.append(EvidenceVolumeTask(
                        id: String(format: "T%03d", taskIndex),
                        volumeIndex: page.volumeIndex,
                        volumeTitle: page.volumeTitle,
                        fileNames: [page.fileName],
                        pageRanges: ["\(page.fileName) 第\(page.pageNumber)页（分段\(pieceIndex)）"],
                        charCount: wrapped.count,
                        text: wrapped
                    ))
                    pieceIndex += 1
                    start = end
                }
                continue
            }
            currentPages.append(page)
            currentChars += page.text.count
        }
        flush()
        return tasks
    }

    /// L2 完整性硬门禁：计划内每个任务都必须产出非空蒸馏结果，否则不允许进入 L1/L0。
    public static func barrier(plannedTaskIDs: [String], completed: [L2DistilledUnit]) -> (passed: Bool, missing: [String]) {
        let done = Set(completed.filter { !$0.distilledText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.map(\.taskID))
        let missing = plannedTaskIDs.filter { !done.contains($0) }
        return (missing.isEmpty && !plannedTaskIDs.isEmpty, missing)
    }

    /// L2 单任务完整性校验：防止模型为了压缩字数或提前停止导致截断/漏项。
    public static func l2ValidationIssues(task: EvidenceVolumeTask, text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var issues: [String] = []
        if trimmed.count < 120 { issues.append("蒸馏底稿过短（\(trimmed.count) 字）") }
        let endClean = trimmed.replacingOccurrences(of: #"[*_`#>\s]+$"#, with: "", options: .regularExpression)
        if EvidenceReviewCompleteness.endsAbruptly(endClean) { issues.append("结尾疑似截断") }
        let hasPageCoordinate = trimmed.range(of: #"第\s*\d+\s*[-—~至]?\s*\d*\s*页"#, options: .regularExpression) != nil
            || trimmed.range(of: #"\d+\s*[-—~至]\s*\d+\s*页"#, options: .regularExpression) != nil
            || trimmed.contains(task.id)
        if !hasPageCoordinate { issues.append("缺少页码/任务坐标") }
        let hasFile = task.fileNames.contains { name in
            let stem = (name as NSString).deletingPathExtension
            return trimmed.contains(name) || (!stem.isEmpty && trimmed.contains(stem)) || (name.count > 6 && trimmed.contains(String(name.prefix(6))))
        }
        if !hasFile && !trimmed.contains(task.id) { issues.append("未保留文件/卷册名称") }
        let markers = ["待核实", "矛盾", "缺口", "时间", "证据"]
        let hitCount = markers.filter { trimmed.contains($0) }.count
        if hitCount < 2 { issues.append("关键结构标记不足（需包含时间线/证据/矛盾缺口/待核实等）") }
        return issues
    }

    /// 当模型连续失败/超时时的本地摘录兜底：保留任务页码范围与关键原文行，确保流程不中断、不丢页。
    public static func localFallbackDistillation(task: EvidenceVolumeTask) -> String {
        var lines: [String] = []
        lines.append("【本地摘录兜底 · 模型未返回有效蒸馏底稿】")
        lines.append("任务：\(task.id)；文件：\(task.fileNames.joined(separator: "、"))；页码范围：\(task.pageRanges.joined(separator: "；"))")
        var used = 0
        let maxChars = 4_000
        for raw in task.text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if used + line.count > maxChars { break }
            // 优先保留页码标记、日期、金额、证据/待核实等关键行
            if line.hasPrefix("[页码") || line.range(of: #"\d{4}\s*[年\-/.]|\d+\s*万元|\d+\s*元|第\s*\d+\s*页|待核实|矛盾|鉴定|转账|合同|借款|判决|笔录"#, options: .regularExpression) != nil {
                lines.append(line)
                used += line.count
            }
        }
        if lines.count <= 2 {
            lines.append(String(task.text.prefix(maxChars)))
        }
        lines.append("【待核实：需核对原件】本任务由本地摘录兜底，建议后续重试模型蒸馏补全。")
        return lines.joined(separator: "\n")
    }

    /// 争点 Map-Reduce 规划：小体量 DIRECT，大体量按每批不超过 45,000 字切分。
    public static func disputeBatches(texts: [String], threshold: Int = l1MapThreshold, batchChars: Int = l1BatchChars) -> [[Int]] {
        let total = texts.reduce(0) { $0 + $1.count }
        guard total > threshold else { return texts.isEmpty ? [] : [Array(texts.indices)] }
        var batches: [[Int]] = []
        var current: [Int] = []
        var currentChars = 0
        for (index, text) in texts.enumerated() {
            if !current.isEmpty, currentChars + text.count > batchChars {
                batches.append(current)
                current = []
                currentChars = 0
            }
            if text.count > batchChars {
                if !current.isEmpty { batches.append(current); current = []; currentChars = 0 }
                batches.append([index])
                continue
            }
            current.append(index)
            currentChars += text.count
        }
        if !current.isEmpty { batches.append(current) }
        return batches
    }

    public static func l2SystemPrompt(caseTypeRaw: String) -> String {
        let scope: String
        switch caseTypeRaw.lowercased() {
        case "criminal", "刑事":
            scope = "刑事案件；只使用刑事证据种类、诉讼程序与辩护审查概念，不混入民商事请求权或行政审查表述。"
        case "admin", "行政":
            scope = "行政案件；只使用行政行为合法性审查、被告举证责任与行政诉讼程序概念，不混入刑事或民商事表述。"
        default:
            scope = "民商事案件；只使用民商事法律关系、请求权基础、证据三性与诉讼程序概念，不混入刑事或行政表述。"
        }
        return """
        你是严谨的中国执业律师证据蒸馏助手，当前为大型案卷【L2 中性事实蒸馏阶段】。案件类型：\(scope)
        必须只做中性抽取，不下定性结论、不写辩护意见、不编造：
        1. 逐页核对页码与材料单元，不得合并或跳过任何页；
        2. 输出：① 本任务页范围与材料单元核对；② 时间线（精确到原页码与原文摘录）；③ 主体与关系；④ 行为、金额与资金流转；⑤ 关键原话/笔录变化（首次/稳定/改口/翻供若材料有）；⑥ 查封扣押冻结物品及电子数据提取情况；⑦ 鉴定/审计/检验要点；⑧ 矛盾、缺口与【待核实】事项；
        3. 每一个事实句尽量附坐标（文件名 + 第X页 + 原文短引）；无法确认必须写【待核实：需核对原件】。
        4. 【严格长度控制】全文必须控制在 1,300 个汉字以内（超出视为不合格）：八部分用短句/分号列要点，每部分 1–4 条；原文短引每处≤30字；禁止整段抄录、禁止重复原文、禁止展开论证。不得漏掉关键时间、金额、人物、页码、矛盾、缺口与待核实；如信息很多，只保留最关键事实与坐标。
        输出简体中文 Markdown，直接给蒸馏底稿，不要寒暄。
        """
    }

    public static func l2UserPrompt(task: EvidenceVolumeTask, caseTypeTitle: String, facts: String) -> String {
        """
        案件类型：\(caseTypeTitle)
        当前任务：\(task.id)
        卷册/文件：\(task.fileNames.joined(separator: "、"))
        页码范围：\(task.pageRanges.joined(separator: "；"))
        材料字数：\(task.charCount)

        律师提供的案情说明（仅作背景，不得据此补造材料中没有的事实）：
        \(String(facts.prefix(4000)))

        本任务原文材料：
        \(task.text)

        请按 L2 中性事实蒸馏要求输出本任务蒸馏底稿；保留原页码坐标与文件/卷册名称；严格控制在 1,300 个汉字以内，用短句/分号要点列出关键时间、金额、人物、页码、矛盾/缺口/待核实；禁止抄录原文和冗长展开。
        """
    }

    public static func l1SystemPrompt(caseTypeRaw: String) -> String {
        """
        你是严谨的中国执业律师证据蒸馏助手，当前为【L1 争点分类摘要阶段】。案件类型：\(caseTypeRaw.lowercased())。
        依据提供的 L2 中性事实蒸馏底稿，按指定证据/争点类别输出分类摘要：
        - 保留原文页码坐标与证据出处；
        - 列出支持我方、不利我方、相互矛盾、证据缺口与待核实；
        - 不编造材料中没有的事实、法条或案号；
        - 只输出该类别的 L1 摘要，简体中文 Markdown，精炼但不得遗漏关键时间、金额、人物与原话。
        """
    }

    public static func l1MapUserPrompt(category: String, draft: String, caseTypeTitle: String) -> String {
        """
        案件类型：\(caseTypeTitle)
        争点/证据类别：\(category)
        本批 L2 蒸馏底稿（Map 阶段）：
        \(draft)
        请输出本批的中性要点与证据坐标清单（不超过 4,000 字），供后续 Reduce 合并；不得遗漏待核实与矛盾点。
        """
    }

    public static func l1ReduceUserPrompt(category: String, batchSummaries: [String], caseTypeTitle: String) -> String {
        """
        案件类型：\(caseTypeTitle)
        争点/证据类别：\(category)
        以下是同一类别分批 Map 的摘要，请归并去重为一份完整 L1 分类摘要（保留页码/切片坐标与矛盾点，不得压缩丢失关键事实）：
        \(batchSummaries.enumerated().map { "【批次\($0.offset + 1)】\n\($0.element)" }.joined(separator: "\n\n"))
        """
    }

    public static func l0SystemPrompt(caseTypeRaw: String) -> String {
        """
        你是严谨的中国执业律师证据蒸馏助手，当前为【L0 全局总账归并阶段】。案件类型：\(caseTypeRaw.lowercased())。
        依据案卷文件目录、L1 分类摘要、审计风险提示与律师案情说明，生成全局总账：
        - 事实时间线与程序时间线分开（如材料可区分）；
        - 归纳核心争点与正反证据对撞；
        - 保留风险、证据缺口、待核实事项；
        - 不编造任何材料之外的事实；输出简体中文 Markdown。
        """
    }

    public static func l0UserPrompt(caseTypeTitle: String, facts: String, fileList: String, l1Summaries: [L1DisputeSummary], auditWarnings: [String]) -> String {
        """
        案件类型：\(caseTypeTitle)
        材料目录：
        \(fileList)
        案情说明：
        \(String(facts.prefix(4000)))
        审计风险提示：
        \(auditWarnings.isEmpty ? "暂无" : auditWarnings.joined(separator: "；"))
        L1 分类摘要：
        \(l1Summaries.map { "## \($0.category)\n\($0.summary)" }.joined(separator: "\n\n"))
        请输出不超过 6,000 字的 L0 全局总账。
        """
    }
}

// MARK: - 大案卷蒸馏技能沉淀

public enum LargeCaseSkillExtractor {
    /// 从一次大案卷蒸馏分析中提炼可复用的律师自定义技能（本地保存，下次阅卷可直接调用）。
    public static func extract(
        caseTypeRaw: String,
        caseTypeTitle: String,
        ledger: EvidenceLedger,
        distillation: VolumeDistillationResult,
        report: String
    ) -> CustomSkill {
        switch caseTypeRaw.lowercased() {
        case "criminal", "刑事":
            return extract(caseTypeTitle: caseTypeTitle, caseKey: "刑事", ledger: ledger, distillation: distillation, report: report)
        case "admin", "行政":
            return extract(caseTypeTitle: caseTypeTitle, caseKey: "行政", ledger: ledger, distillation: distillation, report: report)
        default:
            return extract(caseTypeTitle: caseTypeTitle, caseKey: "民商事", ledger: ledger, distillation: distillation, report: report)
        }
    }

    private static func extract(caseTypeTitle: String, caseKey: String, ledger: EvidenceLedger, distillation: VolumeDistillationResult, report: String) -> CustomSkill {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyyMMdd"
        let categories = ledger.indexItems.map(\.category)
        let topCategories = categories.isEmpty ? "按材料类型分类" : categories.prefix(6).joined(separator: " / ")
        let warnings = ledger.audit.warnings.prefix(4).joined(separator: "；")
        let body = """
        # 大卷宗蒸馏技能 · \(caseKey)案件（由真实阅卷过程沉淀）

        适用：材料体量大（多文件/多卷/上百页）、容易出现上下文漏读、证据链断裂或表格漂移的\(caseTypeTitle)。

        ## 一、按卷 L2 中性蒸馏（原卷只读一次）
        1. 先按卷/文件/PDF 页拆分蒸馏任务：单任务不超过 50 页且不超过 35,000 字，严格保留原卷顺序、文件名、页码与材料单元。
        2. 每项任务只做中性事实抽取：时间线、主体与关系、行为/金额/资金流、关键原话及其变化、查封扣押与电子数据、鉴定/审计要点、矛盾缺口与待核实。
        3. 每条事实附坐标：文件名 + 第X页 + 原文短引；不能确认的写【待核实：需核对原件】。
        4. **L2 完整性硬门禁**：所有计划任务必须产出非空蒸馏底稿、页码 100% 覆盖；缺任何任务不得进入 L1/L0，必须重试补齐。
        ## 二、L1 争点/证据类别 Map-Reduce
        - 本案高频类别：\(topCategories)。
        - 单类别蒸馏底稿超过 12,000 字时，按每批不超过 10,000 字 Map 成要点清单（≤4,000 字/批），再 Reduce 归并；不超过阈值直接生成分类摘要。
        - 分类摘要必须保留支持/不利/矛盾/缺口/待核实与坐标。
        ## 三、L0 全局总账
        - 汇总事实时间线、程序时间线、核心争点与正反证据对撞；硬性引用 L1 摘要与审计风险，不新增材料外事实。
        ## 四、证据对账与报告
        - 报告证据项逐项回查原材料 L2 坐标；统计覆盖率、未定位证据项、报告未体现材料、【待核实】数量与冲突/缺口/风险标记。
        - 追问采用纯追加模式：完整保留原报告，只追加新增章节，不重写原报告。
        ## 五、本地隐私与法源
        - 模型调用前本地脱敏：机构名、证件号、手机号、银行卡号、邮箱及律师/律所名称替换为代号，报告本机还原；脱敏映射以 .lawmap 加密保存。
        - 法条引用按法规名+条号核验本地离线法规库，未命中与案例引用均标待核验；Word/Excel 附来源声明。
        ## 六、本案沉淀经验
        - 覆盖文件：\(ledger.files.count) 个；L2 切片：\(ledger.chunks.count) 条；按卷蒸馏任务：\(distillation.completedTaskCount)/\(distillation.planTaskCount)。
        - 本案发现的风险提示：\(warnings.isEmpty ? "暂无" : warnings)。
        - 报告字数：\(report.count) 字。

        ## 七、执行自检
        - [ ] L2 任务全部完成且页码无遗漏
        - [ ] 每个争点均区分有利/不利/矛盾/缺口
        - [ ] 报告证据项可回查原文坐标
        - [ ] 未核实内容全部标注【待核实】
        - [ ] 脱敏与法源核验已完成
        """
        return CustomSkill(
            name: "大卷宗蒸馏 · \(caseKey) · \(formatter.string(from: Date()))",
            summary: "从真实大案卷阅卷中沉淀：按卷 L2 蒸馏、完整性硬门禁、L1 争点 Map-Reduce、L0 总账、证据对账与隐私/法源规范。",
            body: body
        )
    }
}
