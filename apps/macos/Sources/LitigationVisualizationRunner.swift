import Foundation
import SwiftUI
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

    func reset() {
        progress = []
        logs = []
        finalText = ""
        outputs = []
        workDir = nil
        previewURL = nil
        errorText = nil
    }

    func run(
        module: VisualizationModule,
        materialsText: String,
        inputFiles: [URL],
        instruction: String,
        settings: AppSettings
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
                progress.append("正在本机读取所选文件…")
                for file in inputFiles {
                    let result = EvidenceFileReader.read(url: file)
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
                        }
                        fileLogs.append("读取文件失败 \(file.lastPathComponent)：\(message)")
                    }
                }
            }
            guard !materials.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw VisualizationRunError.noReadableMaterial
            }
            logs.append(contentsOf: fileLogs)

            progress.append("模块：\(module.id) \(module.title)")
            progress.append("材料共 \(materials.count) 字，正在请求模型整理结构化案件底稿（只输出 JSON，图表由本机确定性渲染）…")

            let system = NativeVisualizationPrompt.system(moduleID: module.id)
            let user = NativeVisualizationPrompt.user(materials: materials, instruction: instruction)
            let raw: String
            do {
                raw = try await LLMClient().complete(settings: settings, system: system, user: user, temperature: 0.2)
            } catch {
                throw VisualizationRunError.modelFailed(error.localizedDescription)
            }
            progress.append("模型返回完成，正在解析案件底稿…")
            logs.append("模型原始返回（前 2000 字）：\n\(String(raw.prefix(2000)))")

            guard let data = VizCaseDataParser.parse(raw) else {
                throw VisualizationRunError.parseFailed("未能从返回内容中解析出案件底稿，请重试一次。返回片段：\(String(raw.prefix(240)))")
            }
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
            var outputURLs: [URL] = []
            for item in rendered {
                let url = workDir.appendingPathComponent(item.fileName)
                try item.content.write(to: url, atomically: true, encoding: .utf8)
                outputURLs.append(url)
            }

            // 生成可编辑 Word 与 PDF，保存进工作目录「可视化」下；律师用 Word 保存后自动记录新版本。
            let deliverableTitle = "\(title) · \(module.title)"
            let baseName = Self.safeBaseName("\(title)-\(module.id)\(module.title)")
            let docxURL = workDir.appendingPathComponent("\(baseName).docx")
            let pdfURL = workDir.appendingPathComponent("\(baseName).pdf")
            let deliverableBody = Self.deliverableMarkdown(module: module, data: data)
            var deliverableURLs: [URL] = []
            if MarkdownDocumentExporter.writeWord(
                title: deliverableTitle,
                body: deliverableBody,
                lawyerName: settings.lawyerName,
                firmName: settings.firmName,
                to: docxURL
            ) {
                deliverableURLs.append(docxURL)
                logs.append("已生成 Word：\(docxURL.lastPathComponent)")
            }
            if MarkdownDocumentExporter.writePDF(
                title: deliverableTitle,
                body: deliverableBody,
                lawyerName: settings.lawyerName,
                firmName: settings.firmName,
                to: pdfURL
            ) {
                deliverableURLs.append(pdfURL)
                logs.append("已生成 PDF：\(pdfURL.lastPathComponent)")
            }
            outputURLs = deliverableURLs + outputURLs

            let summary = Self.summaryMarkdown(module: module, data: data, outputs: rendered, deliverableURLs: deliverableURLs)
            try summary.write(to: workDir.appendingPathComponent("生成说明.md"), atomically: true, encoding: .utf8)
            WorkDocumentHistoryStore.shared.scanNow()
            finalText = summary
            outputs = outputURLs
            previewURL = outputURLs.first { ["html", "htm", "svg"].contains($0.pathExtension.lowercased()) }
            progress.append("已生成 \(outputURLs.count) 个文件，已保存到工作目录：\(workDir.path)")
            progress.append("Word 可直接在「交付与工作文档」中打开编辑，保存后自动记录新版本；历史版本可按时间点打开。")
        } catch {
            errorText = error.localizedDescription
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

    private static func summaryMarkdown(module: VisualizationModule, data: VizCaseData, outputs: [NativeVisualizationRenderer.Output], deliverableURLs: [URL] = []) -> String {
        let title = data.caseName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "案件可视化底稿" : data.caseName
        var lines: [String] = []
        lines.append("# \(module.id) \(module.title) · 生成说明")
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
