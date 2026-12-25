import Foundation
import SwiftUI
import CryptoKit
import OpenLawyerCore

// MARK: - 原生诉讼可视化生成器（Swift 自研实现，Apache-2.0）

struct VisualizationRunResult: Sendable {
    let workDir: URL
    let finalText: String
    let outputs: [URL]
    let log: [String]
}

enum VisualizationRunError: LocalizedError {
    case missingInput
    case noReadableMaterial
    case modelFailed(String)
    case parseFailed(String)

    var errorDescription: String? {
        switch self {
        case .missingInput: return "请先粘贴案件材料或选择要分析的文件"
        case .noReadableMaterial: return "无法从所选文件中读取到可用文字，请补充粘贴材料文本"
        case .modelFailed(let message): return "模型调用失败：\(message)"
        case .parseFailed(let message): return "模型返回的案件底稿不是合法 JSON：\(message)"
        }
    }
}

enum NativeVisualizationWorkspace {
    static var rootURL: URL {
        WorkDocumentsFolder.prepare().appendingPathComponent("可视化", isDirectory: true)
    }

    static func folderName(caseName: String, module: VisualizationModule) -> String {
        let raw = "\(caseName)-\(module.id)-\(module.title)"
        let cleaned = raw
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmed = String(cleaned.prefix(60))
        return trimmed.isEmpty ? "可视化-\(module.id)" : trimmed
    }
}

@MainActor
final class VisualizationTaskRunner: ObservableObject {
    @Published var running = false
    @Published var progress: [String] = []
    @Published var logs: [String] = []
    @Published var finalText = ""
    @Published var outputs: [URL] = []
    @Published var workDir: URL?
    @Published var previewURL: URL?
    @Published var errorText: String?
    @Published var privacySummary = ""
    @Published var deliveryVersion = 0
    @Published var manifestURL: URL?
    @Published var redTeamRunning = false
    @Published var redTeamText = ""
    @Published var redTeamURL: URL?
    @Published var redTeamError: String?

    private var lastData: VizCaseData?
    private var lastModule: VisualizationModule?
    private var lastDeliverableMarkdown = ""

    func reset() {
        progress = []
        logs = []
        finalText = ""
        outputs = []
        workDir = nil
        previewURL = nil
        errorText = nil
        privacySummary = ""
        deliveryVersion = 0
        manifestURL = nil
        redTeamRunning = false
        redTeamText = ""
        redTeamURL = nil
        redTeamError = nil
        lastData = nil
        lastModule = nil
        lastDeliverableMarkdown = ""
    }

    func run(
        module: VisualizationModule,
        materialsText: String,
        inputFiles: [URL],
        instruction: String,
        settings: AppSettings,
        privacyEnabled: Bool = true,
        extraSensitiveNames: String = ""
    ) async {
        guard !running else { return }
        running = true
        reset()
        defer { running = false }

        do {
            let pasted = materialsText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !pasted.isEmpty || !inputFiles.isEmpty else { throw VisualizationRunError.missingInput }
            guard settings.isModelConfigured else {
                throw VisualizationRunError.modelFailed("模型未配置，请先在 设置 → 模型 填写接口地址、模型名称与 API Key。")
            }

            var materials = pasted
            var fileLogs: [String] = []
            if !inputFiles.isEmpty {
                progress.append("正在本机读取所选文件（共 \(inputFiles.count) 个）…")
                for (fileIndex, file) in inputFiles.enumerated() {
                    // 图像 OCR / PDF 解析必须放到后台线程，避免阻塞主线程导致界面卡在“正在读取…”
                    progress.append("正在本机读取文件 \(fileIndex + 1)/\(inputFiles.count)：\(file.lastPathComponent)…")
                    let fileURL = file
                    let result = await Task.detached(priority: .userInitiated) {
                        EvidenceFileReader.read(url: fileURL)
                    }.value
                    switch result {
                    case .success(let (text, truncated)):
                        materials += "\n\n===== 文件：\(file.lastPathComponent) =====\n\(text)\(truncated ? "\n（内容过长，已截断）" : "")"
                        fileLogs.append("读取文件 \(file.lastPathComponent)：\(text.count) 字\(truncated ? "（已截断）" : "")")
                    case .failure(let error):
                        let message: String
                        switch error {
                        case .message(let text): message = text
                        case .passwordRequired: message = "PDF 需要密码，请先解锁或粘贴文字"
                        case .wrongPassword: message = "PDF 密码错误"
                        case .cancelled: message = "已取消读取"
                        }
                        fileLogs.append("读取文件失败 \(file.lastPathComponent)：\(message)")
                    }
                    progress.append("已完成文件读取 \(fileIndex + 1)/\(inputFiles.count)：\(file.lastPathComponent)")
                }
            }
            guard !materials.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw VisualizationRunError.noReadableMaterial
            }
            logs.append(contentsOf: fileLogs)

            // 零信任隐私门：原图仅在本地 OCR/解析，绝不把原图直接上传；文本按机构名/证件号/手机号/邮箱/指定名称脱敏为代号后再交给模型。
            var materialForModel = materials
            var privacyMapping: [String: String] = [:]
            if privacyEnabled {
                let extraNames = extraSensitiveNames
                    .components(separatedBy: CharacterSet(charactersIn: ",，、\n;；"))
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                let redacted = PrivacyGate.redact(materials, extraSensitive: extraNames)
                privacyMapping = redacted.mapping
                materialForModel = redacted.text
                privacySummary = PrivacyGate.sensitiveSummary(mapping: privacyMapping)
                logs.append("隐私门：" + privacySummary)
            } else {
                privacySummary = "未开启隐私脱敏（材料文本直接交给模型）"
            }

            progress.append("模块：\(module.id) \(module.title)")
            progress.append("材料共 \(materials.count) 字，正在请求模型整理结构化案件底稿（只输出 JSON，图表由本机确定性渲染）…")

            let system = NativeVisualizationPrompt.system(moduleID: module.id)
            let user = NativeVisualizationPrompt.user(materials: materialForModel, instruction: instruction)
            let raw: String
            do {
                raw = try await LLMClient().complete(
                    settings: settings,
                    system: system,
                    user: user,
                    temperature: 0.2,
                    maxTokens: 8192,
                    allowReasoningFallback: false
                )
            } catch {
                throw VisualizationRunError.modelFailed(error.localizedDescription)
            }
            progress.append("模型返回完成，正在解析案件底稿…")
            logs.append("模型原始返回（前 2000 字）：\n\(String(raw.prefix(2000)))")

            var parsedData = VizCaseDataParser.parse(raw)
            if parsedData == nil {
                // 自动修复：模型偶尔在 JSON 字符串里输出未转义引号/裸换行或尾随逗号，先让模型只做 JSON 修复再解析
                progress.append("模型返回的底稿 JSON 格式有误，正在自动修复为严格 JSON…")
                let fixerSystem = """
                你是严格的 JSON 修复器。把用户提供的案件底稿内容修复为一个严格合法的 JSON 对象，只输出 JSON 本身，不要 Markdown 代码块、不要解释。
                保留原有字段和内容，不要新增或编造事实；修复未转义的英文双引号（改用中文引号或转义）、裸换行、尾随逗号、缺失的闭合括号。
                """
                if let fixed = try? await LLMClient().complete(
                    settings: settings,
                    system: fixerSystem,
                    user: String(raw.prefix(18_000)),
                    temperature: 0,
                    maxTokens: 8192,
                    allowReasoningFallback: false
                ), let repairedData = VizCaseDataParser.parse(fixed) {
                    parsedData = repairedData
                    logs.append("底稿 JSON 自动修复成功")
                }
            }
            if parsedData == nil {
                progress.append("底稿格式修复未成功，正在重新请求模型直接输出完整 JSON…")
                let strictSystem = system + "\n\n【重要】上一次输出没有给出合法 JSON 正文（只输出了思考过程或格式错误）。本次必须直接输出最终 JSON 对象本身，不要输出任何思考过程、解释或 Markdown 代码块，确保括号完整闭合。"
                if let retryRaw = try? await LLMClient().complete(
                    settings: settings,
                    system: strictSystem,
                    user: user,
                    temperature: 0.1,
                    maxTokens: 8192,
                    allowReasoningFallback: false
                ), let retryData = VizCaseDataParser.parse(retryRaw) {
                    parsedData = retryData
                    logs.append("重新请求输出 JSON 成功")
                }
            }
            guard let rawData = parsedData else {
                throw VisualizationRunError.parseFailed("模型返回的案件底稿不是合法 JSON，自动修复与重试仍未成功，请再试一次。返回片段：\(String(raw.prefix(240)))")
            }
            let data = privacyMapping.isEmpty ? rawData : Self.restore(rawData, mapping: privacyMapping)
            logs.append("底稿解析成功：事件 \(data.events.count) / 主体 \(data.parties.count) / 关系 \(data.relations.count) / 事实 \(data.facts.count) / 争点 \(data.claims.count) / 统计 \(data.stats.items.count)")

            let fm = FileManager.default
            let title = data.caseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "案件可视化底稿" : data.caseName
            let folderName = NativeVisualizationWorkspace.folderName(caseName: title, module: module)
            let workDir = NativeVisualizationWorkspace.rootURL.appendingPathComponent(folderName, isDirectory: true)
            try fm.createDirectory(at: workDir, withIntermediateDirectories: true)
            self.workDir = workDir
            try materials.write(to: workDir.appendingPathComponent("输入材料.md"), atomically: true, encoding: .utf8)
            try "\(module.id) \(module.title) · \(module.outputHint)".write(
                to: workDir.appendingPathComponent("任务说明.md"), atomically: true, encoding: .utf8
            )

            progress.append("正在本机渲染 \(module.id) \(module.title) 产物，并生成 Word / PDF 交付文档…")
            let rendered = NativeVisualizationRenderer.render(moduleID: module.id, data: data)
            var renderedURLs: [URL] = []
            for item in rendered {
                let url = workDir.appendingPathComponent(item.fileName)
                try item.content.write(to: url, atomically: true, encoding: .utf8)
                renderedURLs.append(url)
            }

            // 法源与案例来源快照：在交付文档最前插入来源声明，并写入核验快照文件。
            let deliverableBody = Self.deliverableMarkdown(module: module, data: data)
            let sourceText = deliverableBody + "\n" + NativeVisualizationRenderer.markdownBase(data)
            let snapshot = LegalSourceSnapshot.extract(from: sourceText)
            let bodyWithDeclaration = snapshot.declaration + "\n\n---\n\n" + deliverableBody
            let lawsURL = workDir.appendingPathComponent("verified_laws.json")
            let casesURL = workDir.appendingPathComponent("verified_cases.json")
            try snapshot.lawsJSON().write(to: lawsURL, atomically: true, encoding: .utf8)
            try snapshot.casesJSON().write(to: casesURL, atomically: true, encoding: .utf8)

            // 版本化交付：YYYYMMDD_文书名_Vn；旧版本与律师手改稿只增不覆盖。
            let version = Self.nextDeliveryVersion(in: workDir)
            let datePrefix = Self.datePrefix()
            let shortTitle = Self.safeBaseName(title)
            let baseName = "\(datePrefix)_\(shortTitle)_\(module.id)_V\(version)"
            let deliverableTitle = "\(title) · \(module.title)"
            let docxURL = workDir.appendingPathComponent("\(baseName).docx")
            let pdfURL = workDir.appendingPathComponent("\(baseName).pdf")
            var deliverableURLs: [URL] = []
            if MarkdownDocumentExporter.writeWord(
                title: deliverableTitle,
                body: bodyWithDeclaration,
                lawyerName: settings.lawyerName,
                firmName: settings.firmName,
                to: docxURL
            ) {
                deliverableURLs.append(docxURL)
                logs.append("已生成 Word：\(docxURL.lastPathComponent)")
            }
            if MarkdownDocumentExporter.writePDF(
                title: deliverableTitle,
                body: bodyWithDeclaration,
                lawyerName: settings.lawyerName,
                firmName: settings.firmName,
                to: pdfURL
            ) {
                deliverableURLs.append(pdfURL)
                logs.append("已生成 PDF：\(pdfURL.lastPathComponent)")
            }

            // 交付清单：记录版本、路径与 SHA-256 哈希（只增不覆盖）。
            let manifestURL = workDir.appendingPathComponent("delivery_manifest.json")
            let manifestFiles = (deliverableURLs + renderedURLs + [lawsURL, casesURL])
            Self.appendManifest(
                url: manifestURL,
                module: module,
                title: title,
                version: version,
                files: manifestFiles,
                note: privacyEnabled ? "隐私门开启：模型仅接收脱敏代号，生成结果本地还原" : "隐私门关闭"
            )
            self.deliveryVersion = version
            self.manifestURL = manifestURL
            self.lastData = data
            self.lastModule = module
            self.lastDeliverableMarkdown = bodyWithDeclaration

            var outputURLs = deliverableURLs + renderedURLs + [lawsURL, casesURL]
            let summary = Self.summaryMarkdown(
                module: module,
                data: data,
                outputs: rendered,
                deliverableURLs: deliverableURLs,
                snapshot: snapshot,
                version: version,
                privacySummary: privacySummary
            )
            let summaryURL = workDir.appendingPathComponent("生成说明.md")
            try summary.write(to: summaryURL, atomically: true, encoding: .utf8)
            outputURLs.append(summaryURL)
            WorkDocumentHistoryStore.shared.scanNow()
            finalText = summary
            outputs = outputURLs
            previewURL = outputURLs.first { ["html", "htm", "svg"].contains($0.pathExtension.lowercased()) }
            progress.append("已生成第 V\(version) 版 \(outputURLs.count) 个文件，已保存到工作目录：\(workDir.path)")
            progress.append("旧版本与律师手改稿不会覆盖；Word 可直接在「交付与工作文档」中打开编辑，保存后自动记录新版本。")
        } catch {
            errorText = error.localizedDescription
        }
    }

    private static func restore(_ data: VizCaseData, mapping: [String: String]) -> VizCaseData {
        func r(_ s: String) -> String { PrivacyGate.restore(s, mapping: mapping) }
        var out = data
        out.caseName = r(out.caseName)
        out.cause = r(out.cause)
        out.summary = r(out.summary)
        out.events = out.events.map { e in
            var v = e; v.title = r(v.title); v.detail = r(v.detail); v.source = r(v.source); v.date = r(v.date); return v
        }
        out.parties = out.parties.map { p in
            var v = p; v.name = r(v.name); v.role = r(v.role); v.note = r(v.note); return v
        }
        out.relations = out.relations.map { rel in
            var v = rel; v.from = r(v.from); v.to = r(v.to); v.label = r(v.label); v.source = r(v.source); return v
        }
        out.claims = out.claims.map { c in
            var v = c; v.issue = r(v.issue); v.claimant = r(v.claimant); v.claim = r(v.claim)
            v.defense = r(v.defense); v.courtView = r(v.courtView); v.basis = r(v.basis); v.source = r(v.source); return v
        }
        out.facts = out.facts.map { f in
            var v = f; v.date = r(v.date); v.fact = r(v.fact); v.source = r(v.source); v.dispute = r(v.dispute); return v
        }
        out.stats.title = r(out.stats.title)
        out.stats.unit = r(out.stats.unit)
        out.stats.items = out.stats.items.map { item in
            var v = item; v.label = r(v.label); return v
        }
        return out
    }

    private static func datePrefix() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return f.string(from: Date())
    }

    private static func nextDeliveryVersion(in dir: URL) -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        var maxVersion = 0
        if let regex = try? NSRegularExpression(pattern: #"_V(\d+)\.(docx|pdf)$"#, options: [.caseInsensitive]) {
            for url in files {
                let name = url.lastPathComponent
                let ns = name as NSString
                if let m = regex.firstMatch(in: name, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1,
                   let v = Int(ns.substring(with: m.range(at: 1))) {
                    maxVersion = max(maxVersion, v)
                }
            }
        }
        return maxVersion + 1
    }

    private static func sha256Hex(of url: URL) -> String {
        guard let data = try? Data(contentsOf: url) else { return "" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func appendManifest(
        url: URL,
        module: VisualizationModule,
        title: String,
        version: Int,
        files: [URL],
        note: String
    ) {
        var deliveries: [[String: Any]] = []
        if let data = try? Data(contentsOf: url),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let existing = object["deliveries"] as? [[String: Any]] {
            deliveries = existing
        }
        let fileEntries: [[String: Any]] = files.map { file in
            [
                "name": file.lastPathComponent,
                "path": file.path,
                "bytes": (try? Data(contentsOf: file).count) ?? 0,
                "sha256": sha256Hex(of: file)
            ]
        }
        let formatter = ISO8601DateFormatter()
        deliveries.append([
            "version": "V\(version)",
            "createdAt": formatter.string(from: Date()),
            "caseName": title,
            "module": "\(module.id) \(module.title)",
            "note": note,
            "files": fileEntries
        ])
        let manifest: [String: Any] = [
            "schema": "openlawyer.delivery_manifest.v1",
            "note": "旧版本与律师手改稿只增不覆盖；每次生成为新版本并记录 SHA-256 哈希。",
            "deliveries": deliveries
        ]
        if let data = try? JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: url, options: .atomic)
        }
    }

    /// 红军挑刺官：把关键信息放入独立短上下文，按清单逐项找漏洞；只提示风险，不修改主交付物。
    func runRedTeamReview(settings: AppSettings) async {
        guard !redTeamRunning else { return }
        guard let data = lastData, let module = lastModule, let workDir else {
            redTeamError = "请先生成一次成果，再进行红军挑刺复核"
            return
        }
        guard settings.isModelConfigured else {
            redTeamError = "模型未配置，请先在 设置 → 模型 填写接口地址、模型名称与 API Key。"
            return
        }
        redTeamRunning = true
        redTeamError = nil
        redTeamText = ""
        defer { redTeamRunning = false }

        let shortContext = """
        【独立复核材料（短上下文）】
        案件：\(data.caseName)
        案由：\(data.cause)
        模块：\(module.id) \(module.title)
        概述：\(data.summary)
        时间/事实：\(data.events.map { "\($0.date) \($0.title)：\($0.detail)（出处：\($0.source)）" }.joined(separator: "；"))
        事实：\(data.facts.map { "\($0.date) \($0.fact)（出处：\($0.source)）\($0.disputed ? "【争议：\($0.dispute)】" : "")" }.joined(separator: "；"))
        主体与关系：\(data.parties.map { "\($0.role)：\($0.name)" }.joined(separator: "、")); \(data.relations.map { "\($0.from)→\($0.to)：\($0.label)" }.joined(separator: "；"))
        争点与对抗：\(data.claims.map { "\($0.issue)：主张\($0.claim) / 抗辩\($0.defense) / 法院审查\($0.courtView) / 依据\($0.basis)" }.joined(separator: "；"))
        交付正文（节选）：\(String(lastDeliverableMarkdown.prefix(4000)))
        """
        let system = """
        你是一名独立的“红军挑刺官”（模拟对方律师/严格法官），任务是在交付前尽量攻击这份诉讼可视化/法律成果的薄弱点。你只复核，不篡改主交付物，也不得编造未出现的事实、法条、案号或裁判观点。
        请按下面清单逐项检查并输出简体中文 Markdown：
        1. 事实与时间线漏洞（缺失节点、先后矛盾、说法不一未标、日期/金额存疑）
        2. 证据链与出处风险（无出处、出处与结论不匹配、关键证据缺口、待核实事项）
        3. 法源与案例引用风险（未核验条文/案例、可能已修订、引用超出依据射程、应以原文核对）
        4. 主张/抗辩/法院审查的弱点（哪些点最容易被对方击穿，如何补强）
        5. 图形/文案表达歧义（可能被误读或对我方不利的呈现）
        6. 优先补强清单（按紧急程度排序的前 5 项）
        每条写：攻击点 → 风险说明 → 建议补强动作。最后注明“本复核仅为辅助暴露弱点，不能替代承办律师终审”。
        """
        do {
            let reply = try await LLMClient().complete(settings: settings, system: system, user: shortContext, temperature: 0.3)
            let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            let version = max(deliveryVersion, 1)
            let url = workDir.appendingPathComponent("red_team_review_V\(version).md")
            try trimmed.write(to: url, atomically: true, encoding: .utf8)
            redTeamText = trimmed
            redTeamURL = url
            logs.append("红军挑刺复核完成：\(url.lastPathComponent)")
            Self.appendManifest(
                url: workDir.appendingPathComponent("delivery_manifest.json"),
                module: module,
                title: data.caseName,
                version: version,
                files: [url],
                note: "红军挑刺官独立复核（只暴露弱点，不改主交付物）"
            )
            WorkDocumentHistoryStore.shared.scanNow()
        } catch {
            redTeamError = "红军挑刺复核失败：\(error.localizedDescription)"
        }
    }

    private static func safeBaseName(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = String(cleaned.prefix(50))
        return clipped.isEmpty ? "可视化成果" : clipped
    }

    private static func deliverableMarkdown(module: VisualizationModule, data: VizCaseData) -> String {
        var lines: [String] = []
        let cause = data.cause.isEmpty ? "待核实" : data.cause
        lines.append("案由：\(cause)　模块：\(module.id) \(module.title)")
        lines.append("")
        if !data.summary.isEmpty {
            lines.append("**概述：** \(data.summary)")
            lines.append("")
        }
        switch module.id {
        case "V2":
            lines.append("## 案件时间轴")
            lines.append("| 日期 | 事件 | 经过 | 出处 |")
            lines.append("|---|---|---|---|")
            for e in NativeVisualizationRenderer.sortedEvents(data) {
                lines.append("| \(mdCell(e.date.isEmpty ? "时间待核" : e.date)) | \(mdCell(e.title))\(e.disputed ? "【有争议】" : "") | \(mdCell(e.detail)) | \(mdCell(e.source)) |")
            }
        case "V4":
            lines.append("## 大事记")
            lines.append("| 日期 | 事实 | 出处 | 说法不一/待审 |")
            lines.append("|---|---|---|---|")
            for f in data.facts {
                lines.append("| \(mdCell(f.date)) | \(mdCell(f.fact)) | \(mdCell(f.source)) | \(mdCell(f.dispute)) |")
            }
        case "V3", "V1":
            lines.append("## 主体")
            for p in data.parties { lines.append("- **\(p.role.isEmpty ? "主体" : p.role)**：\(p.name) \(p.note)") }
            lines.append("")
            lines.append("## 法律关系")
            for r in data.relations { lines.append("- \(r.from) → \(r.to)：\(r.label)（出处：\(r.source.isEmpty ? "待补充" : r.source)）") }
        case "V5":
            lines.append("## 争议焦点与庭审对抗")
            for (i, c) in data.claims.enumerated() {
                lines.append("\(i + 1). **争点：\(c.issue)**")
                lines.append("   - 主张\(c.claimant.isEmpty ? "" : "（\(c.claimant)）")：\(c.claim)")
                lines.append("   - 抗辩：\(c.defense)")
                lines.append("   - 法院审查/依据：\(c.courtView) \(c.basis.isEmpty ? "" : "（依据：\(c.basis)）")")
                if !c.source.isEmpty { lines.append("   - 出处：\(c.source)") }
            }
        case "V6":
            lines.append("## \(data.stats.title.isEmpty ? "数据统计" : data.stats.title)")
            lines.append("| 项目 | 数值 | 单位 |")
            lines.append("|---|---|---|")
            for item in data.stats.items {
                let value = item.value.rounded() == item.value ? String(format: "%.0f", item.value) : String(format: "%.2f", item.value)
                lines.append("| \(mdCell(item.label)) | \(value) | \(mdCell(data.stats.unit)) |")
            }
        case "V8":
            lines.append("## 事实经过")
            lines.append("| 序号 | 日期 | 事实 | 出处 | 说法不一/待审 |")
            lines.append("|---|---|---|---|---|")
            for (i, f) in data.facts.enumerated() {
                lines.append("| \(i + 1) | \(mdCell(f.date)) | \(mdCell(f.fact))\(f.disputed ? "【待审】" : "") | \(mdCell(f.source)) | \(mdCell(f.dispute)) |")
            }
            if !data.claims.isEmpty {
                lines.append("")
                lines.append("## 争点与对抗")
                for (i, c) in data.claims.enumerated() {
                    lines.append("\(i + 1). **\(c.issue)**：\(c.claimant)主张\(c.claim)；抗辩：\(c.defense)；法院审查：\(c.courtView)")
                }
            }
        case "V7":
            lines.append("## 课件提纲")
            lines.append("1. 案件概况：\(data.summary)")
            if !data.events.isEmpty {
                lines.append("2. 时间线：")
                for e in NativeVisualizationRenderer.sortedEvents(data) { lines.append("   - \(e.date) \(e.title)：\(e.detail)") }
            }
            if !data.claims.isEmpty {
                lines.append("3. 争议焦点：")
                for c in data.claims { lines.append("   - \(c.issue)：\(c.claim) / \(c.defense)") }
            }
        default:
            lines.append(NativeVisualizationRenderer.markdownBase(data))
        }
        lines.append("")
        lines.append("> 说明：本文件由 OpenLawyer 依据律师提供材料本机生成；事实与引注均请以原件核对，正式提交前由承办律师复核。")
        return lines.joined(separator: "\n")
    }

    private static func mdCell(_ text: String) -> String {
        text.replacingOccurrences(of: "|", with: "／")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func summaryMarkdown(
        module: VisualizationModule,
        data: VizCaseData,
        outputs: [NativeVisualizationRenderer.Output],
        deliverableURLs: [URL] = [],
        snapshot: LegalSourceSnapshot? = nil,
        version: Int = 1,
        privacySummary: String = ""
    ) -> String {
        let title = data.caseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "案件可视化底稿" : data.caseName
        var lines: [String] = []
        lines.append("# \(module.id) \(module.title) · 生成说明")
        lines.append("")
        if let snapshot {
            lines.append(snapshot.declaration)
            lines.append("")
            lines.append("---")
            lines.append("")
        }
        if !privacySummary.isEmpty {
            lines.append("- 隐私门：\(privacySummary)")
        }
        lines.append("- 交付版本：V\(version)（版本化命名，旧版本与律师手改稿只增不覆盖，详见 `delivery_manifest.json` 与 SHA-256 哈希）")
        lines.append("")
        lines.append("- 案件：\(title)（\(data.cause.isEmpty ? "案由待核实" : data.cause)）")
        lines.append("- 已提取：时间事件 \(data.events.count) 条、主体 \(data.parties.count) 个、关系 \(data.relations.count) 条、事实 \(data.facts.count) 条、争点 \(data.claims.count) 个、统计项 \(data.stats.items.count) 项")
        if !data.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("- 概述：\(data.summary)")
        }
        lines.append("")
        lines.append("## 生成文件")
        for url in deliverableURLs {
            let label = url.pathExtension.lowercased() == "docx" ? "Word 可编辑文档" : "PDF 文档"
            lines.append("- `\(url.lastPathComponent)`（\(label)，已保存到工作目录「可视化」）")
        }
        for file in outputs {
            lines.append("- `\(file.fileName)`（\(file.kindLabel)）")
        }
        if !deliverableURLs.isEmpty {
            lines.append("")
            lines.append("## 保存与版本")
            lines.append("- 打开 Word 修改并保存后，工作目录会自动记录新版本与变更摘要；在「交付与工作文档 → 工作文档」中可按时间点打开任意历史版本。")
        }
        let missingSources = data.events.filter { $0.source.trimmingCharacters(in: .whitespaces).isEmpty }.count
            + data.facts.filter { $0.source.trimmingCharacters(in: .whitespaces).isEmpty }.count
        let disputedCount = data.events.filter(\.disputed).count + data.facts.filter(\.disputed).count
        if missingSources > 0 || disputedCount > 0 || data.events.isEmpty && data.facts.isEmpty {
            lines.append("")
            lines.append("## 需律师复核")
            if missingSources > 0 { lines.append("- 有 \(missingSources) 项事实/事件未标出原文出处，正式提交前请核对原件并补充出处。") }
            if disputedCount > 0 { lines.append("- 有 \(disputedCount) 项存在争议或记载不一，已并排/标红展示，请律师逐条裁决。") }
            if data.events.isEmpty && data.facts.isEmpty { lines.append("- 材料中未提取到时间事件或事实，建议补充判决书、合同、流水等材料。") }
        }
        lines.append("")
        lines.append("> 本产物由 OpenLawyer 依据律师提供的材料本机生成（模型仅整理结构化底稿，图表排版由确定性代码渲染），不构成法律意见；正式引用或提交法院前请核对原文。")
        return lines.joined(separator: "\n")
    }

    private static func timestamp() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }
}

func visualizationFileKindLabel(_ url: URL) -> String {
    switch url.pathExtension.lowercased() {
    case "svg": return "SVG 矢量图"
    case "html", "htm": return "HTML 可交互页面"
    case "json": return "JSON 数据"
    case "md": return "Markdown 文本"
    case "pptx": return "PPTX 演示文稿"
    case "docx": return "Word 文档"
    case "pdf": return "PDF"
    default: return url.pathExtension.uppercased().isEmpty ? "文件" : url.pathExtension.uppercased()
    }
}
