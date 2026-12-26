import Foundation
import CryptoKit

/// 大案卷按卷蒸馏执行器：L2 中性蒸馏硬门禁 → L1 争点 Map-Reduce → L0 全局总账。
public enum LargeCaseDistiller {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    public static func shouldUse(files: [EvidenceLedgerSourceFile], caseTypeRaw: String) -> Bool {
        let totalChars = files.reduce(0) { $0 + $1.text.count }
        let totalPages = files.reduce(0) { $0 + max(1, $1.text.components(separatedBy: "\u{000C}").count) }
        return totalChars > 60_000 || totalPages > 30 || files.count >= 8
    }

    private static let l2MaxConcurrency = 12
    private static let l1MaxConcurrency = 12

    public static func appendLog(_ message: String) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let dir = base.appendingPathComponent("OpenLawyer/logs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("large-case.log")
        let line = "[\(Date().formatted(date: .omitted, time: .standard))] \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }

    private static var l2CacheDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/cases/l2_cache", isDirectory: true)
    }

    private static func l2CacheKey(settings: AppSettings, caseTypeRaw: String, regionCode: String, task: EvidenceVolumeTask) -> String {
        let payload = "v4|\(settings.model)|\(caseTypeRaw)|\(regionCode)|\(task.id)|\(task.text)"
        let digest = SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
        return digest
    }

    private static func loadL2Cache(key: String) -> String? {
        let url = l2CacheDirectory.appendingPathComponent("\(key).txt")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func saveL2Cache(key: String, text: String) {
        let dir = l2CacheDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? text.write(to: dir.appendingPathComponent("\(key).txt"), atomically: true, encoding: .utf8)
    }

    private static func callModel(
        settings: AppSettings,
        system: String,
        user: String,
        temperature: Double = 0.15,
        maxTokens: Int = 8192,
        maxRounds: Int = 6,
        requestTimeout: TimeInterval = 90
    ) async -> String? {
        do {
            let result = try await LLMClient().completeLongStatus(
                settings: settings,
                system: system,
                user: user,
                temperature: temperature,
                maxTokens: maxTokens,
                maxRounds: maxRounds,
                allowReasoningFallback: false,
                requestTimeout: requestTimeout,
                disableThinking: true
            )
            // 达到续写轮数仍为 finish_reason=length 视为截断，返回 nil 让硬门禁重试/报错，绝不接收不完整底稿。
            guard !result.truncated else {
                appendLog("model truncated: maxTokens=\(maxTokens) maxRounds=\(maxRounds) chars=\(result.text.count)")
                return nil
            }
            let reply = result.text
            let cleaned = DocumentTextCleaner.clean(reply).trimmingCharacters(in: .whitespacesAndNewlines)
            let text = cleaned.isEmpty ? reply.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
            return text.isEmpty ? nil : text
        } catch {
            appendLog("model error: \(error.localizedDescription)")
            return nil
        }
    }

    public static func run(
        files: [EvidenceLedgerSourceFile],
        caseTypeRaw: String,
        caseTypeTitle: String,
        facts: String,
        settings: AppSettings,
        skillContext: String,
        legalRegionCode: String = LegalRegions.currentCode,
        progress: @escaping @Sendable (Double, String) async -> Void
    ) async throws -> VolumeDistillationResult {
        let distillationStart = Date()
        let legalRule = LegalRegions.promptRule(code: legalRegionCode)
        let legalRegionName = LegalRegions.region(code: legalRegionCode).name
        let tasks = VolumeDistillationPlanner.plan(files: files)
        guard !tasks.isEmpty else { throw Failure(message: "按卷蒸馏未生成有效任务：材料内容为空或分页异常。") }
        let l2System = VolumeDistillationPlanner.l2SystemPrompt(caseTypeRaw: caseTypeRaw)
            + "\n\n" + legalRule
            + (skillContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : "\n\n本次阅卷技能/专家规范：\n" + String(skillContext.prefix(12_000)))
        let settingsCopy = settings
        let titleCopy = "适用法域：\(legalRegionName)；\(caseTypeTitle)"
        var unitsByTask: [String: String] = [:]
        let maxL2Rounds = 2
        for l2Round in 0..<maxL2Rounds {
            let pending = tasks.filter { (unitsByTask[$0.id] ?? "").isEmpty }
            if pending.isEmpty { break }
            for start in stride(from: 0, to: pending.count, by: l2MaxConcurrency) {
                if Task.isCancelled { throw CancellationError() }
                let end = min(pending.count, start + l2MaxConcurrency)
                let batch = Array(pending[start..<end])
                let doneBefore = tasks.count - pending.count + start
                let fraction = 0.05 + 0.50 * Double(doneBefore) / Double(max(1, tasks.count))
                await progress(fraction, "L2 按卷中性蒸馏并发行 \(min(l2MaxConcurrency, batch.count)) 路：第 \(doneBefore + 1)-\(doneBefore + batch.count)/\(tasks.count) 个任务（\(batch.map(\.id).joined(separator: "、"))）")
                let systemCopy = l2System
                let factsCopy = facts
                                let dbCase = caseTypeRaw
                let regionCopy = legalRegionCode
                await withTaskGroup(of: (String, String?).self) { group in
                    for task in batch {
                        let taskCopy = task
                        let cacheKey = l2CacheKey(settings: settingsCopy, caseTypeRaw: dbCase, regionCode: regionCopy, task: taskCopy)
                        if let cached = loadL2Cache(key: cacheKey),
                           !VolumeDistillationPlanner.l2ValidationIssues(task: taskCopy, text: cached).contains(where: { $0.contains("截断") || $0.contains("过短") }) {
                            group.addTask { (taskCopy.id, cached) }
                        } else {
                            group.addTask {
                                if Task.isCancelled { return (taskCopy.id, nil) }
                                let startedAt = Date()
                                let user = VolumeDistillationPlanner.l2UserPrompt(task: taskCopy, caseTypeTitle: titleCopy, facts: factsCopy)
                                let tokenBudget = l2Round == 0 ? 3000 : 4000
                                guard let raw = await callModel(settings: settingsCopy, system: systemCopy, user: user, temperature: 0.1, maxTokens: tokenBudget, maxRounds: 1, requestTimeout: 150) else {
                                    appendLog("L2 \(taskCopy.id) model call failed/timeout round \(l2Round + 1) after \(Int(Date().timeIntervalSince(startedAt)))s")
                                    return (taskCopy.id, nil)
                                }
                                let hasPage = raw.range(of: #"第\s*\d+\s*[-—~至]?\s*\d*\s*页"#, options: .regularExpression) != nil
                                let header = hasPage && raw.contains(taskCopy.id) ? "" : "【L2任务 \(taskCopy.id)｜文件/卷册：\(taskCopy.fileNames.joined(separator: "、"))｜页码：\(taskCopy.pageRanges.joined(separator: "；"))】\n"
                                let result = header + raw
                                let issues = VolumeDistillationPlanner.l2ValidationIssues(task: taskCopy, text: result)
                                if issues.contains(where: { $0.contains("截断") || $0.contains("过短") }) {
                                    appendLog("L2 \(taskCopy.id) rejected: \(issues.joined(separator: "；"))")
                                    return (taskCopy.id, nil)
                                }
                                if !issues.isEmpty {
                                    appendLog("L2 \(taskCopy.id) accepted with warnings: \(issues.joined(separator: "；"))")
                                }
                                saveL2Cache(key: cacheKey, text: result)
                                appendLog("L2 \(taskCopy.id) ok \(result.count) chars in \(Int(Date().timeIntervalSince(startedAt)))s")
                                return (taskCopy.id, result)
                            }
                        }
                    }
                    for await (id, result) in group {
                        if let result, !result.isEmpty {
                            unitsByTask[id] = result
                            let completed = unitsByTask.count
                            let p = 0.05 + 0.50 * Double(completed) / Double(max(1, tasks.count))
                            await progress(p, "L2 按卷中性蒸馏已完成 \(completed)/\(tasks.count) 个任务（并发 \(l2MaxConcurrency) 路 + 本地缓存）")
                        }
                    }
                }
            }
        }
        // 模型连续失败/超时/截断的任务：使用本地摘录兜底，保证全流程不中断、不丢页。
        var fallbackTaskIDs: [String] = []
        for task in tasks where (unitsByTask[task.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let fallback = VolumeDistillationPlanner.localFallbackDistillation(task: task)
            unitsByTask[task.id] = fallback
            fallbackTaskIDs.append(task.id)
            appendLog("L2 \(task.id) fallback local excerpt used")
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

        // L1 争点识别 → 按争点 Map-Reduce（单争点 >12,000 字自动分批 Map + Reduce）。
        await progress(0.56, "L1 争点识别：从 \(units.count) 个 L2 中性蒸馏任务提炼核心争点…")
        let disputeSystem = EvidenceDisputePlanner.systemPrompt(caseTypeRaw: caseTypeRaw) + "\n\n" + legalRule
        let disputeUser = EvidenceDisputePlanner.userPrompt(caseTypeTitle: "适用法域：\(legalRegionName)；\(caseTypeTitle)", facts: facts, units: units)
        var disputes = EvidenceDisputePlanner.parse(await callModel(settings: settings, system: disputeSystem, user: disputeUser) ?? "")
        if disputes.isEmpty { disputes = EvidenceDisputePlanner.fallbackDisputes(units: units) }
        let l1System = VolumeDistillationPlanner.l1SystemPrompt(caseTypeRaw: caseTypeRaw)
            + "\n\n当前为 L1 争点级蒸馏：必须严格围绕给定争议焦点，分四节输出（支持我方/有利事实、不利事实与对方可能抗辩、矛盾与证据缺口、待核实事项），每条保留 L1/L2 任务号、文件名、页码坐标。"
            + "\n\n" + legalRule
            + (skillContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : "\n\n本次阅卷技能/专家规范：\n" + String(skillContext.prefix(12_000)))
        struct L1Plan: Sendable {
            let index: Int
            let dispute: EvidenceDisputePlanner.Dispute
            let texts: [String]
            let batches: [[Int]]
        }
        struct L1Job: Sendable {
            let disputeIndex: Int
            let batchIndex: Int?
            let user: String
            let fallback: String
        }
        let l1StartedAt = Date()
        let l1SystemCopy = l1System
        let plans: [L1Plan] = disputes.enumerated().map { index, dispute in
            let selected = EvidenceDisputePlanner.selectUnits(for: dispute, from: units)
            let texts = selected.map { "[\($0.taskID)｜\($0.pageRanges.joined(separator: "；"))]\n\($0.distilledText)" }
            let batches = VolumeDistillationPlanner.disputeBatches(texts: texts)
            return L1Plan(index: index, dispute: dispute, texts: texts, batches: batches)
        }
        // 把所有争点的 direct 调用与 Map 批次打平后统一并发，避免单个大争点内部串行批次拖到十几分钟。
        var jobs: [L1Job] = []
        for plan in plans {
            if plan.batches.count <= 1 {
                let draft = plan.texts.joined(separator: "\n\n")
                let user = EvidenceDisputePlanner.directUserPrompt(dispute: plan.dispute, draft: draft, caseTypeTitle: titleCopy)
                jobs.append(L1Job(disputeIndex: plan.index, batchIndex: nil, user: user, fallback: String(draft.prefix(4_000))))
            } else {
                for (batchIndex, batch) in plan.batches.enumerated() {
                    let draft = batch.map { plan.texts[$0] }.joined(separator: "\n\n")
                    let user = EvidenceDisputePlanner.mapUserPrompt(dispute: plan.dispute, draft: draft, caseTypeTitle: titleCopy)
                    jobs.append(L1Job(disputeIndex: plan.index, batchIndex: batchIndex, user: user, fallback: String(draft.prefix(4_000))))
                }
            }
        }
        appendLog("L1 start: disputes=\(plans.count), direct=\(plans.filter { $0.batches.count <= 1 }.count), mapBatches=\(jobs.filter { $0.batchIndex != nil }.count), totalJobs=\(jobs.count)")
        var directSummaries: [Int: String] = [:]
        var mapSummaries: [Int: [Int: String]] = [:]
        var completedJobs = 0
        let totalJobs = max(1, jobs.count)
        await progress(0.58, "L1 争点摘要：并行处理 \(plans.count) 个争点（\(jobs.count) 个摘要/Map 任务，并发 \(l1MaxConcurrency) 路）…")
        await withTaskGroup(of: (L1Job, String).self) { group in
            var iterator = jobs.makeIterator()
            func addJob(_ job: L1Job, to group: inout TaskGroup<(L1Job, String)>) {
                group.addTask {
                    if Task.isCancelled { return (job, job.fallback) }
                    let tokenBudget = job.batchIndex == nil ? 4000 : 3500
                    let text = await callModel(settings: settingsCopy, system: l1SystemCopy, user: job.user, maxTokens: tokenBudget, maxRounds: 2, requestTimeout: 180) ?? job.fallback
                    return (job, text)
                }
            }
            for _ in 0..<min(l1MaxConcurrency, jobs.count) {
                if let job = iterator.next() { addJob(job, to: &group) }
            }
            while let (job, text) = await group.next() {
                if let batchIndex = job.batchIndex {
                    mapSummaries[job.disputeIndex, default: [:]][batchIndex] = text
                } else {
                    directSummaries[job.disputeIndex] = text
                }
                completedJobs += 1
                await progress(0.58 + 0.16 * Double(completedJobs) / Double(totalJobs), "L1 摘要/Map 已完成 \(completedJobs)/\(totalJobs) 批…")
                if let next = iterator.next() { addJob(next, to: &group) }
            }
        }
        // Reduce：仅对发生了 Map 分片的争点归并；同样并行执行。
        var reduceJobs: [L1Job] = []
        for plan in plans where plan.batches.count > 1 {
            let ordered = (0..<plan.batches.count).map { mapSummaries[plan.index]?[$0] ?? "" }
            let reduced = ordered.filter { !$0.isEmpty }
            let user = EvidenceDisputePlanner.reduceUserPrompt(dispute: plan.dispute, batchSummaries: reduced, caseTypeTitle: titleCopy)
            reduceJobs.append(L1Job(disputeIndex: plan.index, batchIndex: 0, user: user, fallback: reduced.joined(separator: "\n\n")))
        }
        var reducedSummaries: [Int: String] = [:]
        if !reduceJobs.isEmpty {
            appendLog("L1 reduce start: \(reduceJobs.count) disputes")
            var completedReduce = 0
            let totalReduce = max(1, reduceJobs.count)
            await withTaskGroup(of: (L1Job, String).self) { group in
                var iterator = reduceJobs.makeIterator()
                func addReduce(_ job: L1Job, to group: inout TaskGroup<(L1Job, String)>) {
                    group.addTask {
                        if Task.isCancelled { return (job, job.fallback) }
                        let text = await callModel(settings: settingsCopy, system: l1SystemCopy, user: job.user, maxTokens: 4000, maxRounds: 2, requestTimeout: 180) ?? job.fallback
                        return (job, text)
                    }
                }
                for _ in 0..<min(l1MaxConcurrency, reduceJobs.count) {
                    if let job = iterator.next() { addReduce(job, to: &group) }
                }
                while let (job, text) = await group.next() {
                    reducedSummaries[job.disputeIndex] = text
                    completedReduce += 1
                    await progress(0.74 + 0.06 * Double(completedReduce) / Double(totalReduce), "L1 Reduce 已完成 \(completedReduce)/\(totalReduce) 个争点…")
                    if let next = iterator.next() { addReduce(next, to: &group) }
                }
            }
        }
        var l1ByIndex: [Int: L1DisputeSummary] = [:]
        for plan in plans {
            let summary = plan.batches.count <= 1
                ? (directSummaries[plan.index] ?? String(plan.texts.joined(separator: "\n\n").prefix(4_000)))
                : (reducedSummaries[plan.index] ?? (mapSummaries[plan.index]?.values.joined(separator: "\n\n") ?? ""))
            l1ByIndex[plan.index] = L1DisputeSummary(
                id: String(format: "L1-%02d", plan.index + 1),
                category: plan.dispute.title,
                summary: summary,
                batchCount: plan.batches.count,
                charCount: summary.count
            )
        }
        appendLog("L1 done in \(String(format: "%.1f", Date().timeIntervalSince(l1StartedAt)))s: \(l1ByIndex.count) disputes")
        await progress(0.80, "L1 争点摘要完成：\(l1ByIndex.count) 个争点")
        let l1Summaries: [L1DisputeSummary] = disputes.indices.compactMap { l1ByIndex[$0] }
        await progress(0.81, "L1 争点摘要完成：\(l1Summaries.count) 个争点")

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
        let l0StartedAt = Date()
        let l0Fallback = l1Summaries.map { "## \($0.category)\n\(String($0.summary.prefix(600)))" }.joined(separator: "\n\n")
        let l0 = await callModel(settings: settings, system: l0System, user: l0User, maxTokens: 5000, maxRounds: 2, requestTimeout: 180)
            ?? l0Fallback
        appendLog("L0 done in \(String(format: "%.1f", Date().timeIntervalSince(l0StartedAt)))s: \(l0.count) chars")
        await progress(0.95, "按卷蒸馏完成：L2 \(units.count)/\(tasks.count) 硬门禁通过，L1 \(l1Summaries.count) 个争点，L0 \(l0.count) 字")

        return VolumeDistillationResult(
            planTaskCount: tasks.count,
            completedTaskCount: units.count,
            barrierPassed: barrier.passed,
            missingTaskIDs: barrier.missing,
            units: units,
            l1Summaries: l1Summaries,
            l0MasterLedger: l0,
            totalSourceChars: files.reduce(0) { $0 + $1.text.count },
            totalDistilledChars: units.reduce(0) { $0 + $1.charCount } + l1Summaries.reduce(0) { $0 + $1.charCount } + l0.count,
            elapsedSeconds: Date().timeIntervalSince(distillationStart),
            fallbackTaskIDs: fallbackTaskIDs.isEmpty ? nil : fallbackTaskIDs
        )
    }

    /// 落盘到本机案件蒸馏目录：l0_master_ledger.md / l2_distilled / l1_dispute_summaries.md / distillation_manifest.json。
    @discardableResult
    public static func writeArtifacts(recordID: String, result: VolumeDistillationResult) -> URL? {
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
                "elapsed_seconds": result.elapsedSeconds ?? 0,
                "fallback_task_ids": result.fallbackTaskIDs ?? [],
                "l1_dispute_count": result.l1Summaries.count,
                "checklist_coverage": result.checklistAudit?.coverageRate ?? 0,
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
