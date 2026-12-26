import Foundation
import OpenLawyerCore

/// 大案卷按卷蒸馏执行器：L2 中性蒸馏硬门禁 → L1 争点 Map-Reduce → L0 全局总账。
enum LargeCaseDistiller {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func shouldUse(files: [EvidenceLedgerSourceFile], caseTypeRaw: String) -> Bool {
        let totalChars = files.reduce(0) { $0 + $1.text.count }
        let totalPages = files.reduce(0) { $0 + max(1, $1.text.components(separatedBy: "\u{000C}").count) }
        return totalChars > 60_000 || totalPages > 30 || files.count >= 8
    }

    private static func callModel(settings: AppSettings, system: String, user: String, temperature: Double = 0.15) async -> String? {
        do {
            let reply = try await LLMClient().completeLong(
                settings: settings,
                system: system,
                user: user,
                temperature: temperature,
                maxTokens: 8192,
                maxRounds: 5,
                allowReasoningFallback: false
            )
            let cleaned = DocumentTextCleaner.clean(reply).trimmingCharacters(in: .whitespacesAndNewlines)
            let text = cleaned.isEmpty ? reply.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
            return text.isEmpty ? nil : text
        } catch {
            return nil
        }
    }

    static func run(
        files: [EvidenceLedgerSourceFile],
        caseTypeRaw: String,
        caseTypeTitle: String,
        facts: String,
        settings: AppSettings,
        skillContext: String,
        legalRegionCode: String = LegalRegions.currentCode,
        progress: @escaping @Sendable (Double, String) async -> Void
    ) async throws -> VolumeDistillationResult {
        let legalRule = LegalRegions.promptRule(code: legalRegionCode)
        let legalRegionName = LegalRegions.region(code: legalRegionCode).name
        let tasks = VolumeDistillationPlanner.plan(files: files)
        guard !tasks.isEmpty else { throw Failure(message: "按卷蒸馏未生成有效任务：材料内容为空或分页异常。") }
        let l2System = VolumeDistillationPlanner.l2SystemPrompt(caseTypeRaw: caseTypeRaw)
            + "\n\n" + legalRule
            + (skillContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : "\n\n本次阅卷技能/专家规范：\n" + String(skillContext.prefix(12_000)))
        var unitsByTask: [String: String] = [:]
        var attempts = 0
        let maxL2Rounds = 2
        while attempts < maxL2Rounds {
            let pending = tasks.filter { (unitsByTask[$0.id] ?? "").isEmpty }
            if pending.isEmpty { break }
            for (index, task) in pending.enumerated() {
                let done = tasks.count - pending.count + index
                let fraction = 0.05 + 0.50 * Double(done) / Double(max(1, tasks.count))
                await progress(fraction, "L2 按卷中性蒸馏 \(done + 1)/\(tasks.count)：\(task.id) · \(task.pageRanges.joined(separator: "；"))")
                let user = VolumeDistillationPlanner.l2UserPrompt(task: task, caseTypeTitle: "适用法域：\(legalRegionName)；\(caseTypeTitle)", facts: facts)
                if let result = await callModel(settings: settings, system: l2System, user: user) {
                    unitsByTask[task.id] = result
                }
            }
            attempts += 1
        }
        let units: [L2DistilledUnit] = tasks.compactMap { task in
            guard let text = unitsByTask[task.id], !text.isEmpty else { return nil }
            return L2DistilledUnit(
                id: "L2D-\(task.id)",
                taskID: task.id,
                volumeIndex: task.volumeIndex,
                volumeTitle: task.volumeTitle,
                fileNames: task.fileNames,
                pageRanges: task.pageRanges,
                distilledText: text,
                charCount: text.count
            )
        }
        let barrier = VolumeDistillationPlanner.barrier(plannedTaskIDs: tasks.map(\.id), completed: units)
        guard barrier.passed else {
            await progress(0.55, "L2 完整性硬门禁未通过，缺失任务：\(barrier.missing.joined(separator: "、"))，已阻止进入 L1/L0")
            throw Failure(message: "L2 完整性硬门禁未通过：缺失蒸馏任务 \(barrier.missing.joined(separator: "、"))。请重试阅卷或检查模型输出长度。")
        }

        // L1：按证据/争点类别聚合；单类别超过 12,000 字自动 Map-Reduce。
        var categoryOrder: [String] = []
        var grouped: [String: [L2DistilledUnit]] = [:]
        for unit in units {
            let category = EvidenceLedgerBuilder.category(for: unit.volumeTitle, text: unit.distilledText)
            if grouped[category] == nil { categoryOrder.append(category) }
            grouped[category, default: []].append(unit)
        }
        let l1System = VolumeDistillationPlanner.l1SystemPrompt(caseTypeRaw: caseTypeRaw)
            + "\n\n" + legalRule
            + (skillContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : "\n\n本次阅卷技能/专家规范：\n" + String(skillContext.prefix(12_000)))
        var l1Summaries: [L1DisputeSummary] = []
        for (catIndex, category) in categoryOrder.enumerated() {
            let list = grouped[category] ?? []
            let texts = list.map { "[\($0.taskID)｜\($0.pageRanges.joined(separator: "；"))]\n\($0.distilledText)" }
            let batches = VolumeDistillationPlanner.disputeBatches(texts: texts)
            let totalChars = texts.reduce(0) { $0 + $1.count }
            let baseFraction = 0.55 + 0.25 * Double(catIndex) / Double(max(1, categoryOrder.count))
            await progress(baseFraction, "L1 争点摘要：\(category)（\(list.count) 个 L2 任务，\(totalChars) 字，\(batches.count) 批\(batches.count > 1 ? " Map-Reduce" : " DIRECT")）")
            var summary = ""
            if batches.count <= 1 {
                let draft = texts.joined(separator: "\n\n")
                let user = """
                案件类型：\(caseTypeTitle)
                争点/证据类别：\(category)
                L2 中性事实蒸馏底稿：
                \(String(draft.prefix(40_000)))

                请输出该类别完整 L1 分类摘要：保留证据坐标（文件名/页码/任务号）、支持与不利事实、矛盾/缺口/待核实；不得编造。
                """
                summary = await callModel(settings: settings, system: l1System, user: user) ?? String(draft.prefix(4_000))
            } else {
                var mapSummaries: [String] = []
                for (batchIndex, batch) in batches.enumerated() {
                    let draft = batch.map { texts[$0] }.joined(separator: "\n\n")
                    let mapUser = VolumeDistillationPlanner.l1MapUserPrompt(category: category, draft: String(draft.prefix(40_000)), caseTypeTitle: caseTypeTitle)
                    let mapped = await callModel(settings: settings, system: l1System, user: mapUser) ?? String(draft.prefix(4_000))
                    mapSummaries.append(mapped)
                    await progress(min(0.8, baseFraction + 0.02), "L1 Map \(category)：批次 \(batchIndex + 1)/\(batches.count)")
                }
                let reduceUser = VolumeDistillationPlanner.l1ReduceUserPrompt(category: category, batchSummaries: mapSummaries, caseTypeTitle: caseTypeTitle)
                summary = await callModel(settings: settings, system: l1System, user: reduceUser) ?? mapSummaries.joined(separator: "\n\n")
            }
            l1Summaries.append(L1DisputeSummary(
                id: String(format: "L1-%02d", catIndex + 1),
                category: category,
                summary: summary,
                batchCount: batches.count,
                charCount: summary.count
            ))
        }

        // L0 全局总账
        await progress(0.82, "L0 全局总账归并：事实/程序双时间线、核心争点与正反证据对撞…")
        let fileList = files.enumerated().map { "\($0.offset + 1). \($0.element.name)（\($0.element.text.count) 字）" }.joined(separator: "\n")
        let l0System = VolumeDistillationPlanner.l0SystemPrompt(caseTypeRaw: caseTypeRaw)
            + "\n\n" + legalRule
            + (skillContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : "\n\n本次阅卷技能/专家规范：\n" + String(skillContext.prefix(12_000)))
        let l0User = VolumeDistillationPlanner.l0UserPrompt(
            caseTypeTitle: "适用法域：\(legalRegionName)；\(caseTypeTitle)",
            facts: facts,
            fileList: fileList,
            l1Summaries: l1Summaries,
            auditWarnings: ["来源字数 \(files.reduce(0) { $0 + $1.text.count })，共 \(tasks.count) 个 L2 蒸馏任务，已完成硬门禁。"]
        )
        let l0 = await callModel(settings: settings, system: l0System, user: l0User)
            ?? l1Summaries.map { "## \($0.category)\n\($0.summary)" }.joined(separator: "\n\n")
        await progress(0.95, "按卷蒸馏完成：L2 \(units.count)/\(tasks.count) 硬门禁通过，L1 \(l1Summaries.count) 类，L0 \(l0.count) 字")

        return VolumeDistillationResult(
            planTaskCount: tasks.count,
            completedTaskCount: units.count,
            barrierPassed: barrier.passed,
            missingTaskIDs: barrier.missing,
            units: units,
            l1Summaries: l1Summaries,
            l0MasterLedger: l0,
            totalSourceChars: files.reduce(0) { $0 + $1.text.count },
            totalDistilledChars: units.reduce(0) { $0 + $1.charCount } + l1Summaries.reduce(0) { $0 + $1.charCount } + l0.count
        )
    }

    /// 落盘到本机案件蒸馏目录：l0_master_ledger.md / l2_distilled / l1_dispute_summaries.md / distillation_manifest.json。
    @discardableResult
    static func writeArtifacts(recordID: String, result: VolumeDistillationResult) -> URL? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("OpenLawyer/cases/\(recordID)/01_ledger_db", isDirectory: true)
        let fm = FileManager.default
        do {
            let l2Dir = dir.appendingPathComponent("l2_distilled", isDirectory: true)
            try fm.createDirectory(at: l2Dir, withIntermediateDirectories: true)
            try result.l0MasterLedger.write(to: dir.appendingPathComponent("l0_master_ledger.md"), atomically: true, encoding: .utf8)
            let l1Text = result.l1Summaries.map { "## \($0.id) \($0.category)\n\n\($0.summary)" }.joined(separator: "\n\n---\n\n")
            try l1Text.write(to: dir.appendingPathComponent("l1_dispute_summaries.md"), atomically: true, encoding: .utf8)
            var manifest: [[String: Any]] = []
            for unit in result.units {
                let name = "\(unit.id)_\(unit.volumeTitle.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_")).md"
                let content = "# \(unit.taskID) · \(unit.volumeTitle)\n\n- 页码：\(unit.pageRanges.joined(separator: "；"))\n- 蒸馏字数：\(unit.charCount)\n\n\(unit.distilledText)\n"
                try content.write(to: l2Dir.appendingPathComponent(name), atomically: true, encoding: .utf8)
                manifest.append([
                    "task_id": unit.taskID,
                    "volume": unit.volumeTitle,
                    "file_names": unit.fileNames,
                    "page_ranges": unit.pageRanges,
                    "char_count": unit.charCount,
                    "path": "l2_distilled/\(name)"
                ])
            }
            let manifestObject: [String: Any] = [
                "plan_task_count": result.planTaskCount,
                "completed_task_count": result.completedTaskCount,
                "barrier_passed": result.barrierPassed,
                "missing_task_ids": result.missingTaskIDs,
                "total_source_chars": result.totalSourceChars,
                "total_distilled_chars": result.totalDistilledChars,
                "units": manifest
            ]
            if let data = try? JSONSerialization.data(withJSONObject: manifestObject, options: [.prettyPrinted, .sortedKeys]) {
                try data.write(to: dir.appendingPathComponent("distillation_manifest.json"), options: .atomic)
            }
            return dir
        } catch {
            return nil
        }
    }
}
