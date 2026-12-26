import Foundation
import CryptoKit
import OpenLawyerCore

@main
struct OpenLawyerSelfTest {
    static func main() async {
        do {
            try await run()
        } catch {
            fputs("SELFTEST FAILED: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    static func log(_ message: String) {
        let line = "[\(Date().formatted(date: .omitted, time: .standard))] \(message)\n"
        FileHandle.standardOutput.write(Data(line.utf8))
    }

    static func loadSettings() throws -> AppSettings {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("OpenLawyer")
        let keyURL = support.appendingPathComponent("llm.key")
        let apiKey = try String(contentsOf: keyURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let db = support.appendingPathComponent("openlawyer.sqlite").path
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        proc.arguments = [db, "select value from settings where key='app';"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        try proc.run()
        proc.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        return AppSettings(
            lawyerName: obj["lawyerName"] as? String ?? "律师",
            firmName: obj["firmName"] as? String ?? "",
            baseURL: obj["baseURL"] as? String ?? "",
            model: obj["model"] as? String ?? "",
            apiKey: apiKey,
            legalRegion: obj["legalRegion"] as? String ?? "cn"
        )
    }

    static func cacheKey(for url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let mtime = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
        let size = values?.fileSize ?? 0
        let payload = "v2|\(url.standardizedFileURL.path)|\(size)|\(mtime)"
        return SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func loadCaseFiles(directory: URL) throws -> [(file: EvidenceLedgerSourceFile, url: URL)] {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("OpenLawyer")
        let cacheDir = support.appendingPathComponent("evidence_text_cache")
        let supported: Set<String> = ["pdf", "doc", "docx", "rtf", "rtfd", "txt", "text", "md", "markdown", "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp", "xlsx", "xls", "csv", "tsv", "json", "html", "htm"]
        var seenKeys = Set<String>()
        var result: [(EvidenceLedgerSourceFile, URL)] = []
        let manager = FileManager.default
        guard let enumerator = manager.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .contentModificationDateKey, .fileSizeKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else {
            return []
        }
        for case let item as URL in enumerator {
            if item.lastPathComponent == "工作文档的历史记录" {
                enumerator.skipDescendants()
                continue
            }
            let v = try? item.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard v?.isRegularFile == true else { continue }
            guard supported.contains(item.pathExtension.lowercased()) else { continue }
            let size = Int64(v?.fileSize ?? 0)
            let dedupeKey = "\(item.lastPathComponent.lowercased())|\(size)"
            guard seenKeys.insert(dedupeKey).inserted else { continue }
            let file = cacheDir.appendingPathComponent(cacheKey(for: item) + ".json")
            guard let data = try? Data(contentsOf: file),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let text = obj["text"] as? String, !text.isEmpty else { continue }
            result.append((EvidenceLedgerSourceFile(name: item.lastPathComponent, text: text), item))
        }
        return result
    }

    static func exportDocx(title: String, body: String, to url: URL) -> Bool {
        let html = """
        <html><head><meta charset="utf-8"><style>
        body { font-family: -apple-system, "PingFang SC"; font-size: 12pt; line-height: 1.6; }
        h1 { font-size: 18pt; } pre { white-space: pre-wrap; font-family: inherit; }
        </style></head><body><h1>\(title)</h1><pre>\(body.replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;"))</pre></body></html>
        """
        let htmlURL = url.deletingLastPathComponent().appendingPathComponent(url.deletingPathExtension().lastPathComponent + ".html")
        do {
            try html.write(to: htmlURL, atomically: true, encoding: .utf8)
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/textutil")
            proc.arguments = ["-convert", "docx", "-format", "html", "-output", url.path, htmlURL.path]
            try proc.run()
            proc.waitUntilExit()
            try? FileManager.default.removeItem(at: htmlURL)
            return proc.terminationStatus == 0
        } catch {
            return false
        }
    }

    static func run() async throws {
        let rawArgs = Array(CommandLine.arguments.dropFirst())
        var round = 1
        var privacyOn = true
        var tag = ""
        var variation = ""
        var i = 0
        while i < rawArgs.count {
            let a = rawArgs[i]
            if a == "--privacy", i + 1 < rawArgs.count {
                privacyOn = rawArgs[i + 1].lowercased() == "on"
                i += 2
            } else if a == "--tag", i + 1 < rawArgs.count {
                tag = rawArgs[i + 1]
                i += 2
            } else if a == "--variation", i + 1 < rawArgs.count {
                variation = rawArgs[i + 1]
                i += 2
            } else if let n = Int(a) {
                round = n
                i += 1
            } else {
                i += 1
            }
        }
        let args = rawArgs
        if tag.isEmpty { tag = "round\(round)" }
        if variation.isEmpty { variation = round == 2 ? "appended" : "explicit" }
        let settings = try loadSettings()
        let caseDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/王新宇民间借贷纠纷")
        let loaded = try loadCaseFiles(directory: caseDir)
        log("round \(round) loaded files: \(loaded.count), totalChars: \(loaded.reduce(0) { $0 + $1.file.text.count })")
        guard loaded.count >= 50, settings.isModelConfigured else { throw NSError(domain: "selftest", code: 1, userInfo: [NSLocalizedDescriptionKey: "case files or model config missing"]) }

        let factsExplicit = """
        请对王新宇民间借贷纠纷案全部证据材料进行完整阅卷分析，梳理办案思路与二审诉讼策略，制作事件发展时间轴、人物关系表及关系图，列明民事起诉状需要补充的要素及材料清单，并起草一份全新的律师代理意见。
        """
        let factsAppended = """
        请对王新宇民间借贷纠纷案全部证据材料进行完整阅卷分析，梳理办案思路与二审诉讼策略，制作事件发展时间轴、人物关系表及关系图，并列出民事起诉状需要补充的要素及材料清单。
        """
        let facts = variation == "appended" ? factsAppended : factsExplicit
        let plan = EvidenceTaskPlan.build(caseTypeRaw: "civil", includeChecklist: true, facts: facts)
        log("taskPlan(\(plan.totalCount)): " + plan.items.map { "\($0.title)\($0.isAppendedAfterReview ? "[追加]" : "")" }.joined(separator: " | "))

        let outDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("OpenLawyer/selftest/\(tag)")
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let totalStart = Date()
        let originalFiles = loaded.map(\.file)
        var mapping: [String: String] = [:]
        var modelFiles = originalFiles
        var modelFacts = facts
        if privacyOn {
            let redactStart = Date()
            let extraSensitive = [settings.lawyerName, settings.firmName].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.count >= 2 }
            let texts = originalFiles.map(\.text) + [facts]
            let batch = PrivacyGate.redactBatch(texts, extraSensitive: extraSensitive)
            mapping = batch.mapping
            if batch.texts.count == texts.count {
                for i in originalFiles.indices { modelFiles[i].text = batch.texts[i] }
                modelFacts = batch.texts[originalFiles.count]
            }
            log("privacy redaction ON: \(mapping.count) mappings in \(String(format: "%.1f", Date().timeIntervalSince(redactStart)))s")
        } else {
            log("privacy redaction OFF: sending original text to configured model")
        }

        // L2 cache hit info
        let plannedTasks = VolumeDistillationPlanner.plan(files: modelFiles)
        let cacheDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("OpenLawyer/cases/l2_cache")
        var cacheHits = 0
        for task in plannedTasks {
            let payload = "v4|\(settings.model)|civil|cn|\(task.id)|\(task.text)"
            let key = SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
            if FileManager.default.fileExists(atPath: cacheDir.appendingPathComponent(key + ".txt").path) { cacheHits += 1 }
        }
        log("L2 plan tasks: \(plannedTasks.count), cache hits: \(cacheHits)")
        if args.contains("--dry-run") { return }

        let distillStart = Date()
        let volume = try await LargeCaseDistiller.run(
            files: modelFiles,
            caseTypeRaw: "civil",
            caseTypeTitle: "民商事案件",
            facts: modelFacts,
            settings: settings,
            skillContext: "",
            legalRegionCode: "cn",
            progress: { fraction, message in
                log("progress \(Int(fraction * 100))%: \(message)")
            }
        )
        let distillSecs = Date().timeIntervalSince(distillStart)
        log("distillation done in \(String(format: "%.1f", distillSecs))s; fallback=\((volume.fallbackTaskIDs ?? []).joined(separator: ",")); l1=\(volume.l1Summaries.count); l0=\(volume.l0MasterLedger.count) chars")

        // Report generation (same prompt structure as app)
        let legalRule = LegalRegions.promptRule(code: "cn")
        let scopeRule = "本案已选择【民商事案件】。全部分析（含标题、摘要、正文、表格、脚注与文书标题）只能使用民商事法律概念、诉讼程序与文书体例，围绕民商事法律关系、请求权基础、举证责任、证据三性/证明力、争议焦点、责任承担与诉讼请求展开；严禁出现任何其他案件类型的专有名词、程序阶段、强制措施、法律责任或审查表述，也不得引用其他案件类型的程序法条文。"
        let roleGuidance = "你擅长民商事案件证据阅卷：围绕法律关系、请求权基础、举证责任分配、证据三性与证明力、争议焦点和诉讼可视化展开分析。"
        let l0Brief = String(volume.l0MasterLedger.prefix(25_000))
        let l1Brief = volume.l1Summaries.map { "### \($0.category)\n\(String($0.summary.prefix(700)))" }.joined(separator: "\n\n")
        let distilledContext = l0Brief + "\n\n## L1 争点摘要（节选）\n" + l1Brief
        let evidenceBlock = "【按卷蒸馏 L0/L1 总账（原卷只读一次；后续推理直接使用 L2→L1→L0 蒸馏库，引用请以坐标回溯原文）】\n" + String(distilledContext.prefix(45_000))
        let reportTasks = plan.reportItems.map { EvidenceTaskPlan.reportPrompt(for: $0.kind, caseTypeRaw: "civil") }.filter { !$0.isEmpty }
        let userPrompt = """
        适用法域：中国大陆（\(LegalRegions.region(code: "cn").legalSystem)）
        案件类型：民商事案件
        律师提供的案情描述：
        \(facts)

        请输出以下内容：
        \(reportTasks.joined(separator: "\n\n"))

        证据材料：
        \(evidenceBlock)

        严格要求：只能依据以上证据材料和案情描述分析；证据记载、当事人陈述与你的推断必须区分；不得虚构证据、时间、金额、法条、案例或案件细节；不能确认的内容统一标注【待核实：需核对原件】。使用简体中文，直接输出结果，不要寒暄。报告总长度控制在 8,000–10,000 个汉字，各专项任务精炼要点化，避免在不同章节重复展开同一事实；证据清单用简表。
        """
        let systemPrompt = """
        你是一名严谨的法律证据阅卷助手（服务中国律师办理跨法域案件），负责整理证据材料、梳理案件事实、生成证据清单与诉讼可视化/时间轴，辅助律师进行案件分析。
        \(legalRule)
        \(roleGuidance)
        \(scopeRule)
        绝不编造证据、事实、日期、金额、法条、案例或案件细节；无法确认时必须标注【待核实：需核对原件】。
        输出使用规范 Markdown，内容精炼、可直接用于办案。
        """
        log("report generation start: prompt \(userPrompt.count) chars, tasks \(reportTasks.count)")
        let reportStart = Date()
        let rawReply = try await LLMClient().completeLong(
            settings: settings,
            system: systemPrompt,
            user: userPrompt,
            temperature: 0.2,
            maxTokens: 8192,
            maxRounds: 2,
            allowReasoningFallback: false,
            requestTimeout: 240,
            disableThinking: true
        )
        var cleaned = DocumentTextCleaner.clean(rawReply).trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { cleaned = rawReply.trimmingCharacters(in: .whitespacesAndNewlines) }
        var reportCheck = EvidenceReviewCompleteness.assessAggregate(cleaned, caseType: "civil")
        if !reportCheck.isComplete {
            log("report incomplete (\(reportCheck.summary)); running repair…")
            let repairSystem = systemPrompt + "\n特别注意：上一次输出存在不完整风险（\(reportCheck.missingSections.isEmpty ? "可能被截断" : "缺失：" + reportCheck.missingSections.joined(separator: "、"))）。请重新输出完整、无删减的阅卷分析报告，必须包含全部要求内容，总长度控制在 12,000 个汉字左右。"
            let repairUser = userPrompt + "\n\n上一次不完整输出（仅供参考，请输出补全后的完整版）：\n" + String(cleaned.prefix(20_000))
            if let repaired = try? await LLMClient().completeLong(
                settings: settings,
                system: repairSystem,
                user: repairUser,
                temperature: 0.2,
                maxTokens: 8192,
                maxRounds: 2,
                allowReasoningFallback: false,
                requestTimeout: 240,
                disableThinking: true
            ) {
                var repairedText = DocumentTextCleaner.clean(repaired).trimmingCharacters(in: .whitespacesAndNewlines)
                if repairedText.isEmpty { repairedText = repaired.trimmingCharacters(in: .whitespacesAndNewlines) }
                let repairedCheck = EvidenceReviewCompleteness.assessAggregate(repairedText, caseType: "civil")
                if !repairedText.isEmpty, repairedCheck.isComplete || repairedText.count > cleaned.count {
                    cleaned = repairedText
                    reportCheck = repairedCheck
                }
            }
        }
        let reportSecs = Date().timeIntervalSince(reportStart)
        log("report done in \(String(format: "%.1f", reportSecs))s: \(cleaned.count) chars, complete=\(reportCheck.isComplete) \(reportCheck.summary)")
        let restoredReport = mapping.isEmpty ? cleaned : PrivacyGate.restore(cleaned, mapping: mapping)
        let reportURL = outDir.appendingPathComponent("report.md")
        try restoredReport.write(to: reportURL, atomically: true, encoding: .utf8)

        // Ledger + checklist (off-main style timing test)
        let ledgerStart = Date()
        let ledger = EvidenceLedgerBuilder.build(
            caseTypeRaw: "civil",
            facts: facts,
            files: originalFiles,
            report: restoredReport,
            previous: nil,
            privacyMapping: mapping,
            privacyRedacted: !mapping.isEmpty
        )
        let checklist = EvidenceChecklistAuditor.audit(
            caseTypeRaw: "civil",
            facts: facts,
            report: restoredReport,
            chunks: ledger.chunks,
            l1Summaries: volume.l1Summaries,
            units: volume.units
        )
        let ledgerSecs = Date().timeIntervalSince(ledgerStart)
        log("ledger build done in \(String(format: "%.1f", ledgerSecs))s: chunks=\(ledger.chunks.count), checklist=\(checklist.coveragePercent)%")

        // Agency opinion: only generated when lawyer explicitly requested drafting; analysis-only skips it.
        var restoredOpinion = ""
        var opinionSecs = 0.0
        var opinionURL = outDir.appendingPathComponent("opinion.md")
        if plan.explicitOpinion {
            let opinionStart = Date()
            let evidenceText = mapping.isEmpty ? String(originalFiles.map(\.text).joined(separator: "\n\n").prefix(15_000)) : PrivacyGate.mask(String(originalFiles.map(\.text).joined(separator: "\n\n").prefix(25_000)), mapping: mapping)
            let opinionSystem = """
            你是一名严谨的中国执业律师，受律师委托起草/修订《律师代理意见》。
            \(legalRule)
            写作规则：
            1. 只能依据提供的阅卷分析报告、案情说明、证据材料摘录与律师要求写作，不得编造证据、人物、时间、金额、法条、案号、裁判结论或程序节点；
            2. 无法确认的事实、法条、案号、日期统一标注【待核实：需核对原始材料】；引用法律条文必须准确、现行有效，不确定条文号时写清法律名称并标注【待核实条文号】；
            3. 按律师实务文书体例输出：标题、致送法院、前言（接受委托/代理阶段）、案件基本情况、争议焦点、代理意见（分点充分论证，结合证据、事实与法律适用，回应一审败诉原因或二审上诉理由）、结论与请求、落款；语言直接、专业、克制，避免空洞套话与 AI 腔；
            4. 只输出完整《律师代理意见》正文 Markdown，不要解释写作过程。
            """
            let reportForModel = PrivacyGate.mask(restoredReport, mapping: mapping)
            let factsForModel = PrivacyGate.mask(facts, mapping: mapping)
            let opinionUser = """
            案件类型：民商事案件
            律师的提示词与案件背景：
            \(factsForModel)

            阅卷分析报告：
            \(String(reportForModel.prefix(55_000)))

            证据材料摘录：
            \(evidenceText)

            律师本次要求：
            \(facts)

            请起草一份全新的《律师代理意见》（若律师明确要求“全新”，不得复用此前已有的代理意见版本；如涉及二审，请以二审诉讼阶段代理人身份撰写）。直接输出完整正文 Markdown。
            """
            log("opinion generation start (explicit=true): prompt \(opinionUser.count) chars")
            let rawOpinion = try await LLMClient().completeLong(
                settings: settings,
                system: opinionSystem,
                user: opinionUser,
                temperature: 0.2,
                maxTokens: 8192,
                maxRounds: 2,
                allowReasoningFallback: false,
                requestTimeout: 240,
                disableThinking: true
            )
            var opinionClean = DocumentTextCleaner.clean(rawOpinion).trimmingCharacters(in: .whitespacesAndNewlines)
            if opinionClean.isEmpty { opinionClean = rawOpinion.trimmingCharacters(in: .whitespacesAndNewlines) }
            restoredOpinion = mapping.isEmpty ? opinionClean : PrivacyGate.restore(opinionClean, mapping: mapping)
            opinionSecs = Date().timeIntervalSince(opinionStart)
            try restoredOpinion.write(to: opinionURL, atomically: true, encoding: .utf8)
            log("opinion done in \(String(format: "%.1f", opinionSecs))s: \(restoredOpinion.count) chars")
        } else {
            log("opinion task skipped: prompt did not request drafting")
        }

        let totalSecs = Date().timeIntervalSince(totalStart)
        try volume.l0MasterLedger.write(to: outDir.appendingPathComponent("l0_master_ledger.md"), atomically: true, encoding: .utf8)
        let l1Text = volume.l1Summaries.map { "## \($0.id) \($0.category)（\($0.charCount)字）\n\n\($0.summary)" }.joined(separator: "\n\n---\n\n")
        try l1Text.write(to: outDir.appendingPathComponent("l1_summaries.md"), atomically: true, encoding: .utf8)
        let metrics: [String: Any] = [
            "round": round,
            "tag": tag,
            "variation": variation,
            "privacy_redaction": privacyOn,
            "files": originalFiles.count,
            "source_chars": originalFiles.reduce(0) { $0 + $1.text.count },
            "privacy_mappings": mapping.count,
            "l2_tasks": volume.planTaskCount,
            "l2_fallback_tasks": volume.fallbackTaskIDs ?? [],
            "l2_chars": volume.units.reduce(0) { $0 + $1.charCount },
            "l1_count": volume.l1Summaries.count,
            "l1_chars": volume.l1Summaries.reduce(0) { $0 + $1.charCount },
            "l0_chars": volume.l0MasterLedger.count,
            "distillation_seconds": distillSecs,
            "report_chars": restoredReport.count,
            "report_seconds": reportSecs,
            "report_complete": reportCheck.isComplete,
            "ledger_seconds": ledgerSecs,
            "ledger_chunks": ledger.chunks.count,
            "checklist_coverage": checklist.coveragePercent,
            "opinion_explicit": plan.explicitOpinion,
            "opinion_generated": !restoredOpinion.isEmpty,
            "opinion_appended": false,
            "opinion_chars": restoredOpinion.count,
            "opinion_seconds": opinionSecs,
            "total_seconds": totalSecs,
            "task_plan": plan.items.map { ["title": $0.title, "explicit": $0.isExplicit, "appended": $0.isAppendedAfterReview] }
        ]
        // Best-effort Word artifacts for manual opening/inspection.
        _ = exportDocx(title: "证据阅卷报告", body: restoredReport, to: outDir.appendingPathComponent("report.docx"))
        if !restoredOpinion.isEmpty {
            _ = exportDocx(title: "律师代理意见", body: restoredOpinion, to: outDir.appendingPathComponent("opinion.docx"))
        }
        let metricsData = try JSONSerialization.data(withJSONObject: metrics, options: [.prettyPrinted, .sortedKeys])
        try metricsData.write(to: outDir.appendingPathComponent("metrics.json"))
        log("RUN \(tag) COMPLETE total=\(String(format: "%.1f", totalSecs))s -> \(outDir.path)")
        log("report: \(reportURL.path)")
        if !restoredOpinion.isEmpty { log("opinion: \(opinionURL.path)") }
    }
}
