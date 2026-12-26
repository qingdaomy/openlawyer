import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PDFKit
import Vision
import ImageIO
import OpenLawyerCore

enum EvidenceCaseType: String, CaseIterable, Identifiable {
    case civil
    case criminal
    case admin

    var id: String { rawValue }

    var title: String {
        switch self {
        case .civil: return "民商事案件"
        case .criminal: return "刑事案件"
        case .admin: return "行政案件"
        }
    }

    var subtitle: String {
        switch self {
        case .civil: return "分析证据，梳理案情，简化案情"
        case .criminal: return "寻关键证据，还原事实，浮现真相"
        case .admin: return "洞察程序证据、明晰行政争议"
        }
    }

    var symbol: String {
        switch self {
        case .civil: return "heart.text.square"
        case .criminal: return "book.closed.fill"
        case .admin: return "building.columns.fill"
        }
    }

    var tint: Color {
        switch self {
        case .civil: return Theme.red
        case .criminal: return Theme.accent
        case .admin: return Theme.purple
        }
    }

    var available: Bool { true }

    /// 严格限定当前案件类型的分析范围，避免选择民事/行政时混入刑事内容。
    var scopeRule: String {
        switch self {
        case .civil:
            return "本案已选择【民商事案件】。全部分析（含标题、摘要、正文、表格、脚注与文书标题）只能使用民商事法律概念、诉讼程序与文书体例，围绕民商事法律关系、请求权基础、举证责任、证据三性/证明力、争议焦点、责任承担与诉讼请求展开；严禁出现任何其他案件类型的专有名词、程序阶段、强制措施、法律责任或审查表述，也不得引用其他案件类型的程序法条文。"
        case .criminal:
            return "本案已选择【刑事案件】。全部分析（含标题、摘要、正文、表格、脚注与文书标题）只能使用刑事辩护的法律概念、程序与文书体例，围绕犯罪构成、证据合法性、证明标准、罪与非罪、此罪与彼罪、量刑情节与辩护意见展开；严禁出现任何其他案件类型的专有名词、请求权基础、交易与合同责任表述或审查表述，也不得引用其他案件类型的程序法条文。"
        case .admin:
            return "本案已选择【行政案件】。全部分析（含标题、摘要、正文、表格、脚注与文书标题）只能使用行政争议与行政行为合法性审查的法律概念、程序与文书体例，围绕主体职权、事实证据、法定程序、法律适用、裁量明显不当、被告举证责任等展开；严禁出现任何其他案件类型的专有名词、刑事责任与辩护表述、民商事请求权或交易责任表述，也不得引用其他案件类型的程序法条文。"
        }
    }
}

private enum EvidenceMaterial: String, CaseIterable, Identifiable, Hashable {
    case checklist
    case timeline

    var id: String { rawValue }

    var title: String {
        switch self {
        case .checklist: return "证据清单"
        case .timeline: return "诉讼可视化"
        }
    }

    var subtitle: String {
        switch self {
        case .checklist: return "Agent 规划生成证据清单"
        case .timeline: return "梳理案件事实，生成案件时间轴"
        }
    }

    var symbol: String {
        switch self {
        case .checklist: return "list.bullet.rectangle"
        case .timeline: return "clock.arrow.circlepath"
        }
    }

    var tint: Color {
        switch self {
        case .checklist: return Theme.accent
        case .timeline: return Theme.purple
        }
    }
}

private struct EvidenceReadingFile: Identifiable {
    enum Status: Equatable {
        case queued
        case reading
        case ready(characterCount: Int, truncated: Bool)
        case needsPassword
        case wrongPassword
        case failed(String)

        var needsPasswordRetry: Bool {
            switch self {
            case .needsPassword, .wrongPassword: return true
            default: return false
            }
        }
    }

    let id = UUID()
    let url: URL
    let name: String
    let size: Int64
    var status: Status = .queued
    var text: String = ""

    var sizeText: String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

final class EvidenceLoadToken: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

enum EvidenceFileReader {
    static var allowedTypes: [UTType] {
        var types: [UTType] = ContractFileImporter.allowedTypes
        if !types.contains(.image) { types.append(.image) }
        for ext in ["heic", "csv", "tsv", "json", "html", "htm", "xlsx"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) { types.append(type) }
        }
        return types
    }

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"
    ]

    static func read(
        url: URL,
        password: String? = nil,
        isCancelled: @escaping () -> Bool = { false },
        progress: @escaping (Double, String) -> Void = { _, _ in }
    ) -> Result<(String, Bool), EvidenceReadError> {
        if isCancelled() { return .failure(.cancelled) }
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) {
            if isCancelled() { return .failure(.cancelled) }
            progress(0.08, "正在读取图片文件…")
            progress(0.18, "正在进行图片 OCR 文字识别…")
            guard let text = ocrImage(url), text.count >= 2 else {
                if isCancelled() { return .failure(.cancelled) }
                return .failure(.message("未能从图片中识别到文字，请确认图片清晰或换一张"))
            }
            if isCancelled() { return .failure(.cancelled) }
            progress(0.95, "图片 OCR 完成，正在整理识别文字（共 \(text.count) 字）…")
            let limit = 300_000
            let truncated = text.count > limit
            progress(1.0, "图片 OCR 识别完成")
            return .success((String(text.prefix(limit)), truncated))
        }
        if ext == "pdf" {
            switch ContractFileImporter.readPDF(url, password: password, isCancelled: isCancelled, progress: progress) {
            case .success(let text):
                let limit = 1_000_000
                let truncated = text.count > limit
                return .success((String(text.prefix(limit)), truncated))
            case .passwordRequired:
                return .failure(.passwordRequired)
            case .wrongPassword:
                return .failure(.wrongPassword)
            case .cancelled:
                return .failure(.cancelled)
            case .noText:
                // 加密 PDF、扫描件或只有水印文字层的 PDF，自动按页 OCR（长文件处理至 400 页、100 万字）。
                progress(0.66, "PDF 无文字层，正在准备逐页 OCR（最多 400 页）…")
                guard let document = unlockedPDF(url, password: password) else {
                    return .failure(.message("PDF 无法打开，请确认文件未损坏"))
                }
                let maxPages = 400
                let charLimit = 1_000_000
                let ocrText = ocrPDF(document, maxPages: maxPages, isCancelled: isCancelled, progress: progress)
                if isCancelled() { return .failure(.cancelled) }
                guard let ocrText, ocrText.count >= 2 else {
                    return .failure(.message("PDF 已解锁，但未识别出文字；可能是空白扫描件或清晰度不足"))
                }
                let truncated = ocrText.count > charLimit || document.pageCount > maxPages
                let clipped = String(ocrText.prefix(charLimit))
                progress(1.0, "PDF OCR 识别完成（共识别 \(ocrText.count) 字）")
                return .success((clipped, truncated))
            case .unreadable:
                return .failure(.message("PDF 无法打开，请确认文件未损坏"))
            }
        }
        let electronicExt: Set<String> = ["csv", "tsv", "json", "html", "htm", "xlsx"]
        if electronicExt.contains(ext) {
            if isCancelled() { return .failure(.cancelled) }
            progress(0.12, "正在读取电子数据文件…")
            let rawText: String?
            if ext == "xlsx" {
                switch DocumentAttachmentReader.read(url: url) {
                case .success(let (text, _)): rawText = text
                case .failure: rawText = nil
                }
            } else {
                rawText = (try? String(contentsOf: url, encoding: .utf8))
                    ?? (try? String(contentsOf: url, encoding: .utf16))
            }
            if let rawText, !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let limit = 1_000_000
                let truncated = rawText.count > limit
                progress(1.0, "电子数据文件读取完成（共 \(rawText.count) 字）")
                return .success((String(rawText.prefix(limit)), truncated))
            }
        }
        if let text = ContractFileImporter.read(
            url,
            isCancelled: isCancelled,
            progress: { fraction, stage in
                progress(0.04 + 0.96 * min(1, max(0, fraction)), stage)
            }
        ) {
            if isCancelled() { return .failure(.cancelled) }
            let limit = 1_000_000
            let truncated = text.count > limit
            progress(1.0, "文件读取完成（共 \(text.count) 字）")
            return .success((String(text.prefix(limit)), truncated))
        }
        if isCancelled() { return .failure(.cancelled) }
        return .failure(.message("无法解析该文件，请确认文件未损坏或转换为 PDF / Word 后重试"))
    }

    private static func unlockedPDF(_ url: URL, password: String?) -> PDFDocument? {
        guard let document = PDFDocument(url: url) else { return nil }
        if document.isLocked {
            guard let password = password?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !password.isEmpty,
                  document.unlock(withPassword: password) else { return nil }
        }
        return document
    }

    private static func ocrPDF(
        _ document: PDFDocument,
        maxPages: Int,
        isCancelled: () -> Bool = { false },
        progress: @escaping (Double, String) -> Void = { _, _ in }
    ) -> String? {
        let pageCount = min(document.pageCount, maxPages)
        guard pageCount > 0 else { return nil }
        var pageTexts: [String] = []
        var total = 0
        for index in 0..<pageCount {
            if isCancelled() { return nil }
            let fraction = 0.68 + 0.28 * Double(index) / Double(max(1, pageCount))
            progress(fraction, "正在 OCR 扫描页（第 \(index + 1)/\(pageCount) 页，已识别 \(total) 字）…")
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width > 1, bounds.height > 1 else { continue }
            let scale = max(1.2, min(2.2, 1800.0 / max(bounds.width, bounds.height)))
            let target = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let thumbnail = page.thumbnail(of: target, for: .mediaBox)
            guard let cgImage = thumbnail.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let text = ocrCGImage(cgImage),
                  !text.isEmpty else { continue }
            pageTexts.append(text)
            total += text.count
            if total >= 1_000_000 { break }
        }
        let joined = pageTexts.joined(separator: "\n\u{000C}\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }

    private static func ocrImage(_ url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        return ocrCGImage(image)
    }

    private static func ocrCGImage(_ image: CGImage) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        let lines = (request.results ?? []).compactMap { observation -> String? in
            observation.topCandidates(1).first?.string
        }
        let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
}

enum EvidenceReadError: Error {
    case message(String)
    case passwordRequired
    case wrongPassword
    case cancelled
}

/// 16 组子 Agent 深度阅卷：先分组并行阅卷，再汇总阅卷分析，最后起草辩护词、
/// 证据质证意见与法庭辩论意见（含模拟控辩交锋）。
private enum DeepEvidenceReviewer {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    static func shouldRun(_ instructions: String) -> Bool {
        let text = instructions
        if text.contains("子Agent") || text.contains("子 Agent") || text.contains("子agent") || text.contains("子代理") {
            return true
        }
        if text.contains("辩护词") && (text.contains("质证意见") || text.contains("法庭辩论意见") || text.contains("庭审辩论")) {
            return true
        }
        return false
    }

    static func isCriminalInstruction(_ text: String) -> Bool {
        ["刑事", "辩护人", "辩护词", "公诉人", "被告人", "会见", "取保", "批捕", "量刑"].contains {
            text.contains($0)
        }
    }

    private static func splitChunks(_ text: String, count: Int) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let ns = trimmed as NSString
        let total = ns.length
        let target = max(1, count)
        guard total > target else {
            return (0..<total).map { ns.substring(with: NSRange(location: $0, length: 1)) }
        }
        let approximate = max(1, total / target)
        var chunks: [String] = []
        var start = 0
        for index in 0..<target {
            guard start < total else { break }
            var end = index == target - 1 ? total : min(total, start + approximate)
            if end < total {
                let searchLength = min(total - end, max(200, approximate / 5))
                let range = ns.range(of: "\n", options: [], range: NSRange(location: end, length: searchLength))
                if range.location != NSNotFound { end = range.location + 1 }
            }
            let piece = ns.substring(with: NSRange(location: start, length: end - start))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !piece.isEmpty { chunks.append(piece) }
            start = end
        }
        return chunks
    }

    private static func lawyerIdentity(settings: AppSettings) -> String {
        let lawyer = settings.lawyerName.trimmingCharacters(in: .whitespacesAndNewlines)
        let firm = settings.firmName.trimmingCharacters(in: .whitespacesAndNewlines)
        let areas = PracticeAreaStore.load().sorted().joined(separator: "、")
        let displayLawyer = lawyer.isEmpty ? "值班律师" : lawyer
        let displayFirm = firm.isEmpty ? "律师事务所" : firm
        let areaText = areas.isEmpty ? "诉讼与争议解决" : areas
        return "\(displayFirm) \(displayLawyer)律师（执业方向：\(areaText)）"
    }

    static func run(
        files: [EvidenceReadingFile],
        caseType: EvidenceCaseType,
        facts: String,
        settings: AppSettings,
        skillContext: String = "",
        legalRegionCode: String,
        progress: @escaping @MainActor (Double, String) -> Void
    ) async throws -> String {
        let identity = lawyerIdentity(settings: settings)
        let combined = files.enumerated().map { index, file in
            "【证据文件 \(index + 1)：\(file.name)】\n\(file.text)"
        }.joined(separator: "\n\n")
        let totalChars = combined.count
        let targetChunk = 6_000
        let groupTarget = max(8, min(48, Int(ceil(Double(totalChars) / Double(targetChunk)))))
        let chunks = splitChunks(combined, count: groupTarget)
        guard !chunks.isEmpty else {
            throw Failure(message: "没有可供深度阅卷的证据文本")
        }
        let groupCount = chunks.count
        let roleLabel: String
        switch caseType {
        case .criminal: roleLabel = "刑事辩护律师"
        case .civil: roleLabel = "民商事诉讼律师"
        case .admin: roleLabel = "行政案件代理律师"
        }
        let scopeRule = caseType.scopeRule
        let legalRule = LegalRegions.promptRule(code: legalRegionCode)
        let legalRegionName = LegalRegions.region(code: legalRegionCode).name
        let evidenceKindText: String
        let favorableText: String
        switch caseType {
        case .civil:
            evidenceKindText = "3. 取证来源、证据种类、合法性/真实性/关联性疑点（重点审查合同、转账凭证、收据、聊天记录、电子数据、证人证言、鉴定意见等民商事证据）"
            favorableText = "5. 对代理有利与不利的要点"
        case .criminal:
            evidenceKindText = "3. 取证来源、法定证据种类、合法性/真实性/关联性疑点（重点：笔录、鉴定意见、电子数据、搜查扣押、辨认笔录、到案经过等）"
            favorableText = "5. 对辩护有利与不利的要点"
        case .admin:
            evidenceKindText = "3. 取证来源、证据种类、合法性/真实性/关联性疑点（重点审查被告职权依据、行政程序证据、事实证据、法律适用依据及原告举证情况）"
            favorableText = "5. 对代理有利与不利的要点"
        }
        await progress(0.01, "准备深度阅卷：共 \(totalChars) 字材料，将启动 \(groupCount) 组子 Agent 分组全覆盖阅卷…")

        var summaries = Array(repeating: "", count: groupCount)
        var failures: [String] = []
        let batchSize = 4

        for start in stride(from: 0, to: groupCount, by: batchSize) {
            try Task.checkCancellation()
            let end = min(groupCount, start + batchSize)
            let batchFraction = 0.04 + 0.54 * Double(start) / Double(max(1, groupCount))
            await progress(batchFraction, "子 Agent 分组阅卷中：第 \(start + 1)–\(end) 组 / 共 \(groupCount) 组（每批最多 4 组并行），已完成 \(start) 组，共 \(totalChars) 字材料")
            await withTaskGroup(of: (Int, Result<String, Error>).self) { group in
                for index in start..<end {
                    let chunk = chunks[index]
                    group.addTask {
                        if Task.isCancelled { return (index, .failure(CancellationError())) }
                        let system = """
                        你是一名服务中国律师的阅卷子助理，服务于\(identity)。你是\(roleLabel)，负责第 \(index + 1)/\(groupCount) 组证据的初步阅卷。
                        \(legalRule)
                        \(scopeRule)
                        \(skillContext.isEmpty ? "" : "律师为本次阅卷选择的技能/专家规范，请严格遵循：\n" + String(skillContext.prefix(20_000)))
                        只依据律师给出的任务说明和本组证据片段，不得编造证据、人物、时间、金额、法条、案号、程序节点或案件细节；无法确认的必须标注【待核实：需核对原件】。输出简体中文 Markdown，要点化、具体、克制。
                        """
                        let user = """
                        律师给出的任务说明与案情（节选）：
                        \(facts.isEmpty ? "（律师未填写额外说明，按\(roleLabel)证据阅卷处理）" : facts)

                        适用法域：\(legalRegionName)
                        案件类型：\(caseType.title)
                        本组证据片段（第 \(index + 1)/\(groupCount) 组；可能跨文件、跨页）：
                        \(chunk)

                        请完成本组阅卷并只输出以下六部分：
                        1. 本组证据来源线索（文件名/页码/证据名称，材料未显示页码就写文件名片段）
                        2. 关键事实、人物、时间、地点、金额、行为（逐条列出）
                        \(evidenceKindText)
                        4. 与其他证据、陈述或常理可能存在的矛盾、缺口
                        \(favorableText)
                        6. 需打开原件或补充核实的事项
                        """
                        do {
                            let reply = try await LLMClient().completeLong(
                                settings: settings,
                                system: system,
                                user: user,
                                temperature: 0.15,
                                maxTokens: 8192,
                                maxRounds: 3
                            )
                            return (index, .success(reply.trimmingCharacters(in: .whitespacesAndNewlines)))
                        } catch {
                            return (index, .failure(error))
                        }
                    }
                }
                var finishedInBatch = 0
                for await (index, result) in group {
                    finishedInBatch += 1
                    switch result {
                    case .success(let text):
                        summaries[index] = text
                        let fraction = 0.04 + 0.54 * Double(start + finishedInBatch) / Double(max(1, groupCount))
                        await progress(fraction, "第 \(index + 1)/\(groupCount) 组子 Agent 阅卷完成（本组约 \(chunks[index].count) 字），已完成 \(start + finishedInBatch)/\(groupCount) 组")
                    case .failure(let error):
                        failures.append("第 \(index + 1) 组：\(error.localizedDescription)")
                        let fraction = 0.04 + 0.54 * Double(start + finishedInBatch) / Double(max(1, groupCount))
                        await progress(fraction, "第 \(index + 1)/\(groupCount) 组子 Agent 失败：\(error.localizedDescription)，已完成 \(start + finishedInBatch)/\(groupCount) 组")
                    }
                }
            }
            try Task.checkCancellation()
        }
        try Task.checkCancellation()

        let usable = summaries.enumerated().filter { !$0.element.isEmpty }
        guard !usable.isEmpty else {
            throw Failure(message: "子 Agent 阅卷均失败：\(failures.first ?? "未知错误")")
        }
        let subText = usable.map { item in
            "【第 \(item.offset + 1)/\(groupCount) 组子 Agent 摘要】\n\(item.element)"
        }.joined(separator: "\n\n")

        try Task.checkCancellation()
        await progress(0.60, "\(groupCount) 组子 Agent 分组阅卷完成（成功 \(usable.count) 组\(failures.isEmpty ? "" : "，失败 \(failures.count) 组")），正在汇总全部结果…")
        let aggregateRequirements: String
        let aggregateTitle: String
        switch caseType {
        case .civil:
            aggregateTitle = "民商事案件"
            aggregateRequirements = """
            请汇总为一份可直接用于起草民商事代理文书的《阅卷分析报告》，至少包括：
            1. 案件材料与证据清单概览（按证据/文件分组，注明来源组号/文件名）
            2. 事实时间线（时间 | 事件 | 证据依据 | 争议/待核实）
            3. 诉辩双方主张与争议焦点（仅限民商事法律关系，聚焦合同、侵权、公司等民商事争议）
            4. 各类证据的三性审查与证明力分析（重点：合同、转账凭证、收据、聊天记录、电子数据、证人证言、鉴定意见等）
            5. 对我方有利/不利的证据与事实，证据链缺口或瑕疵线索
            6. 法律适用与责任承担的初步分析（请求权基础、抗辩事由、诉讼请求能否成立；只写有把握的现行法条，不虚构条文与案例；不确定标注【待核实】）
            7. 下一步补充证据、申请鉴定、调取证据、申请证人出庭等建议
            如果某组阅卷失败，在报告末尾明确注明未覆盖范围，不得凭空补齐。
            """
        case .criminal:
            aggregateTitle = "刑事案件"
            aggregateRequirements = """
            请汇总为一份可直接用于起草刑事辩护文书的《阅卷分析报告》，至少包括：
            1. 案件材料与证据清单概览（按证据/文件分组，注明来源组号/文件名）
            2. 事实时间线（时间 | 事件 | 证据依据 | 争议/待核实）
            3. 控辩双方可能的争议焦点
            4. 各类证据的三性审查与证明力分析（重点：笔录、鉴定意见、电子数据、搜查扣押、辨认、到案经过等）
            5. 对我方有利/不利的证据与事实，证据链缺口、非法证据排除或瑕疵线索
            6. 法律适用、定罪量刑或处理意见的初步分析（只写有把握的现行法条，不虚构条文与案例；不确定标注【待核实】）
            7. 下一步补充阅卷、调取证据、申请证人/鉴定人出庭、非法证据排除等建议
            如果某组阅卷失败，在报告末尾明确注明未覆盖范围，不得凭空补齐。
            """
        case .admin:
            aggregateTitle = "行政案件"
            aggregateRequirements = """
            请汇总为一份可直接用于起草行政案件代理文书的《阅卷分析报告》，至少包括：
            1. 案件材料与证据清单概览（按证据/文件分组，注明来源组号/文件名）
            2. 行政程序与事实时间线（时间 | 事件/程序节点 | 证据依据 | 争议/待核实）
            3. 原被告主张与争议焦点
            4. 各类证据的三性审查与证明力分析（重点：被告职权依据、行政程序证据、事实证据、法律适用依据；并关注被告对行政行为合法性的举证责任）
            5. 对我方有利/不利的证据与事实，证据链缺口或程序瑕疵线索
            6. 行政行为合法性审查初步分析（主体职权、事实与证据、法定程序、法律适用、裁量是否明显不当；只写有把握的现行法条，不虚构条文与案例；不确定标注【待核实】）
            7. 下一步补充证据、申请调取证据、申请证人/鉴定人出庭等建议
            如果某组阅卷失败，在报告末尾明确注明未覆盖范围，不得凭空补齐。
            """
        }
        let aggregateSystem = """
        你是\(identity)，一位经验丰富的\(roleLabel)和阅卷主办律师。
        \(legalRule)
        \(scopeRule)
        \(skillContext.isEmpty ? "" : "律师为本次阅卷选择的技能/专家规范，请严格遵循：\n" + String(skillContext.prefix(20_000)))
        你只能依据子 Agent 对真实证据材料的摘要进行汇总，不得补写材料中没有的证据、人物、日期、金额、法条或程序节点；摘要不足的地方写【待核实：需核对原件】。用简体中文 Markdown，直接输出，不要寒暄。
        """
        let aggregateUser = """
        律师原始任务说明：
        \(facts.isEmpty ? "（未提供额外说明）" : facts)

        适用法域：\(legalRegionName)
        案件类型：\(aggregateTitle)
        子 Agent 已分 \(groupCount) 组完成阅卷，以下是各组的真实摘要：
        \(subText)

        \(aggregateRequirements)
        """
        try Task.checkCancellation()
        await progress(0.64, "正在汇总生成《阅卷分析报告》（依据 \(usable.count) 组子 Agent 摘要）…")
        var aggregated = try await LLMClient().completeLong(
            settings: settings,
            system: aggregateSystem,
            user: aggregateUser,
            temperature: 0.2,
            maxTokens: 8192,
            maxRounds: 8
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !aggregated.isEmpty else {
            throw Failure(message: "汇总阅卷没有返回内容")
        }
        var aggregateCheck = EvidenceReviewCompleteness.assessAggregate(aggregated, caseType: caseType.rawValue)
        if !aggregateCheck.isComplete {
            await progress(0.67, "汇总报告完整性检查提示：\(aggregateCheck.summary)，正在自动补全缺失内容…")
            let repairSystem = aggregateSystem + "\n特别注意：上一次输出存在不完整风险（\(aggregateCheck.missingSections.isEmpty ? "可能被截断" : "缺失：" + aggregateCheck.missingSections.joined(separator: "、"))）。请输出完整、无删减、包含全部要求章节的《阅卷分析报告》，不得中途停止或省略。"
            let repairUser = aggregateUser + "\n\n上一次不完整输出（仅供参考，不要因此缩短；请输出补全后的完整版）：\n" + String(aggregated.prefix(30_000))
            if let repaired = try? await LLMClient().completeLong(
                settings: settings,
                system: repairSystem,
                user: repairUser,
                temperature: 0.2,
                maxTokens: 8192,
                maxRounds: 8
            ).trimmingCharacters(in: .whitespacesAndNewlines) {
                let repairedCheck = EvidenceReviewCompleteness.assessAggregate(repaired, caseType: caseType.rawValue)
                if !repaired.isEmpty && (repairedCheck.isComplete || repaired.count > aggregated.count) {
                    aggregated = repaired
                    aggregateCheck = repairedCheck
                }
            }
        }
        await progress(0.69, "阅卷汇总内容校验：\(aggregateCheck.isComplete ? "内容完整" : "已尽力补全，仍建议核对")（\(aggregateCheck.summary)）…")

        let defenseTitle: String
        switch caseType {
        case .criminal: defenseTitle = "辩护词"
        case .civil: defenseTitle = "代理词"
        case .admin: defenseTitle = "行政诉讼代理词"
        }
        try Task.checkCancellation()
        await progress(0.76, "阅卷分析报告已生成，正在并行起草 3 份文书：\(defenseTitle)、证据质证意见、法庭辩论意见…")
        let styleRule = """
        语言风格（必须严格遵守）：去除 AI 腔，以自然人尤其是执业\(roleLabel)的实务语言起草；短句与长句结合，少用空泛排比、口号、模板化过渡词，不要出现“综上所述”“值得注意的是”“不难发现”“作为一名AI”“本文认为”等腔调；意见要具体落到证据名称、卷宗页码、人物、时间、金额与争点上，逻辑直接、有分寸，像律师准备提交法庭的文书。
        不得编造证据、事实、法条、案号、程序节点或承诺办案结果；材料没有的姓名、阶段、页码等写【待核实：需核对原件】；只引用有把握的现行法律条文，不确定的法条写“相关法条【待核实】”。
        """
        let draftContext = String((aggregated + "\n\n【子 Agent 摘要备查】\n" + subText).prefix(50_000))
        let baseInfo = """
        律师身份：\(identity)
        适用法域：\(legalRegionName)
        案件类型：\(caseType.title)
        律师原始任务说明：
        \(facts.isEmpty ? "（未提供额外说明）" : facts)
        """

        struct DraftSpec: Sendable {
            let key: String
            let title: String
            let instruction: String
        }
        let defenseInstruction: String
        let evidenceInstruction: String
        let debateInstruction: String
        switch caseType {
        case .civil:
            defenseInstruction = """
            请起草一份《代理词》。
            要求：
            - 以律师本人第一人称，使用真实律师信息（\(identity)）；若材料显示委托人姓名则使用，未显示写【委托人姓名待核实】；
            - 结构：标题、致送法庭称谓（“审判长、审判员：”）、前言（依法接受委托担任诉讼代理人）、事实与理由、争议焦点与代理意见（围绕诉讼请求、请求权基础、证据采信、责任承担分点展开）、结论、落款（\(identity)及日期）；
            - 每一组代理意见尽量对应具体证据文件和阅卷汇总中的依据；没有原文支撑的细节写【待核实：需核对原件】，不要补写；
            - 严格保持民商事案件边界，仅使用民商事诉讼程序与代理文书表述。
            """
            evidenceInstruction = """
            请起草一份《证据质证意见》。
            要求：
            - 先以简明表格列证据总览（证据名称/来源 | 证据种类 | 证明目的 | 合法性 | 真实性 | 关联性 | 证明力与初步意见）；
            - 然后按证据组逐项展开质证意见，重点关注合同、转账凭证、收据、聊天记录、电子数据、证人证言、鉴定意见等民商事证据的来源、形式与证明力；
            - 结合阅卷汇总指出瑕疵、矛盾、缺口以及可申请补正、调取原件、通知证人/鉴定人出庭等事项；
            - 严格保持民商事案件边界；不得编造证据内容或页码，未核实的写【待核实：需核对原件】，落款为\(identity)及日期。
            """
            debateInstruction = """
            请起草一份《法庭辩论意见》。
            要求：
            - 围绕事实认定、证据采信、法律适用、责任承担以及诉讼请求是否成立展开，回应对方当事人/代理人可能提出的观点；
            - 末尾必须附一节“模拟庭审交锋（对方可能观点与我方回应）”，用 Markdown 表格列出：对方可能观点 | 我方回应依据与要点；把\(roleLabel)在庭审中可能被追问的问题和回应准备写具体；
            - 严格保持民商事案件边界；不得编造证据、法条或程序节点，未核实内容写【待核实：需核对原件】，落款为\(identity)及日期。
            """
        case .criminal:
            defenseInstruction = """
            请起草一份《辩护词》。
            要求：
            - 以律师本人第一人称，使用真实律师信息（\(identity)）；若材料显示被告人/委托人姓名则使用，未显示写【被告人/委托人姓名待核实】；
            - 结构：标题、致送法庭称谓（“审判长、审判员：”）、前言（依法接受委托或指派担任辩护人）、事实与证据分析、辩护意见（从定性、证据、程序、量刑或裁量情节分点展开）、结论、落款（\(identity)及日期）；
            - 每一组辩护意见尽量对应具体证据文件和阅卷汇总中的依据；没有原文支撑的细节写【待核实：需核对原件】，不要补写；
            - 如涉及庭审策略，可在适当位置写明“以上意见，请合议庭充分考虑”。
            """
            evidenceInstruction = """
            请起草一份《证据质证意见》。
            要求：
            - 先以简明表格列证据总览（证据名称/来源 | 证据种类 | 证明目的 | 合法性 | 真实性 | 关联性 | 证明力与初步意见）；
            - 然后按证据组逐项展开质证意见，重点关注来源与取证程序、笔录制作、鉴定意见、电子数据提取、搜查扣押、辨认笔录、到案经过等审查要点；
            - 结合阅卷汇总指出瑕疵、矛盾、缺口以及可申请补正、调取原件、通知证人/鉴定人出庭或申请非法证据排除的事项；
            - 不得编造证据内容或页码；未核实的写【待核实：需核对原件】，落款为\(identity)及日期。
            """
            debateInstruction = """
            请起草一份《法庭辩论意见》。
            要求：
            - 围绕事实认定、证据采信、法律适用、程序问题以及量刑/裁量情节展开，回应公诉人（或对方当事人）可能提出的观点；
            - 末尾必须附一节“模拟控辩交锋（公诉人/对方可能观点与辩护回应）”，用 Markdown 表格列出：对方可能观点 | 我方回应依据与要点；把\(roleLabel)在庭审中可能被追问的问题和回应准备写具体；
            - 不得编造证据、法条或程序节点，未核实内容写【待核实：需核对原件】，落款为\(identity)及日期。
            """
        case .admin:
            defenseInstruction = """
            请起草一份《行政诉讼代理词》。
            要求：
            - 以律师本人第一人称，使用真实律师信息（\(identity)）；若材料显示原告/第三人姓名则使用，未显示写【原告/第三人姓名待核实】；
            - 结构：标题、致送法庭称谓（“审判长、审判员：”）、前言（依法接受委托担任诉讼代理人）、诉讼请求与事实理由、行政行为合法性审查代理意见（主体职权、事实与证据、法定程序、法律适用、裁量是否明显不当）、结论、落款（\(identity)及日期）；
            - 重点回应被告对行政行为合法性的举证责任；没有原文支撑的细节写【待核实：需核对原件】，不要补写；
            - 严格保持行政案件边界，仅使用行政争议与行政诉讼程序表述。
            """
            evidenceInstruction = """
            请起草一份《证据质证意见》。
            要求：
            - 先以简明表格列证据总览（证据名称/来源 | 证据种类 | 证明目的 | 合法性 | 真实性 | 关联性 | 证明力与初步意见）；
            - 重点审查被告作出行政行为的职权依据、程序证据、事实证据、法律适用依据及原告举证情况；
            - 结合阅卷汇总指出程序瑕疵、证据缺口以及可申请调取证据、通知证人/鉴定人出庭等事项；
            - 严格保持行政案件边界；不得编造证据内容或页码，未核实写【待核实：需核对原件】，落款为\(identity)及日期。
            """
            debateInstruction = """
            请起草一份《法庭辩论意见》。
            要求：
            - 围绕行政行为合法性审查（主体职权、事实证据、法定程序、法律适用、裁量明显不当）展开，回应行政机关/第三人可能提出的观点；
            - 末尾必须附一节“模拟庭审交锋（行政机关/第三人可能观点与我方回应）”，用 Markdown 表格列出：对方可能观点 | 我方回应依据与要点；
            - 严格保持行政案件边界；不得编造证据、法条或程序节点，未核实内容写【待核实：需核对原件】，落款为\(identity)及日期。
            """
        }
        let specs: [DraftSpec] = [
            DraftSpec(key: "defense", title: defenseTitle, instruction: defenseInstruction),
            DraftSpec(key: "evidence", title: "证据质证意见", instruction: evidenceInstruction),
            DraftSpec(key: "debate", title: "法庭辩论意见", instruction: debateInstruction)
        ]

        var draftResults: [String: String] = [:]
        var draftErrors: [String] = []
        await withTaskGroup(of: (String, Result<String, Error>).self) { group in
            for spec in specs {
                group.addTask {
                    if Task.isCancelled { return (spec.key, .failure(CancellationError())) }
                    let system = """
                    你是一名服务中国律师的执业律师，\(identity)，正在以本人身份起草诉讼文书。
                    \(legalRule)
                    \(styleRule)
                    \(scopeRule)
                    \(skillContext.isEmpty ? "" : "律师为本次阅卷选择的技能/专家规范，请严格遵循：\n" + String(skillContext.prefix(20_000)))
                    只能依据提供的阅卷汇总和证据摘要写作，不得虚构材料；直接输出完整 Markdown 正文，不要输出写作说明或过程。
                    """
                    let user = """
                    \(baseInfo)

                    阅卷分析汇总与证据摘要：
                    \(draftContext)

                    \(spec.instruction)
                    """
                    do {
                        let reply = try await LLMClient().completeLong(
                            settings: settings,
                            system: system,
                            user: user,
                            temperature: 0.3,
                            maxTokens: 8192,
                            maxRounds: 5
                        )
                        let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty { throw Failure(message: "返回为空") }
                        return (spec.key, .success(trimmed))
                    } catch {
                        return (spec.key, .failure(error))
                    }
                }
            }
            var finishedDrafts = 0
            for await (key, result) in group {
                finishedDrafts += 1
                switch result {
                case .success(let text):
                    draftResults[key] = text
                    let names = draftResults.keys.sorted().joined(separator: "、")
                    await progress(0.78 + 0.14 * Double(finishedDrafts) / 3.0, "文书起草进度：\(finishedDrafts)/3 份已完成（\(names)）…")
                case .failure(let error):
                    draftErrors.append("\(key)：\(error.localizedDescription)")
                    await progress(0.78 + 0.14 * Double(finishedDrafts) / 3.0, "文书起草进度：\(finishedDrafts)/3 份已返回，其中 \(key) 失败…")
                }
            }
        }

        try Task.checkCancellation()
        await progress(0.95, "正在整理阅卷分析、质证意见与法庭辩论意见…")
        guard let defense = draftResults["defense"],
              let evidence = draftResults["evidence"],
              let debate = draftResults["debate"] else {
            throw Failure(message: "文书起草失败：\(draftErrors.joined(separator: "；"))")
        }

        var parts: [String] = []
        if !failures.isEmpty || !draftErrors.isEmpty {
            let notes = (failures + draftErrors).joined(separator: "；")
            parts.append("> 说明：本次部分子任务未完成，已在下方标注未覆盖范围。\(notes)")
        }
        parts.append("# 一、阅卷分析汇总\n\n\(aggregated)")
        parts.append("# 二、\(defenseTitle)\n\n\(defense)")
        parts.append("# 三、证据质证意见\n\n\(evidence)")
        parts.append("# 四、法庭辩论意见\n\n\(debate)")
        await progress(1.0, "深度阅卷完成，正在输出结果…")
        return parts.joined(separator: "\n\n---\n\n")
    }
}


// MARK: - 从工作目录调取（按文件 / 按目录）

private enum WorkDirPickMode: String, CaseIterable, Identifiable {
    case files = "按文件"
    case directories = "按目录"

    var id: String { rawValue }
}

private struct WorkDirPickFile: Identifiable, Hashable {
    let url: URL
    let relativePath: String
    let size: Int64
    let modifiedAt: Date

    var id: String { url.standardizedFileURL.path }
    var name: String { url.lastPathComponent }
    var folder: String { (relativePath as NSString).deletingLastPathComponent }
}

private struct WorkDirPickDirectory: Identifiable, Hashable {
    let url: URL
    let relativePath: String
    let count: Int

    var id: String { url.standardizedFileURL.path }
    var title: String { relativePath.isEmpty ? "工作文档（全部）" : relativePath }
    var name: String { (relativePath as NSString).lastPathComponent }
}

private struct WorkDirectoryEvidencePicker: View {
    @Environment(\.dismiss) private var dismiss
    let existingPaths: Set<String>
    let onPick: ([URL]) -> Void

    @State private var mode: WorkDirPickMode = .files
    @State private var allFiles: [WorkDirPickFile] = []
    @State private var directories: [WorkDirPickDirectory] = []
    @State private var selectedFiles = Set<String>()
    @State private var selectedDirectories = Set<String>()
    @State private var currentDirectoryPath = ""
    @State private var query = ""
    @State private var loaded = false

    private static let supportedExtensions: Set<String> = [
        "pdf", "doc", "docx", "docm", "rtf", "rtfd", "txt", "text", "md", "markdown", "wps",
        "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"
    ]

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()

    private var filteredFiles: [WorkDirPickFile] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return allFiles.filter { file in
            q.isEmpty || file.name.lowercased().contains(q) || file.relativePath.lowercased().contains(q)
        }
    }

    private var currentDirectory: WorkDirPickDirectory? {
        directories.first { $0.id == currentDirectoryPath }
            ?? directories.first { $0.relativePath.isEmpty }
    }

    private var childDirectories: [WorkDirPickDirectory] {
        guard let current = currentDirectory else { return [] }
        let parentPath = current.id
        return directories
            .filter { dir in
                guard dir.id != parentPath else { return false }
                return dir.url.deletingLastPathComponent().standardizedFileURL.path == parentPath
            }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    private var visibleDirectories: [WorkDirPickDirectory] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            return directories.filter { $0.title.lowercased().contains(q) }
        }
        return childDirectories
    }

    private var allVisibleDirectoriesSelected: Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let targets: [WorkDirPickDirectory]
        if q.isEmpty, let current = currentDirectory {
            targets = [current] + visibleDirectories
        } else {
            targets = visibleDirectories
        }
        return !targets.isEmpty && targets.allSatisfy { selectedDirectories.contains($0.id) }
    }

    private var selectedURLs: [URL] {
        if mode == .files {
            return allFiles
                .filter { selectedFiles.contains($0.id) && !existingPaths.contains($0.id) }
                .map(\.url)
        }
        let chosen = directories.filter { selectedDirectories.contains($0.id) }
        var seen = Set<String>()
        var result: [URL] = []
        for directory in chosen {
            let prefix = directory.url.standardizedFileURL.path + "/"
            for file in allFiles where file.url.standardizedFileURL.path.hasPrefix(prefix) {
                guard !existingPaths.contains(file.id), seen.insert(file.id).inserted else { continue }
                result.append(file.url)
            }
        }
        return result
    }

    private var selectedCount: Int { selectedURLs.count }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)
            VStack(alignment: .leading, spacing: 12) {
                filterBar
                if loaded && mode == .directories && currentDirectory != nil {
                    directoryNavigation
                    currentDirectoryRow
                }
                if !loaded {
                    ProgressView("正在读取工作目录…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if mode == .files && filteredFiles.isEmpty {
                    EmptyHint(
                        symbol: "folder",
                        title: "工作目录里没有可阅卷文件",
                        detail: "请先在「工作文档」页面点击「导入文件」，或切到「按目录」查看已有目录。"
                    )
                    .panel(padding: 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if mode == .directories && currentDirectory == nil {
                    EmptyHint(
                        symbol: "folder",
                        title: "没有包含可阅卷文档的目录",
                        detail: "请先在工作文档页导入文件或整个文件夹。"
                    )
                    .panel(padding: 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 7) {
                            if mode == .files {
                                ForEach(filteredFiles) { file in
                                    fileRow(file)
                                }
                            } else if visibleDirectories.isEmpty {
                                Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                     ? "当前目录下没有更多子目录，可点击上方「选择当前目录」整目录调取"
                                     : "没有匹配的目录")
                                    .scaledFont(size: 11)
                                    .foregroundStyle(Theme.muted)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 22)
                            } else {
                                ForEach(visibleDirectories) { dir in
                                    directoryRow(dir)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(Theme.border)
            footer
        }
        .frame(width: 760, height: 640)
        .background(Theme.bg)
        .onAppear {
            if !loaded { reload() }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accent.opacity(0.13))
                Image(systemName: "folder.fill")
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text("从工作目录调取")
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("工作文件较多时，可按文件勾选，或按目录整批调取；已加入阅卷的文件不会重复添加")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            Button("刷新") { reload() }
                .buttonStyle(GhostButtonStyle())
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var filterBar: some View {
        HStack(spacing: 10) {
            Picker("", selection: $mode) {
                ForEach(WorkDirPickMode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 160)

            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.muted)
                TextField(mode == .files ? "搜索文件名或文件夹…" : "搜索目录名…", text: $query)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.text)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .scaledFont(size: 11)
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))

            Text(mode == .files ? "\(filteredFiles.count) 份文件" : "\(visibleDirectories.count) 个子目录")
                .scaledMono(9.5)
                .foregroundStyle(Theme.muted)
                .fixedSize()
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Button(mode == .files
                   ? (filteredFiles.allSatisfy { existingPaths.contains($0.id) || selectedFiles.contains($0.id) } ? "取消全选" : "全选文件")
                   : (allVisibleDirectoriesSelected ? "取消全选" : "全选目录")) {
                toggleSelectAll()
            }
            .buttonStyle(GhostButtonStyle())

            if !selectedFiles.isEmpty || !selectedDirectories.isEmpty {
                Button("清空选择") {
                    selectedFiles.removeAll()
                    selectedDirectories.removeAll()
                }
                .buttonStyle(GhostButtonStyle())
            }
            Spacer()
            Text("已选 \(selectedCount) 份文档")
                .scaledMono(10)
                .foregroundStyle(selectedCount > 0 ? Theme.accent : Theme.muted)
            Button("取消") { dismiss() }
                .buttonStyle(GhostButtonStyle())
            Button("调取所选") {
                let urls = selectedURLs
                guard !urls.isEmpty else { return }
                onPick(urls)
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(selectedCount == 0)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func fileRow(_ file: WorkDirPickFile) -> some View {
        let alreadyAdded = existingPaths.contains(file.id)
        let selected = selectedFiles.contains(file.id)
        return Button {
            guard !alreadyAdded else { return }
            if selected { selectedFiles.remove(file.id) } else { selectedFiles.insert(file.id) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(alreadyAdded ? Theme.muted.opacity(0.5) : (selected ? Theme.accent : Theme.muted))
                Image(systemName: fileIcon(file.name))
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .scaledFont(size: 11.5, weight: .medium)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    HStack(spacing: 7) {
                        if !file.folder.isEmpty {
                            Text(file.folder)
                                .scaledMono(8.5)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Text(ByteCountFormatter.string(fromByteCount: file.size, countStyle: .file))
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                        Text(Self.dateFormatter.string(from: file.modifiedAt))
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 8)
                if alreadyAdded {
                    Text("已在阅卷列表")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Theme.accent.opacity(0.10) : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(selected ? Theme.accent.opacity(0.45) : Theme.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(alreadyAdded)
    }

    private var directoryNavigation: some View {
        let rootPath = WorkDocumentsFolder.root.standardizedFileURL.path
        let atRoot = currentDirectoryPath == rootPath
        return HStack(spacing: 8) {
            Button {
                guard let current = currentDirectory else { return }
                let parent = current.url.deletingLastPathComponent().standardizedFileURL.path
                if parent.hasPrefix(rootPath) {
                    currentDirectoryPath = parent
                    query = ""
                }
            } label: {
                Label("上一级", systemImage: "chevron.left")
                    .scaledFont(size: 10.5, weight: .medium)
            }
            .buttonStyle(GhostButtonStyle())
            .disabled(atRoot)

            Image(systemName: "folder.fill")
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.amber)
            Text("当前目录：\(currentDirectory?.title ?? "工作文档（全部）")")
                .scaledFont(size: 11, weight: .medium)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("正在搜索全部目录")
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private var currentDirectoryRow: some View {
        Group {
            if let current = currentDirectory {
                let selected = selectedDirectories.contains(current.id)
                HStack(spacing: 10) {
                    Button {
                        if selected { selectedDirectories.remove(current.id) } else { selectedDirectories.insert(current.id) }
                    } label: {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .scaledFont(size: 13, weight: .semibold)
                            .foregroundStyle(selected ? Theme.accent : Theme.muted)
                    }
                    .buttonStyle(.plain)
                    Image(systemName: "folder.fill.badge.plus")
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundStyle(Theme.accent)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("选择当前目录：\(current.relativePath.isEmpty ? "工作文档（全部）" : current.relativePath)")
                            .scaledFont(size: 11.5, weight: .medium)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("包含当前目录及全部子目录共 \(current.count) 份可阅卷文档，整目录调取并自动去重")
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 8)
                    Button(selected ? "已选择" : "选择当前目录") {
                        if selected { selectedDirectories.remove(current.id) } else { selectedDirectories.insert(current.id) }
                    }
                    .buttonStyle(GhostButtonStyle())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(selected ? Theme.accent.opacity(0.10) : Theme.panel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(selected ? Theme.accent.opacity(0.45) : Theme.border, lineWidth: 1)
                )
            }
        }
    }

    private func directoryRow(_ dir: WorkDirPickDirectory) -> some View {
        let selected = selectedDirectories.contains(dir.id)
        return HStack(spacing: 8) {
            Button {
                if selected { selectedDirectories.remove(dir.id) } else { selectedDirectories.insert(dir.id) }
            } label: {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(selected ? Theme.accent : Theme.muted)
                    .frame(width: 20, height: 26)
            }
            .buttonStyle(.plain)
            .help(selected ? "取消选择此目录" : "选择此目录整批调取")

            Button {
                currentDirectoryPath = dir.id
                query = ""
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "folder.fill")
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundStyle(Theme.amber)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? dir.name : dir.title)
                            .scaledFont(size: 11.5, weight: .medium)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text("包含 \(dir.count) 份可阅卷文档 · 点击进入子目录")
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .scaledFont(size: 9.5, weight: .semibold)
                        .foregroundStyle(Theme.muted)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Theme.accent.opacity(0.08) : Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(selected ? Theme.accent.opacity(0.40) : Theme.border, lineWidth: 1)
        )
    }

    private func toggleSelectAll() {
        if mode == .files {
            let selectable = filteredFiles.filter { !existingPaths.contains($0.id) }
            let allSelected = !selectable.isEmpty && selectable.allSatisfy { selectedFiles.contains($0.id) }
            if allSelected {
                selectable.forEach { selectedFiles.remove($0.id) }
            } else {
                selectable.forEach { selectedFiles.insert($0.id) }
            }
        } else {
            let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let targets: [WorkDirPickDirectory]
            if q.isEmpty, let current = currentDirectory {
                targets = [current] + visibleDirectories
            } else {
                targets = visibleDirectories
            }
            if allVisibleDirectoriesSelected {
                targets.forEach { selectedDirectories.remove($0.id) }
            } else {
                targets.forEach { selectedDirectories.insert($0.id) }
            }
        }
    }

    private func fileIcon(_ name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "pdf": return "doc.richtext.fill"
        case "doc", "docx", "docm", "rtf", "rtfd", "wps", "txt", "text", "md", "markdown": return "doc.text.fill"
        case "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp": return "photo.fill"
        default: return "doc.plaintext.fill"
        }
    }

    private func reload() {
        loaded = false
        WorkDocumentsFolder.prepare()
        let root = WorkDocumentsFolder.root
        let rootPath = root.standardizedFileURL.path
        let manager = FileManager.default
        var files: [WorkDirPickFile] = []
        var visited = Set<String>()

        func walk(_ directory: URL) {
            let key = directory.resolvingSymlinksInPath().standardizedFileURL.path
            guard visited.insert(key).inserted else { return }
            guard let entries = try? manager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .contentModificationDateKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) else { return }
            for entry in entries {
                let name = entry.lastPathComponent
                if name == "工作文档的历史记录" || name == "视频" || name.hasPrefix("~$") || name.hasPrefix(".") { continue }
                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .contentModificationDateKey, .fileSizeKey])
                if values?.isDirectory == true {
                    if ["pages", "key", "numbers", "rtfd"].contains(entry.pathExtension.lowercased()) { continue }
                    walk(entry)
                } else if values?.isRegularFile == true,
                          Self.supportedExtensions.contains(entry.pathExtension.lowercased()) {
                    let path = entry.standardizedFileURL.path
                    guard path.hasPrefix(rootPath + "/") else { continue }
                    let relative = String(path.dropFirst(rootPath.count + 1))
                    files.append(WorkDirPickFile(
                        url: entry,
                        relativePath: relative,
                        size: Int64(values?.fileSize ?? 0),
                        modifiedAt: values?.contentModificationDate ?? Date()
                    ))
                }
            }
        }
        walk(root)
        files.sort { lhs, rhs in
            if lhs.modifiedAt != rhs.modifiedAt { return lhs.modifiedAt > rhs.modifiedAt }
            return lhs.relativePath.localizedCompare(rhs.relativePath) == .orderedAscending
        }

        // 生成“按目录”列表：根目录以及所有包含可阅卷文件的目录。
        var dirURLs = Set<URL>([root])
        for file in files {
            var dir = file.url.deletingLastPathComponent()
            while dir.standardizedFileURL.path.hasPrefix(rootPath) {
                dirURLs.insert(dir)
                if dir.standardizedFileURL.path == rootPath { break }
                let parent = dir.deletingLastPathComponent()
                if parent.path == dir.path { break }
                dir = parent
            }
        }
        let dirs: [WorkDirPickDirectory] = dirURLs.compactMap { dir in
            let dirPath = dir.standardizedFileURL.path
            let prefix = dirPath == rootPath ? rootPath + "/" : dirPath + "/"
            let count = files.filter { file in
                dirPath == rootPath ? file.url.standardizedFileURL.path.hasPrefix(prefix) : file.url.standardizedFileURL.path.hasPrefix(prefix)
            }.count
            guard count > 0 else { return nil }
            let relative = dirPath == rootPath ? "" : String(dirPath.dropFirst(rootPath.count + 1))
            return WorkDirPickDirectory(url: dir, relativePath: relative, count: count)
        }.sorted { lhs, rhs in
            if lhs.relativePath.isEmpty != rhs.relativePath.isEmpty { return lhs.relativePath.isEmpty }
            return lhs.relativePath.localizedCompare(rhs.relativePath) == .orderedAscending
        }

        allFiles = files
        directories = dirs
        if currentDirectoryPath.isEmpty || !dirs.contains(where: { $0.id == currentDirectoryPath }) {
            currentDirectoryPath = rootPath
        }
        selectedFiles = selectedFiles.intersection(Set(files.map(\.id)))
        selectedDirectories = selectedDirectories.intersection(Set(dirs.map(\.id)))
        loaded = true
    }
}

struct EvidenceReadingView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.fontScale) private var fontScale
    @State private var caseType: EvidenceCaseType = .civil
    @State private var selectedMaterials: Set<EvidenceMaterial> = [.checklist]
    @State private var files: [EvidenceReadingFile] = []
    @State private var caseFacts = ""
    @State private var pdfPassword = ""
    @State private var passwordRetryTask: Task<Void, Never>?
    @State private var showPasswordPrompt = false
    @State private var passwordPromptInput = ""
    @State private var passwordPromptFileNames: [String] = []
    @State private var passwordPromptError: String?
    @State private var passwordPromptCancelled = false
    @State private var isDropTargeted = false
    @State private var generating = false
    @State private var deepStatus = ""
    @State private var deepProgress: Double = 0
    @State private var recognizedTaskTitles: [String] = []
    @State private var showCancelLoadingConfirm = false
    @State private var loadTasks: [UUID: Task<Void, Never>] = [:]
    @State private var loadTokens: [UUID: EvidenceLoadToken] = [:]
    @State private var loadQueueTask: Task<Void, Never>?
    @State private var loadRunID = UUID()
    @State private var activeLoadFileID: UUID?
    @State private var activeLoadStage = ""
    @State private var activeLoadProgress: Double = 0
    @State private var reviewTask: Task<Void, Never>?
    @State private var reviewRunID = UUID()
    @State private var selectedFileIDs: Set<UUID> = []
    @State private var showWorkDirectoryPicker = false
    @State private var followUpQuestion = ""
    @State private var selectedEvidenceSkills: [EvidenceSkillRef] = []
    @State private var showEvidenceSkillPicker = false
    @State private var autoMatchSkills = UserDefaults.standard.bool(forKey: "openlawyer.evidence_auto_match_skills")
    @State private var privacyRedaction = (UserDefaults.standard.object(forKey: "openlawyer.evidence_privacy_redaction") as? Bool) ?? false
    @State private var showProcessPopup = false
    @State private var showDocumentDrafting = false
    @State private var ledgerSheetRecord: EvidenceReviewRecord?
    @State private var errorMessage = ""

    private let maxFileSize: Int64 = 1_500_000_000
    private let passwordPatterns: [String] = [
        #"(?:PDF\s*)?(?:解密|打开|文件)?密码\s*(?:是|为|[:：=])?\s*[「“\"'‘]([^」”\"'’\n]{1,64})[」”\"'’]"#,
        #"(?:PDF\s*)?(?:解密|打开|文件)?密码\s*(?:是|为|[:：=])\s*([A-Za-z0-9!@#$%^&*._\-]{1,64})"#,
        #"(?:PDF\s*)?(?:解密|打开|文件)?密码\s*([A-Za-z0-9!@#$%^&*._\-]{4,64})"#
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            headline

            VStack(alignment: .leading, spacing: 10) {
                stepLabel("STEP1", "案件类型")
                HStack(spacing: 12) {
                    ForEach(EvidenceCaseType.allCases) { type in
                        caseTypeCard(type)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                stepLabel("STEP2", "所需材料")
                HStack(spacing: 12) {
                    ForEach(EvidenceMaterial.allCases) { material in
                        materialCard(material)
                    }
                    Spacer(minLength: 0)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                stepLabel("STEP3", "添加文件并输入案情")
                VStack(alignment: .leading, spacing: 12) {
                    uploadArea
                    HStack(spacing: 8) {
                        Button {
                            showWorkDirectoryPicker = true
                        } label: {
                            Label("从工作目录调取", systemImage: "folder.fill")
                                .scaledFont(size: 11, weight: .medium)
                        }
                        .buttonStyle(GhostButtonStyle())
                        .help("打开工作目录文件列表：支持按文件勾选或按目录整批调取")

                        Button {
                            pickFiles()
                        } label: {
                            Label("选择文件/文件夹", systemImage: "folder.badge.plus")
                                .scaledFont(size: 11, weight: .medium)
                        }
                        .buttonStyle(GhostButtonStyle())
                        .help("通过 Finder 文件选择器选择文件或整个卷宗文件夹")

                        Text("两种方式：直接抓工作目录已导入文档，或用 Finder 选择文件/文件夹；案情中写“解压密码是XXXX”即可自动解锁")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                        Spacer(minLength: 0)
                    }
                    passwordField
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 8) {
                            Button {
                                showEvidenceSkillPicker = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "puzzlepiece.extension.fill")
                                        .scaledFont(size: 11, weight: .semibold)
                                        .foregroundStyle(Theme.purple)
                                    Text(selectedEvidenceSkills.isEmpty ? "调取知识技能" : "调取知识技能（已选 \(selectedEvidenceSkills.count)）")
                                        .scaledFont(size: 11, weight: .medium)
                                }
                            }
                            .buttonStyle(GhostButtonStyle())
                            .help("从知识库技能、专家或我的技能中选择本次阅卷分析要遵循的规范，可多选")
                            Toggle("自动匹配技能", isOn: Binding(
                                get: { autoMatchSkills },
                                set: { setAutoMatchSkills($0) }
                            ))
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .scaledFont(size: 10.5, weight: .medium)
                            .help("开启后根据案件类型、案情和证据文件名自动匹配知识库技能/专家，可随时关闭或手动调整")
                            if selectedEvidenceSkills.isEmpty {
                                Text(autoMatchSkills ? "将根据案情自动匹配技能/专家规范" : "可选：点击弹窗选择技能/专家规范，本次阅卷分析将按所选技能执行")
                                    .scaledFont(size: 9.5)
                                    .foregroundStyle(Theme.muted)
                            }
                            Spacer(minLength: 0)
                        }
                        if !selectedEvidenceSkills.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(selectedEvidenceSkills) { item in
                                        HStack(spacing: 5) {
                                            Image(systemName: item.kind == "expert" ? "person.crop.rectangle.stack.fill" : "puzzlepiece.extension.fill")
                                                .scaledFont(size: 9)
                                                .foregroundStyle(Theme.purple)
                                            Text(item.name)
                                                .scaledFont(size: 10.5, weight: .medium)
                                                .foregroundStyle(Theme.text)
                                                .lineLimit(1)
                                            if item.autoMatched == true {
                                                Text("自动")
                                                    .scaledMono(7.5)
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 1)
                                                    .background(Capsule().fill(Theme.purple.opacity(0.18)))
                                                    .foregroundStyle(Theme.purple)
                                            }
                                            Button {
                                                selectedEvidenceSkills.removeAll { $0.id == item.id }
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .scaledFont(size: 9.5)
                                                    .foregroundStyle(Theme.muted)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.purple.opacity(0.1)))
                                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.purple.opacity(0.25), lineWidth: 1))
                                    }
                                }
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        Toggle("本地脱敏后再送模型", isOn: $privacyRedaction)
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .scaledFont(size: 10.5, weight: .medium)
                            .help("开启后先在本机把机构名、证件号、手机号、银行卡号、邮箱及律师/律所名称替换为代号，模型只收到代号与统计；报告保存到本机前自动还原真实名称。")
                            .onChange(of: privacyRedaction) { _, newValue in
                                UserDefaults.standard.set(newValue, forKey: "openlawyer.evidence_privacy_redaction")
                            }
                        Text(privacyRedaction ? "隐私门禁：已开启，模型只看到代号，映射仅保存在本机" : "隐私门禁：未开启，解析文本将按原文发送给所配置的模型")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(privacyRedaction ? Theme.green : Theme.amber)
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .scaledFont(size: 10.5, weight: .semibold)
                            .foregroundStyle(Theme.teal)
                        Text("处理方式：证据文件与图片仅在本机本地 OCR/解析，只接入你在设置中配置的模型接口，不提供其他云端选项。")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.secondary)
                        Spacer(minLength: 0)
                    }
                    if !files.isEmpty {
                        VStack(spacing: 6) {
                            fileSelectionBar
                            ForEach(files) { file in
                                fileRow(file)
                            }
                        }
                    }
                    ZStack(alignment: .topLeading) {
                        if caseFacts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text("请描述完整案情信息（包括：当事人、时间经过、主要事实）；如有加密 PDF，可直接写“密码是XXXX”，系统会自动解锁并阅卷～")
                                .scaledFont(size: 12)
                                .foregroundStyle(Theme.muted)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 12)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $caseFacts)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Theme.text)
                            .scrollContentBackground(.hidden)
                            .background(Color.clear)
                            .frame(minHeight: 110, maxHeight: 190)
                            .padding(4)
                    }
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.bg))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
                }
                .panel(padding: 16)
            }

            if generating, deepProgress > 0 || !deepStatus.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.accent)
                        Text("深度阅卷进度")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text("\(Int((deepProgress * 100).rounded()))%")
                            .scaledMono(10)
                            .foregroundStyle(Theme.accent)
                    }
                    ProgressView(value: min(1, max(0, deepProgress)))
                        .tint(Theme.accent)
                    if !deepStatus.isEmpty {
                        Text(deepStatus)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .panel(padding: 12)
            }

            HStack(spacing: 12) {
                Button {
                    generate()
                } label: {
                    HStack(spacing: 7) {
                        if generating {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "sparkles")
                        }
                        Text(generating ? (deepStatus.isEmpty ? "正在阅卷分析…" : "深度阅卷中…") : "开始阅卷")
                            .scaledFont(size: 13, weight: .semibold)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(generating || files.isEmpty || !hasReadableFile || !pendingLoadFiles.isEmpty)

                if shouldShowCancelReview {
                    Button {
                        showCancelLoadingConfirm = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "xmark.circle.fill")
                                .scaledFont(size: 11, weight: .semibold)
                            Text("取消阅卷")
                                .scaledFont(size: 12, weight: .semibold)
                        }
                    }
                    .buttonStyle(DangerButtonStyle())
                    .help("取消本次大量证据内容的解析/OCR 加载或正在进行的阅卷分析")
                }

                if generating, !deepStatus.isEmpty, deepProgress <= 0 {
                    Text(deepStatus)
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.accent)
                        .lineLimit(2)
                }

                if let review = app.evidenceReview, !review.result.isEmpty {
                    Button {
                        EvidenceReviewWindowPresenter.shared.open(app: app)
                    } label: {
                        Label("打开阅卷分析窗口", systemImage: "doc.text.magnifyingglass")
                    }
                    .buttonStyle(GhostButtonStyle())
                    .help("在独立窗口中查看阅卷分析汇总、追问并更新内容")
                }
                Spacer()
                Text("本地解析证据文件，不上传原文件；仅将解析文本用于当前阅卷分析")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
            }

            if !errorMessage.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.amber)
                    Text(errorMessage)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(Theme.secondary)
                        .lineSpacing(3)
                    Spacer()
                }
                .panel(padding: 12)
            }

            if let review = app.evidenceReview, !review.result.isEmpty {
                reviewResultCard(review)
            }
        }
        .onAppear {
            if let seed = app.evidenceSeedRequest {
                app.evidenceSeedRequest = nil
                if caseFacts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    caseFacts = seed
                }
                if seed.contains("时间轴") || seed.contains("可视化") {
                    selectedMaterials.insert(.timeline)
                }
                if let found = detectedPassword(from: caseFacts) {
                    pdfPassword = found
                }
            }
        }
        .onChange(of: caseFacts) { _, newValue in
            if let found = detectedPassword(from: newValue), found != pdfPassword {
                pdfPassword = found
            }
        }
        .onChange(of: caseType) { _, _ in
            recomputeAutoMatchedSkills()
        }
        .onChange(of: pdfPassword) { _, newValue in
            let password = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            passwordRetryTask?.cancel()
            guard !password.isEmpty,
                  files.contains(where: { $0.status.needsPasswordRetry }) else { return }
            passwordRetryTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard !Task.isCancelled else { return }
                await retryLockedFiles(with: password)
            }
        }
        .sheet(isPresented: $showEvidenceSkillPicker) {
            EvidenceSkillPickerSheet(selected: $selectedEvidenceSkills)
                .environmentObject(app)
        }
        .sheet(isPresented: $showProcessPopup) {
            EvidenceProcessPopup(
                files: $files,
                activeLoadFileID: $activeLoadFileID,
                activeLoadStage: $activeLoadStage,
                activeLoadProgress: $activeLoadProgress,
                generating: $generating,
                deepProgress: $deepProgress,
                deepStatus: $deepStatus,
                recognizedTaskTitles: recognizedTaskTitles,
                cancelAction: { cancelContentLoading() }
            )
            .environmentObject(app)
            .interactiveDismissDisabled(true)
        }
        .sheet(isPresented: $showDocumentDrafting) {
            if let review = app.evidenceReview {
                DocumentDraftingSheet(reviewRecord: review)
                    .environmentObject(app)
            }
        }
        .sheet(item: $ledgerSheetRecord) { review in
            EvidenceLedgerSheetView(record: review)
                .environmentObject(app)
        }
        .sheet(isPresented: $showWorkDirectoryPicker) {
            WorkDirectoryEvidencePicker(
                existingPaths: Set(files.map { $0.url.standardizedFileURL.path })
            ) { urls in
                let existing = Set(files.map { $0.url.standardizedFileURL.path })
                let newURLs = urls.filter { !existing.contains($0.standardizedFileURL.path) }
                guard !newURLs.isEmpty else {
                    app.showToast("所选文档已经在阅卷列表中")
                    return
                }
                addFiles(newURLs)
                app.showToast("已从工作目录调取 \(newURLs.count) 份文档")
            }
        }
        .alert(passwordPromptError == nil ? "需要 PDF 解密密码" : "PDF 密码不正确", isPresented: $showPasswordPrompt) {
            TextField("请输入 PDF 解密密码", text: $passwordPromptInput)
            Button("解锁") { unlockFromPrompt() }
            Button("取消", role: .cancel) {
                passwordPromptCancelled = true
                passwordPromptInput = ""
            }
        } message: {
            Text(passwordPromptMessage)
        }
        .alert("取消阅卷", isPresented: $showCancelLoadingConfirm) {
            Button("继续加载", role: .cancel) {}
            Button("确认取消", role: .destructive) {
                cancelContentLoading()
            }
        } message: {
            Text(cancelReviewPromptMessage)
        }
    }

    private var pendingLoadFiles: [EvidenceReadingFile] {
        files.filter { file in
            switch file.status {
            case .queued, .reading: return true
            default: return false
            }
        }
    }

    private var readingFiles: [EvidenceReadingFile] {
        files.filter { file in
            if case .reading = file.status { return true }
            return false
        }
    }

    private var cancelReviewPromptMessage: String {
        let loadingCount = pendingLoadFiles.count
        if generating && loadingCount > 0 {
            return "当前正在阅卷分析，且还有 \(loadingCount) 个文件正在本地解析/OCR。确认取消本次阅卷及内容加载？已读取完成的文件会保留。"
        }
        if generating {
            return "当前正在阅卷分析，确认取消本次阅卷？已读取完成的文件会保留。"
        }
        return "当前有 \(loadingCount) 个文件正在本地解析/OCR，确认取消本次阅卷内容加载？已读取完成的文件会保留。"
    }

    /// 默认空闲时不显示；只要有一个文件正在排队/解析/OCR，或正在阅卷分析，就可以取消。
    private var shouldShowCancelReview: Bool {
        !pendingLoadFiles.isEmpty || generating
    }

    private func cancelContentLoading() {
        let wasGenerating = generating
        let hadLoading = !pendingLoadFiles.isEmpty
        showProcessPopup = false
        // 取消正在进行的阅卷模型分析。
        reviewRunID = UUID()
        reviewTask?.cancel()
        reviewTask = nil
        if wasGenerating {
            generating = false
            deepStatus = ""
            deepProgress = 0
        }
        // 取消所有文件解析/OCR 队列任务、当前任务与加密重试任务。
        loadQueueTask?.cancel()
        loadQueueTask = nil
        loadRunID = UUID()
        activeLoadFileID = nil
        activeLoadStage = ""
        activeLoadProgress = 0
        for token in loadTokens.values { token.cancel() }
        for task in loadTasks.values { task.cancel() }
        loadTasks.removeAll()
        loadTokens.removeAll()
        passwordRetryTask?.cancel()
        passwordPromptCancelled = true
        showPasswordPrompt = false
        passwordPromptInput = ""
        // 仅移除尚未解析完成的文件；已经读取完成的证据内容保留，方便直接继续阅卷。
        files.removeAll { file in
            switch file.status {
            case .queued, .reading: return true
            default: return false
            }
        }
        selectedFileIDs.formIntersection(Set(files.map(\.id)))
        switch (wasGenerating, hadLoading) {
        case (true, true):
            errorMessage = "已取消本次阅卷及内容加载，已读取完成的文件已保留。"
            app.showToast("已取消本次阅卷")
        case (true, false):
            errorMessage = "已取消本次阅卷。"
            app.showToast("已取消本次阅卷")
        case (false, true):
            errorMessage = "已取消本次阅卷内容加载，已读取完成的文件已保留。"
            app.showToast("已取消本次阅卷内容加载")
        case (false, false):
            errorMessage = ""
        }
    }

    private var hasReadableFile: Bool {
        files.contains { file in
            if case .ready = file.status { return true }
            return false
        }
    }

    private var headline: some View {
        VStack(spacing: 6) {
            Text("整理证据材料、梳理案件事实、辅助案件分析")
                .scaledFont(size: 22, weight: .bold)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text("支持加密 PDF 自动解锁、扫描件 OCR、工作目录直接调取、16 子 Agent 深度阅卷，并可选择文书模板直接起草文书")
                .scaledFont(size: 11)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
        .padding(.bottom, 2)
    }

    private func stepLabel(_ step: String, _ title: String) -> some View {
        HStack(spacing: 9) {
            Text(step)
                .scaledMono(10)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.accent.opacity(0.14)))
            Text(title)
                .scaledFont(size: 13.5, weight: .semibold)
                .foregroundStyle(Theme.text)
        }
    }

    private func caseTypeCard(_ type: EvidenceCaseType) -> some View {
        let selected = caseType == type
        return Button {
            if type.available { caseType = type }
        } label: {
            ZStack(alignment: .topTrailing) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: type.symbol)
                        .scaledFont(size: 17, weight: .medium)
                        .foregroundStyle(type.tint.opacity(type.available ? 1 : 0.55))
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(type.title)
                            .scaledFont(size: 13, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text(type.subtitle)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: max(88, 88 * fontScale * 0.95))
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? Theme.amber.opacity(0.08) : Theme.panel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(selected ? Theme.amber : Theme.border, lineWidth: selected ? 1.5 : 1)
                )
                .opacity(1)

                if selected {
                    Image(systemName: "checkmark")
                        .scaledFont(size: 9, weight: .bold)
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 20, height: 20)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.amber))
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func materialCard(_ material: EvidenceMaterial) -> some View {
        let selected = selectedMaterials.contains(material)
        return Button {
            if selected {
                if selectedMaterials.count > 1 {
                    selectedMaterials.remove(material)
                }
            } else {
                selectedMaterials.insert(material)
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: material.symbol)
                        .scaledFont(size: 16, weight: .medium)
                        .foregroundStyle(material.tint)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(material.title)
                            .scaledFont(size: 13, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text(material.subtitle)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: max(82, 82 * fontScale * 0.95))
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? Theme.amber.opacity(0.08) : Theme.panel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(selected ? Theme.amber : Theme.border, lineWidth: selected ? 1.5 : 1)
                )
                if selected {
                    Image(systemName: "checkmark")
                        .scaledFont(size: 9, weight: .bold)
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 20, height: 20)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.amber))
                        .padding(8)
                }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 360)
    }

    private var passwordField: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
                .scaledFont(size: 11, weight: .semibold)
                .foregroundStyle(Theme.amber)
            Text("PDF 密码")
                .scaledFont(size: 11, weight: .medium)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: true, vertical: false)
            TextField("有加密 PDF 可填这里，也可直接在案情里写“密码是XXXX”", text: $pdfPassword)
                .textFieldStyle(.plain)
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.text)
            if !pdfPassword.isEmpty {
                Button {
                    pdfPassword = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(size: 12)
                        .foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
                .help("清除密码")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    private var uploadArea: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc.richtext.fill")
                    .scaledFont(size: 22)
                    .foregroundStyle(Theme.accent)
                Image(systemName: "doc.text.fill")
                    .scaledFont(size: 22)
                    .foregroundStyle(Theme.red)
                Image(systemName: "photo.fill")
                    .scaledFont(size: 22)
                    .foregroundStyle(Theme.accent)
            }
            Text("点击、拖拽到此处，上传证据文件或整个文件夹")
                .scaledFont(size: 13, weight: .medium)
                .foregroundStyle(Theme.text)
            Text("支持 PDF（加密 PDF 会自动弹窗提示输入密码，并支持扫描件 OCR）、Word、图片、TXT；可拖入文件或文件夹")
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isDropTargeted ? Theme.accent.opacity(0.08) : Theme.bg.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? Theme.accent : Theme.border,
                    style: StrokeStyle(lineWidth: 1, dash: [5, 4])
                )
        )
        .contentShape(Rectangle())
        .onTapGesture { pickFiles() }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isDropTargeted) { providers in
            handleDroppedProviders(providers)
        }
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) -> Bool {
        guard !providers.isEmpty else { return false }
        let group = DispatchGroup()
        var urls: [URL] = []
        for provider in providers {
            guard provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) else { continue }
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var resolved: URL?
                if let data = item as? Data {
                    if let string = String(data: data, encoding: .utf8), let url = URL(string: string) {
                        resolved = url
                    } else {
                        resolved = URL(dataRepresentation: data, relativeTo: nil)
                    }
                } else if let url = item as? URL {
                    resolved = url
                } else if let nsurl = item as? NSURL {
                    resolved = nsurl as URL
                } else if let string = item as? String {
                    resolved = URL(string: string)
                }
                DispatchQueue.main.async {
                    if let resolved { urls.append(resolved) }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            if !urls.isEmpty {
                addFiles(urls)
            }
        }
        return true
    }

    private var loadProgressCard: some View {
        let pending = pendingLoadFiles
        let total = max(1, files.count)
        let processed = max(0, files.count - pending.count)
        let currentIndex = activeLoadFileID == nil ? processed : min(total, processed + 1)
        let activeFraction = activeLoadFileID == nil ? 0 : min(0.99, max(0, activeLoadProgress))
        let overall = min(1, (Double(processed) + activeFraction) / Double(total))
        let activeFile = activeLoadFileID.flatMap { id in files.first { $0.id == id } }
        let collapsed = files.filter { file in
            if case .ready = file.status { return true }
            if case .failed = file.status { return true }
            return false
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                Text(activeFile == nil ? "正在准备读取证据文件" : "正在读取证据文件")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("第 \(currentIndex) / \(total) 个")
                    .scaledMono(9.5)
                    .foregroundStyle(Theme.accent)
                Spacer()
                Text("整体 \(Int((overall * 100).rounded()))% · 已完成 \(processed)/\(total) 个")
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }
            ProgressView(value: overall)
                .tint(Theme.accent)

            if let activeFile {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        Image(systemName: icon(for: activeFile.url))
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.accent)
                        Text(activeFile.name)
                            .scaledFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text(activeFile.sizeText)
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        ProgressView().controlSize(.mini)
                    }
                    Text(activeLoadStage.isEmpty ? "正在读取文件内容…" : activeLoadStage)
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                    ProgressView(value: min(1, max(0, activeLoadProgress)))
                        .tint(Theme.accent)
                        .controlSize(.mini)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.bg.opacity(0.75))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Theme.accent.opacity(0.3), lineWidth: 1)
                )
            }

            if !collapsed.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(collapsed.suffix(6)) { file in
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .scaledFont(size: 9)
                                    .foregroundStyle(Theme.green)
                                Text(file.name)
                                    .scaledFont(size: 9.5)
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(1)
                                if case .ready(let count, _) = file.status {
                                    Text("\(count) 字")
                                        .scaledMono(8)
                                        .foregroundStyle(Theme.muted)
                                } else {
                                    Text("未读取")
                                        .scaledMono(8)
                                        .foregroundStyle(Theme.amber)
                                }
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.panelAlt))
                        }
                    }
                }
                Text("已完成文件已折叠收起，将继续读取下一个文件")
                    .scaledFont(size: 9)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.panelAlt.opacity(0.65))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.accent.opacity(0.22), lineWidth: 1)
        )
    }

    private var fileSelectionBar: some View {
        HStack(spacing: 8) {
            let allSelected = !files.isEmpty && files.allSatisfy { selectedFileIDs.contains($0.id) }
            Button(allSelected ? "取消全选" : "全选") {
                if allSelected {
                    selectedFileIDs.removeAll()
                } else {
                    selectedFileIDs = Set(files.map(\.id))
                }
            }
            .buttonStyle(GhostButtonStyle())
            .help("选择列表中的全部文件，可批量取消或更换")

            if !selectedFileIDs.isEmpty {
                Text("已选 \(selectedFileIDs.count) 个")
                    .scaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(Theme.accent)
                Button("取消所选") {
                    removeFiles(selectedFileIDs)
                }
                .buttonStyle(GhostButtonStyle())
                .help("取消并移除选中的文件")
                Button("更换所选") {
                    replaceFiles(selectedFileIDs)
                }
                .buttonStyle(GhostButtonStyle())
                .help("移除选中的文件，并重新选择新文件替换")
            }
            Spacer(minLength: 0)
            Text(files.count > 1 ? "可勾选多个文件批量取消/更换；右键任意文件也可取消" : "右键任意文件可取消或更换")
                .scaledFont(size: 9.5)
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 2)
    }

    private func toggleFileSelection(_ id: UUID) {
        if selectedFileIDs.contains(id) {
            selectedFileIDs.remove(id)
        } else {
            selectedFileIDs.insert(id)
        }
    }

    private func removeFiles(_ ids: Set<UUID>, showToast: Bool = true) {
        guard !ids.isEmpty else { return }
        for id in ids {
            loadTokens[id]?.cancel()
            loadTasks[id]?.cancel()
            loadTokens.removeValue(forKey: id)
            loadTasks.removeValue(forKey: id)
            if activeLoadFileID == id {
                activeLoadFileID = nil
                activeLoadStage = ""
                activeLoadProgress = 0
            }
        }
        let names = files.filter { ids.contains($0.id) }.map(\.name)
        files.removeAll { ids.contains($0.id) }
        selectedFileIDs.subtract(ids)
        if files.isEmpty { errorMessage = "" }
        if showToast, !names.isEmpty {
            app.showToast(names.count == 1 ? "已取消文件：\(names[0])" : "已取消 \(names.count) 个文件")
        }
    }

    private func replaceFiles(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        removeFiles(ids, showToast: false)
        pickFiles()
    }

    private func fileRow(_ file: EvidenceReadingFile) -> some View {
        let selected = selectedFileIDs.contains(file.id)
        return HStack(spacing: 9) {
            Button {
                toggleFileSelection(file.id)
            } label: {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundStyle(selected ? Theme.accent : Theme.muted)
            }
            .buttonStyle(.plain)
            .help(selected ? "取消选择" : "选择此文件")

            Image(systemName: icon(for: file.url))
                .scaledFont(size: 12, weight: .medium)
                .foregroundStyle(Theme.accent)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(file.name)
                    .scaledFont(size: 11.5, weight: .medium)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                switch file.status {
                case .queued:
                    Text("排队等待读取（\(file.sizeText)）…")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                case .reading:
                    Text(readingStatusText(for: file))
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                case .ready(let count, let truncated):
                    Text(truncated ? "已读取 \(count) 字（文件超长，已处理前部分）· \(file.sizeText)" : "已读取 \(count) 字 · \(file.sizeText)")
                        .scaledMono(8.5)
                        .foregroundStyle(truncated ? Theme.amber : Theme.green)
                case .needsPassword:
                    Text("PDF 已加密，等待解锁：请在上方填写 PDF 密码，或直接在案情中写“密码是XXXX”")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.amber)
                        .lineLimit(2)
                case .wrongPassword:
                    Text("PDF 解密密码不正确，请修改密码后自动重试")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.red)
                        .lineLimit(2)
                case .failed(let message):
                    Text(message)
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.red)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 6)
            if case .reading = file.status {
                ProgressView().controlSize(.mini)
            } else if case .queued = file.status {
                Image(systemName: "clock")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }
            Button {
                removeFiles([file.id])
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .scaledFont(size: 13)
                    .foregroundStyle(Theme.muted)
            }
            .buttonStyle(.plain)
            .help("取消并移除文件")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Theme.accent.opacity(0.09) : Theme.panelAlt)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(selected ? Theme.accent.opacity(0.35) : Color.clear, lineWidth: 1)
        )
        .contextMenu {
            let contextIDs = selectedFileIDs.contains(file.id) ? selectedFileIDs : [file.id]
            if contextIDs.count > 1 {
                Button(role: .destructive) {
                    removeFiles(contextIDs)
                } label: {
                    Label("取消所选 \(contextIDs.count) 个文件", systemImage: "xmark.circle")
                }
                Button {
                    replaceFiles(contextIDs)
                } label: {
                    Label("更换所选 \(contextIDs.count) 个文件", systemImage: "arrow.triangle.2.circlepath")
                }
                Divider()
            }
            Button(role: .destructive) {
                removeFiles([file.id])
            } label: {
                Label("取消此文件", systemImage: "xmark.circle")
            }
            Button {
                replaceFiles([file.id])
            } label: {
                Label("更换此文件", systemImage: "arrow.triangle.2.circlepath")
            }
        }
    }

    private func readingStatusText(for file: EvidenceReadingFile) -> String {
        let ext = file.url.pathExtension.lowercased()
        if ext == "doc" || ext == "docx" {
            return "正在本地解析 Word 文档（\(file.sizeText)）…"
        }
        if ext == "pdf" {
            return "正在本地解析/OCR（\(file.sizeText)，大文件请稍候）…"
        }
        if ["png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"].contains(ext) {
            return "正在本地 OCR 识别图片（\(file.sizeText)）…"
        }
        return "正在本地解析（\(file.sizeText)）…"
    }

    private func icon(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf": return "doc.richtext.fill"
        case "doc", "docx": return "doc.text.fill"
        case "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp": return "photo.fill"
        default: return "doc.plaintext.fill"
        }
    }

    private func pickFiles(fromWorkDirectory: Bool = false) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = EvidenceFileReader.allowedTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = fromWorkDirectory ? "调入阅卷" : "打开"
        panel.message = fromWorkDirectory
            ? "从工作目录选择已导入的卷宗文件或整个文件夹"
            : "选择卷宗文件或整个文件夹（加密 PDF 密码可写在案情里，如“解压密码是83012515”）"
        if fromWorkDirectory {
            panel.directoryURL = WorkDocumentsFolder.prepare()
        }
        if panel.runModal() == .OK {
            addFiles(panel.urls)
        }
    }

    /// 直接抓取工作目录里已经导入（或导出）的文档，无需再次弹文件选择器。
    private func workDirectoryEvidenceURLs() -> [URL] {
        WorkDocumentsFolder.prepare()
        let docExtensions: Set<String> = [
            "pdf", "doc", "docx", "docm", "rtf", "rtfd", "txt", "text", "md", "markdown", "wps"
        ]
        let manager = FileManager.default
        var result: [URL] = []
        var visited = Set<String>()

        func walk(_ directory: URL) {
            let key = directory.resolvingSymlinksInPath().standardizedFileURL.path
            guard visited.insert(key).inserted else { return }
            guard let entries = try? manager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else { return }
            for entry in entries {
                let name = entry.lastPathComponent
                if name == "工作文档的历史记录" || name.hasPrefix("~$") || name.hasPrefix(".") { continue }
                let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
                if values?.isDirectory == true {
                    if ["视频", "交付物", "图片与素材"].contains(name) { continue }
                    walk(entry)
                } else if values?.isRegularFile == true,
                          docExtensions.contains(entry.pathExtension.lowercased()) {
                    result.append(entry)
                }
            }
        }
        walk(WorkDocumentsFolder.root)
        return result.sorted { lhs, rhs in
            let l = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let r = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if l != r { return l > r }
            return lhs.lastPathComponent.localizedCompare(rhs.lastPathComponent) == .orderedAscending
        }
    }

    private func loadFromWorkDirectory() {
        errorMessage = ""
        let urls = workDirectoryEvidenceURLs()
        guard !urls.isEmpty else {
            errorMessage = "工作目录里还没有可阅卷的 PDF / Word / TXT 文档。请先在「工作文档」页面点击「导入文件」，或直接上传文件。"
            return
        }
        let existing = Set(files.map { $0.url.standardizedFileURL.path })
        let newURLs = urls.filter { !existing.contains($0.standardizedFileURL.path) }
        guard !newURLs.isEmpty else {
            app.showToast("工作目录中的文档已经在阅卷列表中")
            return
        }
        addFiles(newURLs)
        app.showToast("已从工作目录调取 \(newURLs.count) 份文档")
    }

    private func expandInputURLs(_ urls: [URL]) -> [URL] {
        let supported: Set<String> = [
            "pdf", "doc", "docx", "rtf", "rtfd", "txt", "text", "md", "markdown",
            "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"
        ]
        var result: [URL] = []
        let manager = FileManager.default
        for url in urls {
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey])
            if values?.isDirectory == true {
                if url.lastPathComponent == "工作文档的历史记录" { continue }
                if let enumerator = manager.enumerator(
                    at: url,
                    includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) {
                    for case let item as URL in enumerator {
                        if item.lastPathComponent == "工作文档的历史记录" {
                            enumerator.skipDescendants()
                            continue
                        }
                        let v = try? item.resourceValues(forKeys: [.isRegularFileKey])
                        guard v?.isRegularFile == true else { continue }
                        if supported.contains(item.pathExtension.lowercased()) {
                            result.append(item)
                        }
                    }
                }
            } else if values?.isRegularFile == true {
                result.append(url)
            }
        }
        return result
    }

    private func addFiles(_ urls: [URL]) {
        errorMessage = ""
        passwordPromptCancelled = false
        let inputURLs = expandInputURLs(urls)
        let initialPassword = detectedPassword(from: caseFacts)
            ?? (pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines))
        var seenKeys = Set(files.map { "\($0.name.lowercased())|\($0.size)" })
        var skippedDuplicates = 0
        for url in inputURLs {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey])
            let size = Int64(values?.fileSize ?? 0)
            guard size <= maxFileSize else {
                errorMessage = "文件「\(url.lastPathComponent)」超过 1.5GB 上限，未添加。"
                continue
            }
            let key = "\(url.lastPathComponent.lowercased())|\(size)"
            if !seenKeys.insert(key).inserted {
                skippedDuplicates += 1
                continue
            }
            var file = EvidenceReadingFile(url: url, name: url.lastPathComponent, size: size)
            file.status = .queued
            files.append(file)
        }
        if skippedDuplicates > 0 {
            app.showToast("已自动跳过 \(skippedDuplicates) 个重复文件（同名同大小，避免重复 OCR/重复分析）")
        }
        if !files.contains(where: { $0.status == .queued }) { return }
        showProcessPopup = true
        startLoadQueue()
    }

    @MainActor
    private func startLoadQueue() {
        guard loadQueueTask == nil else { return }
        let runID = loadRunID
        loadQueueTask = Task { @MainActor in
            await processLoadQueue(runID: runID)
            if loadRunID == runID {
                loadQueueTask = nil
                if !pendingLoadFiles.isEmpty {
                    startLoadQueue()
                } else if !generating {
                    showProcessPopup = false
                }
            }
        }
    }

    @MainActor
    private func processLoadQueue(runID: UUID) async {
        while loadRunID == runID {
            guard let index = files.firstIndex(where: { $0.status == .queued }) else { break }
            let file = files[index]
            files[index].status = .reading
            activeLoadFileID = file.id
            activeLoadProgress = 0.01
            activeLoadStage = "开始读取文件…"
            let password = detectedPassword(from: caseFacts)
                ?? (pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines))
            let startedAt = Date()
            await loadFile(id: file.id, url: file.url, password: password) { fraction, stage in
                guard activeLoadFileID == file.id else { return }
                activeLoadProgress = min(0.99, max(0.01, fraction))
                activeLoadStage = stage
            }
            // 至少展示一小段时间，让用户看清当前文件读取过程与完成反馈。
            let elapsed = Date().timeIntervalSince(startedAt)
            if elapsed < 0.18 {
                try? await Task.sleep(nanoseconds: UInt64((0.18 - elapsed) * 1_000_000_000))
            }
            if activeLoadFileID == file.id {
                activeLoadFileID = nil
                activeLoadStage = ""
                activeLoadProgress = 0
            }
            if loadRunID != runID { return }
        }
        if loadRunID == runID {
            activeLoadFileID = nil
            activeLoadStage = ""
            activeLoadProgress = 0
            if !generating, pendingLoadFiles.isEmpty {
                showProcessPopup = false
            }
        }
    }

    @MainActor
    private func startLoadingFile(id: UUID, url: URL, password: String?) {
        loadTasks[id]?.cancel()
        let task = Task { @MainActor in
            await loadFile(id: id, url: url, password: password)
            loadTasks.removeValue(forKey: id)
        }
        loadTasks[id] = task
    }

    private func detectedPassword(from text: String) -> String? {
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        for pattern in passwordPatterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1 else { continue }
            let value = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty,
                  !["错误", "是多少", "是什么", "忘了", "不知道", "不正确"].contains(value),
                  !value.hasPrefix("是") else { continue }
            return value
        }
        return nil
    }

    private func factsWithoutPassword(_ text: String) -> String {
        var result = text
        for pattern in passwordPatterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(location: 0, length: (result as NSString).length)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: "")
        }
        return result
            .replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @MainActor
    private func loadFile(
        id: UUID,
        url: URL,
        password: String?,
        onProgress: ((Double, String) -> Void)? = nil
    ) async {
        let token = EvidenceLoadToken()
        loadTokens[id]?.cancel()
        loadTokens[id] = token
        // 同一文件内容未变时直接复用本地解析/OCR 缓存（重复测试同一卷宗可秒读）；磁盘读取放到后台避免主线程卡顿。
        let cached = await Task.detached(priority: .userInitiated) { EvidenceTextCache.load(url: url) }.value
        if let cached, !token.isCancelled {
            applyOutcome(.success((cached.text, cached.truncated)), to: id, token: token)
            loadTokens.removeValue(forKey: id)
            return
        }
        let outcome = await Task.detached(priority: .userInitiated) {
            EvidenceFileReader.read(
                url: url,
                password: password,
                isCancelled: { token.isCancelled },
                progress: { fraction, stage in
                    guard let onProgress else { return }
                    DispatchQueue.main.async {
                        onProgress(fraction, stage)
                    }
                }
            )
        }.value
        if !token.isCancelled, case .success(let (text, truncated)) = outcome {
            Task.detached(priority: .utility) {
                EvidenceTextCache.save(url: url, text: text, truncated: truncated)
            }
        }
        if !token.isCancelled, let current = loadTokens[id], current === token {
            applyOutcome(outcome, to: id, token: token)
        }
        if let current = loadTokens[id], current === token {
            loadTokens.removeValue(forKey: id)
        }
    }

    @MainActor
    private func applyOutcome(_ outcome: Result<(String, Bool), EvidenceReadError>, to id: UUID, token: EvidenceLoadToken) {
        guard !token.isCancelled, let index = files.firstIndex(where: { $0.id == id }) else { return }
        switch outcome {
        case .success(let (text, truncated)):
            files[index].text = text
            files[index].status = .ready(characterCount: text.count, truncated: truncated)
        case .failure(let error):
            switch error {
            case .cancelled:
                return
            case .message(let message):
                files[index].status = .failed(message)
            case .passwordRequired:
                files[index].status = .needsPassword
                let known = pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines)
                if !known.isEmpty {
                    files[index].status = .queued
                    startLoadQueue()
                } else {
                    queuePasswordPrompt()
                }
            case .wrongPassword:
                files[index].status = .wrongPassword
            }
        }
    }

    private var passwordPromptMessage: String {
        let names = passwordPromptFileNames
        let shown = names.prefix(3).joined(separator: "、")
        let more = names.count > 3 ? " 等共 \(names.count) 个文件" : ""
        let front = names.isEmpty ? "检测到加密 PDF。" : "检测到加密 PDF：\(shown)\(more)。"
        var text = "\(front)请输入解密密码，系统会在本地解锁并继续解析、OCR 和阅卷。"
        if let error = passwordPromptError, !error.isEmpty {
            text = "\(error)\n" + text
        }
        return text
    }

    @MainActor
    private func queuePasswordPrompt() {
        let names = files.filter { $0.status.needsPasswordRetry }.map(\.name)
        guard !names.isEmpty, !passwordPromptCancelled else { return }
        passwordPromptFileNames = names
        guard !showPasswordPrompt else { return }
        passwordPromptError = nil
        passwordPromptInput = ""
        if showProcessPopup {
            // 先关闭阅卷过程弹窗，再弹出密码输入框，避免 sheet 与 alert 同时展示冲突。
            showProcessPopup = false
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 350_000_000)
                if !passwordPromptCancelled, files.contains(where: { $0.status.needsPasswordRetry }) {
                    showPasswordPrompt = true
                }
            }
        } else {
            showPasswordPrompt = true
        }
    }

    private func unlockFromPrompt() {
        let pwd = passwordPromptInput.trimmingCharacters(in: .whitespacesAndNewlines)
        passwordPromptInput = ""
        guard !pwd.isEmpty else {
            passwordPromptError = "请输入解密密码"
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 250_000_000)
                showPasswordPrompt = true
            }
            return
        }
        passwordPromptError = nil
        passwordRetryTask?.cancel()
        let targets = files.filter { $0.status.needsPasswordRetry }.map { ($0.id, $0.url) }
        for (id, _) in targets {
            if let index = files.firstIndex(where: { $0.id == id }) {
                files[index].status = .reading
            }
        }
        pdfPassword = pwd
        Task { @MainActor in
            for (id, url) in targets {
                await loadFile(id: id, url: url, password: pwd)
            }
            let stillLocked = files.filter { $0.status.needsPasswordRetry }
            if stillLocked.isEmpty {
                passwordPromptCancelled = false
                app.showToast("加密 PDF 已解锁")
            } else {
                passwordPromptFileNames = stillLocked.map(\.name)
                passwordPromptError = "密码不正确，请核对后重新输入"
                try? await Task.sleep(nanoseconds: 300_000_000)
                showPasswordPrompt = true
            }
        }
    }

    @MainActor
    private func retryLockedFiles(with password: String) async {
        let ids = files.filter { $0.status.needsPasswordRetry }.map(\.id)
        for id in ids {
            guard let index = files.firstIndex(where: { $0.id == id }) else { continue }
            let file = files[index]
            files[index].status = .reading
            await loadFile(id: id, url: file.url, password: password)
        }
    }

    private func sendFollowUpFromMain() {
        let trimmed = followUpQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        followUpQuestion = ""
        app.followUpEvidenceReview(question: trimmed)
    }

    private func saveCompletedReview(
        result text: String,
        caseType: EvidenceCaseType,
        materials: Set<EvidenceMaterial>,
        facts: String,
        files: [EvidenceReadingFile],
        skillRefs: [EvidenceSkillRef],
        previousLedger: EvidenceLedger? = nil,
        privacyMapping: [String: String] = [:],
        privacyRedacted: Bool = false,
        recordID: String = UUID().uuidString,
        volumeDistillation: VolumeDistillationResult? = nil,
        electronicSummary: ElectronicDataSummary? = nil,
        legalRegionCode: String? = nil
    ) async {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        deepProgress = max(deepProgress, 0.97)
        deepStatus = "正在建立证据总分账、Checklist 覆盖审计与交付文件…"
        LargeCaseDistiller.appendLog("saveCompletedReview start: report \(clean.count) chars, files \(files.count)")
        let sourceFiles = files.map { EvidenceLedgerSourceFile(name: $0.name, text: $0.text) }
        let context = files.enumerated().map { index, file in
            "【证据文件 \(index + 1)：\(file.name)】\n\(file.text)"
        }.joined(separator: "\n\n")
        let attributed = EvidenceDocumentRenderer.markdownAttributed(clean)
        let plain = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
        let documentText = plain.isEmpty ? clean : plain
        let rtf = EvidenceDocumentRenderer.cleanRTF(from: attributed)
        let ledgerStart = Date()
        // 大案卷分账构建、切片审计与 Checklist 覆盖率计算都是纯本地 CPU 任务，放后台执行避免主线程转圈。
        let caseTypeRawCopy = caseType.rawValue
        let factsCopy = facts
        let privacyMappingCopy = privacyMapping
        let privacyRedactedCopy = privacyRedacted
        let volumeCopy = volumeDistillation
        let prepared = await Task.detached(priority: .userInitiated) { () -> (EvidenceLedger, ChecklistCoverageReport?) in
            let built = EvidenceLedgerBuilder.build(
                caseTypeRaw: caseTypeRawCopy,
                facts: factsCopy,
                files: sourceFiles,
                report: documentText,
                previous: previousLedger,
                privacyMapping: privacyMappingCopy,
                privacyRedacted: privacyRedactedCopy
            )
            var audit: ChecklistCoverageReport? = nil
            if let volume = volumeCopy {
                audit = EvidenceChecklistAuditor.audit(
                    caseTypeRaw: caseTypeRawCopy,
                    facts: factsCopy,
                    report: documentText,
                    chunks: built.chunks,
                    l1Summaries: volume.l1Summaries,
                    units: volume.units
                )
            }
            return (built, audit)
        }.value
        let ledger = prepared.0
        deepProgress = max(deepProgress, 0.98)
        deepStatus = "正在写入 Word 文档、交付矩阵与本地脱敏映射…"
        LargeCaseDistiller.appendLog("ledger built in \(String(format: "%.1f", Date().timeIntervalSince(ledgerStart)))s: chunks \(ledger.chunks.count)")
        let regionCode = LegalRegions.region(code: legalRegionCode ?? app.settings.effectiveLegalRegion).code
        let legalSnapshot = LegalSourceVerifier.snapshot(for: documentText, regionCode: regionCode)
        var finalVolumeDistillation = volumeDistillation
        if var volume = finalVolumeDistillation {
            volume.checklistAudit = prepared.1
            finalVolumeDistillation = volume
        }
        var record = EvidenceReviewRecord(
            id: recordID,
            caseTypeRaw: caseType.rawValue,
            materialTitles: materials.map(\.title).sorted(),
            facts: facts,
            evidenceContext: String(context.prefix(120_000)),
            result: documentText,
            followUps: [],
            skillRefs: skillRefs.isEmpty ? nil : skillRefs,
            documentRTF: rtf,
            versions: [
                EvidenceReviewVersion(
                    text: documentText,
                    summary: "AI 生成阅卷分析报告",
                    source: "generated",
                    changedRanges: []
                )
            ],
            createdAt: Date(),
            updatedAt: Date(),
            ledger: ledger,
            privacyMapping: privacyMapping.isEmpty ? nil : privacyMapping,
            privacyRedacted: privacyRedacted,
            legalSnapshot: legalSnapshot,
            volumeDistillation: finalVolumeDistillation,
            electronicSummary: electronicSummary,
            learnedSkillID: nil,
            learnedSkillName: nil,
            privacyVaultFile: nil,
            visualPrivacyMode: nil,
            legalRegionCode: regionCode
        )
        if let volume = finalVolumeDistillation {
            let skill = LargeCaseSkillExtractor.extract(
                caseTypeRaw: caseType.rawValue,
                caseTypeTitle: caseType.title,
                ledger: ledger,
                distillation: volume,
                report: documentText
            )
            if app.saveCustomSkill(skill) {
                record.learnedSkillID = skill.id
                record.learnedSkillName = skill.name
            }
            _ = LargeCaseDistiller.writeArtifacts(recordID: recordID, result: volume)
        }
        if !privacyMapping.isEmpty {
            if let vault = EvidenceLawMapStore.save(privacyMapping, recordID: record.id) {
                record.privacyVaultFile = vault
                record.privacyMapping = nil
            }
        }
        record.documentFileName = EvidenceReviewDocumentStore.defaultFileName(for: record)
        _ = EvidenceReviewDocumentStore.syncWord(
            record: record,
            lawyerName: app.settings.lawyerName,
            firmName: app.settings.firmName
        )
        app.saveEvidenceReview(record)
        EvidenceReviewWindowPresenter.shared.open(app: app)
        let promptText = facts
        // 只有律师在提示词中明确要求起草文书/代理意见时才自动起草；
        // 单纯要求阅卷分析时不自动生成代理意见，律师可在阅卷窗口手动点击「生成代理意见」。
        let requestDrafting = EvidenceTaskPlan.build(caseTypeRaw: caseType.rawValue, includeChecklist: false, facts: promptText).explicitOpinion
        LargeCaseDistiller.appendLog("opinion task auto-start requested=\(requestDrafting)")
        if requestDrafting {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                app.generateEvidenceOpinion(instruction: promptText, selectedText: nil, isRevision: false)
            }
        }
    }

    private func reviewResultCard(_ review: EvidenceReviewRecord) -> some View {
        let versions = review.versionList
        // 直接使用保存版本时已计算的修改范围，避免切回办案页时在主线程重新做大文本 diff。
        let redRanges: [NSRange] = versions.last?.changedRanges.map(\.nsRange) ?? []
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.accent.opacity(0.13))
                    Image(systemName: "doc.text.magnifyingglass")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text("阅卷分析汇总已生成")
                        .scaledFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("\(review.caseTypeTitle) · \(review.materialTitles.joined(separator: " · ")) · \(review.result.count) 字 · 第 \(max(1, versions.count)) 版 · \(review.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    EvidenceReviewWindowPresenter.shared.open(app: app)
                } label: {
                    Label("编辑 / 查看阅卷文档", systemImage: "square.and.pencil")
                }
                .buttonStyle(PrimaryButtonStyle())
                .help("在独立窗口中像 Word 一样直接编辑、保存版本，红色标出修改内容")
            }
            HStack(spacing: 8) {
                Button {
                    showDocumentDrafting = true
                } label: {
                    Label("起草文书", systemImage: "doc.badge.plus")
                }
                .buttonStyle(PrimaryButtonStyle())
                .help("选择文书模板，基于本次阅卷分析直接起草起诉状、代理词、质证意见、律师函等文书")
                Button("复制文本") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(review.result, forType: .string)
                    app.showToast("阅卷结果已复制")
                }
                .buttonStyle(GhostButtonStyle())
                Button("导出 PDF") {
                    app.exportPDF(title: "证据阅卷报告", body: review.result)
                }
                .buttonStyle(GhostButtonStyle())
                Button("导出 Word") {
                    app.exportWord(title: "证据阅卷报告", body: review.result, redRanges: redRanges)
                }
                .buttonStyle(GhostButtonStyle())
                Button {
                    if let url = EvidenceReviewDocumentStore.syncWord(
                        record: review,
                        lawyerName: app.settings.lawyerName,
                        firmName: app.settings.firmName,
                        redRanges: redRanges
                    ) {
                        app.showToast("已保存 Word 到工作文档")
                        NSWorkspace.shared.open(url)
                    } else {
                        app.showToast("保存 Word 失败")
                    }
                } label: {
                    Label("保存 Word", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(GhostButtonStyle())
                .help("保存到工作文档并纳入版本管理")
                Button {
                    ledgerSheetRecord = review
                } label: {
                    Label("证据总分账", systemImage: "books.vertical.fill")
                }
                .buttonStyle(GhostButtonStyle())
                .help("查看 L0/L1/L2 证据总分账、对账审计、法源核验并导出 Excel 证据总台账")
                if let ledger = review.ledger {
                    Button {
                        if let result = EvidenceDeliveryMatrix.export(record: review, ledger: ledger) {
                            app.showToast(result.message)
                            NSWorkspace.shared.open(result.urls[0].deletingLastPathComponent())
                        } else {
                            app.showToast("导出交付矩阵失败")
                        }
                    } label: {
                        Label("导出交付矩阵", systemImage: "shippingbox.fill")
                    }
                    .buttonStyle(GhostButtonStyle())
                    .help("一键导出：案件提纲 Word（黄色底纹标冲突）+ 8 表 16 列 Excel 总台账 + 法源/案例快照 + .lawmap + SHA-256 交付清单")
                }
                Button {
                    app.openVisualization(seed: review.result, moduleID: "V8")
                } label: {
                    Label("生成诉讼可视化", systemImage: "chart.xyaxis.line")
                }
                .buttonStyle(GhostButtonStyle())
                .help("带着本次阅卷结果进入「办案 → 可视化」，优先生成案件看板")
                Spacer()
            }
            Divider().overlay(Theme.border.opacity(0.7))
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "text.bubble.fill")
                        .scaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                    Text("继续追问并更新阅卷结果")
                        .scaledFont(size: 11.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    if let last = review.followUps.last {
                        Text("最近追问：\(String(last.question.prefix(28)))")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    Spacer()
                }
                if !review.followUps.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(review.followUps.reversed()) { entry in
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .scaledFont(size: 8.5)
                                        .foregroundStyle(Theme.green)
                                    Text(entry.question)
                                        .scaledFont(size: 9.5)
                                        .foregroundStyle(Theme.secondary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Theme.panelAlt.opacity(0.8)))
                            }
                        }
                    }
                }
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("请输入你对报告的追问或修改要求，AI 会保留原文并追加更新…", text: $followUpQuestion, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(2...4)
                        .onSubmit { sendFollowUpFromMain() }
                    Button(app.evidenceFollowUpRunning ? "更新中…" : "追问更新") {
                        sendFollowUpFromMain()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(app.evidenceFollowUpRunning || followUpQuestion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if app.evidenceFollowUpRunning {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text("正在处理：\(app.evidenceFollowUpCurrentQuestion)")
                                .scaledFont(size: 10, weight: .medium)
                                .foregroundStyle(Theme.text)
                                .lineLimit(2)
                            Spacer()
                            Text("\(Int((min(1, max(0, app.evidenceFollowUpProgress)) * 100).rounded()))%")
                                .scaledMono(9)
                                .foregroundStyle(Theme.accent)
                        }
                        ProgressView(value: min(1, max(0, app.evidenceFollowUpProgress)))
                            .tint(Theme.accent)
                        Text(app.evidenceFollowUpStatus.isEmpty ? "正在根据追问更新阅卷结果…" : app.evidenceFollowUpStatus)
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(2)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accent.opacity(0.06)))
                }
                if let error = app.evidenceFollowUpError, !error.isEmpty {
                    Text(error)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .panel(padding: 16)
    }

    // MARK: - 技能自动匹配

    private func setAutoMatchSkills(_ enabled: Bool) {
        autoMatchSkills = enabled
        UserDefaults.standard.set(enabled, forKey: "openlawyer.evidence_auto_match_skills")
        if enabled {
            recomputeAutoMatchedSkills()
            let count = selectedEvidenceSkills.filter { $0.autoMatched == true }.count
            if count > 0 {
                app.showToast("已自动匹配 \(count) 项技能/专家")
            } else {
                app.showToast("暂未匹配到合适技能，可手动选择或补充案情")
            }
        } else {
            selectedEvidenceSkills.removeAll { $0.autoMatched == true }
        }
    }

    private func autoMatchedSkillRefs() -> [EvidenceSkillRef] {
        let sample = files.prefix(6).map { file -> String in
            if case .ready = file.status { return String(file.text.prefix(600)) }
            return ""
        }.joined(separator: "\n")
        return EvidenceSkillMatcher.match(
            caseType: caseType,
            facts: caseFacts,
            fileNames: files.map(\.name),
            textSample: sample,
            customSkills: app.customSkills
        )
    }

    private func recomputeAutoMatchedSkills() {
        guard autoMatchSkills else { return }
        let matched = autoMatchedSkillRefs()
        let manual = selectedEvidenceSkills.filter { $0.autoMatched != true }
        let manualIDs = Set(manual.map(\.id))
        let extra = matched.filter { !manualIDs.contains($0.id) }
        selectedEvidenceSkills = manual + extra
    }

    private func generate() {
        errorMessage = ""
        guard !selectedMaterials.isEmpty else {
            errorMessage = "请至少选择一项所需材料。"
            return
        }
        let settings = app.settings
        guard settings.isModelConfigured else {
            errorMessage = "模型尚未配置，请先到 设置 → 模型 填写接口地址、模型名称和 API Key。"
            return
        }
        let detected = detectedPassword(from: caseFacts)
        if let detected, detected != pdfPassword {
            pdfPassword = detected
        }
        let effectivePassword = (detected ?? pdfPassword).trimmingCharacters(in: .whitespacesAndNewlines)
        let sanitizedFacts = factsWithoutPassword(caseFacts)
        let deepMode = DeepEvidenceReviewer.shouldRun(sanitizedFacts)
        let totalEvidenceChars = files.filter { file in
            if case .ready = file.status { return !file.text.isEmpty }
            return false
        }.reduce(0) { $0 + $1.text.count }
        let effectiveCaseType: EvidenceCaseType = caseType
        let volumeProbeFiles: [EvidenceLedgerSourceFile] = files.compactMap { file in
            if case .ready = file.status, !file.text.isEmpty { return EvidenceLedgerSourceFile(name: file.name, text: file.text) }
            return nil
        }
        let willUseVolumeDistillation = !deepMode && LargeCaseDistiller.shouldUse(files: volumeProbeFiles, caseTypeRaw: effectiveCaseType.rawValue)
        // 大案卷走按卷蒸馏 + L2 硬门禁 + L1 Map-Reduce + L0 总账；普通/深度阅卷沿用原有流程。
        let useDeepReview = deepMode || (totalEvidenceChars > 90_000 && !willUseVolumeDistillation)
        let startPlanFacts = sanitizedFacts + (selectedMaterials.contains(.timeline) ? " 时间轴" : "")
        let startTaskPlan = EvidenceTaskPlan.build(
            caseTypeRaw: effectiveCaseType.rawValue,
            includeChecklist: selectedMaterials.contains(.checklist),
            facts: startPlanFacts
        )
        recognizedTaskTitles = startTaskPlan.items.map { item in
            item.isAppendedAfterReview ? "\(item.title)（阅卷后自动追加）" : item.title
        }
        // 严格尊重律师选择：民事/行政案件不会因为材料里出现个别字眼自动切成刑事分析。
        if autoMatchSkills {
            recomputeAutoMatchedSkills()
        }
        let selectedSkills = selectedEvidenceSkills
        let evidenceSkillContext = selectedSkills
            .compactMap { app.skillPromptContext(kind: $0.kind, id: $0.refId) }
            .joined(separator: "\n\n")
        passwordRetryTask?.cancel()
        reviewTask?.cancel()
        let runID = UUID()
        reviewRunID = runID
        generating = true
        showProcessPopup = true
        deepProgress = useDeepReview ? 0.01 : (willUseVolumeDistillation ? 0.01 : 0)
        deepStatus = willUseVolumeDistillation
            ? "检测到大案卷（\(totalEvidenceChars) 字）：准备按卷 L2 中性蒸馏 + 完整性硬门禁…"
            : (useDeepReview ? (deepMode ? "准备深度阅卷：正在准备分组材料…" : "材料较长（\(totalEvidenceChars) 字），自动切换分组深度阅卷…") : "")
        let reviewRecordID = UUID().uuidString
        let legalRegionCode = app.settings.effectiveLegalRegion
        let legalRegion = LegalRegions.region(code: legalRegionCode)
        let legalRule = LegalRegions.promptRule(code: legalRegionCode)
        let previousLedger = app.evidenceReview?.ledger
        let usePrivacyRedaction = privacyRedaction
        let extraSensitive = [settings.lawyerName, settings.firmName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 }
        app.saveEvidenceReview(nil)
        EvidenceReviewWindowPresenter.shared.close()
        let task = Task { @MainActor in
            if !effectivePassword.isEmpty {
                let lockedIDs = files.filter { $0.status.needsPasswordRetry }.map(\.id)
                for id in lockedIDs {
                    guard reviewRunID == runID, !Task.isCancelled else { return }
                    guard let index = files.firstIndex(where: { $0.id == id }) else { continue }
                    let file = files[index]
                    files[index].status = .reading
                    await loadFile(id: id, url: file.url, password: effectivePassword)
                }
            }
            guard reviewRunID == runID, !Task.isCancelled else { return }
            let lockedCount = files.filter { $0.status.needsPasswordRetry }.count
            if lockedCount > 0 {
                generating = false
                showProcessPopup = false
                deepStatus = ""
                deepProgress = 0
                errorMessage = effectivePassword.isEmpty
                    ? "检测到 \(lockedCount) 个加密 PDF，请在上方填写 PDF 密码，或直接在案情里写“密码是XXXX”，系统会自动解锁。"
                    : "还有 \(lockedCount) 个加密 PDF 未能解锁，请核对密码后重试。"
                return
            }
            let readableFiles = files.filter { file in
                if case .ready = file.status { return !file.text.isEmpty }
                return false
            }
            guard !readableFiles.isEmpty else {
                generating = false
                showProcessPopup = false
                deepStatus = ""
                deepProgress = 0
                errorMessage = "请先等待文件解析完成，或添加可读取的证据文件。"
                return
            }
            var originalReadable = readableFiles
            var modelFiles = readableFiles
            var modelFacts = sanitizedFacts
            var privacyMap: [String: String] = [:]
            if usePrivacyRedaction {
                let texts = readableFiles.map(\.text) + [sanitizedFacts]
                let extraSnapshot = extraSensitive
                // 大卷宗脱敏正则处理很重，必须在后台执行，避免阻塞主线程出现鼠标转圈。
                let batch = await Task.detached(priority: .userInitiated) {
                    PrivacyGate.redactBatch(texts, extraSensitive: extraSnapshot)
                }.value
                guard reviewRunID == runID, !Task.isCancelled else { return }
                privacyMap = batch.mapping
                if batch.texts.count == texts.count {
                    for index in readableFiles.indices {
                        modelFiles[index].text = batch.texts[index]
                    }
                    modelFacts = batch.texts[readableFiles.count]
                }
            }
            // 电子数据治理：csv/tsv/json/html/xlsx 先全量脱敏入本地 SQLite，命中涉案关键词的行才升入 L2 与模型上下文。
            var electronicSummary = ElectronicDataSummary()
            let baseSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            let electronicDB = baseSupport.appendingPathComponent("OpenLawyer/cases/\(reviewRecordID)/01_ledger_db/electronic_records.sqlite")
            var processedOriginal: [EvidenceReadingFile] = []
            var processedModel: [EvidenceReadingFile] = []
            for (index, file) in originalReadable.enumerated() {
                if ElectronicDataGovernor.isElectronicFile(file.name) {
                    let ingest = ElectronicDataGovernor.ingest(
                        fileName: file.name,
                        text: file.text,
                        facts: sanitizedFacts,
                        caseTypeRaw: effectiveCaseType.rawValue,
                        caseDbURL: electronicDB,
                        mapping: privacyMap,
                        privacyRedacted: usePrivacyRedaction
                    )
                    if privacyMap.isEmpty, !ingest.mapping.isEmpty { privacyMap = ingest.mapping }
                    let s = ingest.summary
                    electronicSummary.totalFiles += s.totalFiles
                    electronicSummary.totalRows += s.totalRows
                    electronicSummary.matchedRows += s.matchedRows
                    electronicSummary.storedPath = s.storedPath.isEmpty ? electronicDB.path : s.storedPath
                    electronicSummary.sourceFiles.append(contentsOf: s.sourceFiles)
                    electronicSummary.matchedKeywords = Array(Set(electronicSummary.matchedKeywords + s.matchedKeywords)).sorted()
                    electronicSummary.redactionCount = max(electronicSummary.redactionCount, privacyMap.count)
                    let filteredText: String
                    if ingest.matchedText.isEmpty {
                        filteredText = "[电子数据：\(file.name) 共 \(ingest.rows.count) 行，全量脱敏记录已入本地 SQLite 底表；未命中涉案关键词，不进入模型上下文；请勿臆测其内容]"
                    } else {
                        filteredText = "【电子数据筛选命中：\(file.name) 全量 \(ingest.rows.count) 行已脱敏入本地 SQLite 底表，仅以下 \(s.matchedRows) 行命中关键词升入 L2】\n\(ingest.matchedText)"
                    }
                    var fm = modelFiles[index]
                    fm.text = filteredText
                    processedModel.append(fm)
                    var fo = file
                    fo.text = filteredText
                    processedOriginal.append(fo)
                } else {
                    processedModel.append(modelFiles[index])
                    processedOriginal.append(file)
                }
            }
            originalReadable = processedOriginal
            modelFiles = processedModel
            let electronicSummaryValue: ElectronicDataSummary? = electronicSummary.totalFiles > 0 ? electronicSummary : nil

            var volumeResult: VolumeDistillationResult? = nil
            var distilledContext: String? = nil
            if willUseVolumeDistillation {
                do {
                    let planFiles = modelFiles.map { EvidenceLedgerSourceFile(name: $0.name, text: $0.text) }
                    let result = try await LargeCaseDistiller.run(
                        files: planFiles,
                        caseTypeRaw: effectiveCaseType.rawValue,
                        caseTypeTitle: effectiveCaseType.title,
                        facts: modelFacts,
                        settings: settings,
                        skillContext: evidenceSkillContext,
                        legalRegionCode: legalRegionCode,
                        progress: { fraction, message in
                            await MainActor.run {
                                guard reviewRunID == runID else { return }
                                deepProgress = min(0.95, 0.05 + 0.85 * fraction)
                                deepStatus = message
                            }
                        }
                    )
                    guard reviewRunID == runID, !Task.isCancelled else { return }
                    volumeResult = result
                    let l0Brief = String(result.l0MasterLedger.prefix(25_000))
                    let l1Brief = result.l1Summaries.map { "### \($0.category)\n\(String($0.summary.prefix(700)))" }.joined(separator: "\n\n")
                    distilledContext = l0Brief + "\n\n## L1 争点摘要（节选）\n" + l1Brief
                    deepProgress = max(deepProgress, 0.88)
                    deepStatus = result.summaryText + "；正在生成阅卷分析报告与专项任务…"
                } catch {
                    guard reviewRunID == runID else { return }
                    generating = false
                    showProcessPopup = false
                    deepStatus = ""
                    deepProgress = 0
                    errorMessage = "大案卷按卷蒸馏失败：\(error.localizedDescription)"
                    return
                }
            }
            if useDeepReview {
                do {
                    let output = try await DeepEvidenceReviewer.run(
                        files: modelFiles,
                        caseType: effectiveCaseType,
                        facts: modelFacts,
                        settings: settings,
                        skillContext: evidenceSkillContext,
                        legalRegionCode: legalRegionCode,
                        progress: { fraction, message in
                            guard reviewRunID == runID else { return }
                            deepProgress = min(1, max(0, fraction))
                            deepStatus = message
                        }
                    )
                    guard reviewRunID == runID, !Task.isCancelled else { return }
                    let cleaned = output.trimmingCharacters(in: .whitespacesAndNewlines)
                    generating = false
                    showProcessPopup = false
                    deepStatus = ""
                    deepProgress = 0
                    if cleaned.isEmpty {
                        errorMessage = "模型没有返回阅卷结果，请重试。"
                    } else {
                        let restored = privacyMap.isEmpty ? cleaned : PrivacyGate.restore(cleaned, mapping: privacyMap)
                        await saveCompletedReview(result: restored, caseType: effectiveCaseType, materials: selectedMaterials, facts: sanitizedFacts, files: originalReadable, skillRefs: selectedSkills, previousLedger: previousLedger, privacyMapping: privacyMap, privacyRedacted: usePrivacyRedaction, recordID: reviewRecordID, volumeDistillation: volumeResult, electronicSummary: electronicSummaryValue, legalRegionCode: legalRegionCode)
                    }
                } catch {
                    guard reviewRunID == runID, !Task.isCancelled else { return }
                    generating = false
                    showProcessPopup = false
                    deepStatus = ""
                    deepProgress = 0
                    errorMessage = "深度阅卷失败：\(error.localizedDescription)"
                }
                return
            }
            let materials = selectedMaterials
            let facts = modelFacts
            let caseLabel = effectiveCaseType.title

        var evidenceBlocks: [String] = []
        if let distilledContext {
            evidenceBlocks.append("【按卷蒸馏 L0/L1 总账（原卷只读一次；后续推理直接使用 L2→L1→L0 蒸馏库，引用请以坐标回溯原文）】\n" + String(distilledContext.prefix(90_000)))
        } else {
            var remaining = 90_000
            for (index, file) in modelFiles.enumerated() {
                let budget = min(file.text.count, max(2_000, remaining / max(1, modelFiles.count - index)))
                let snippet = String(file.text.prefix(budget))
                remaining -= snippet.count
                evidenceBlocks.append("【证据文件 \(index + 1)：\(file.name)】\n\(snippet)")
            }
        }

        let plannerFacts = sanitizedFacts + (materials.contains(.timeline) ? " 时间轴" : "")
        let reportTaskPlan = EvidenceTaskPlan.build(
            caseTypeRaw: effectiveCaseType.rawValue,
            includeChecklist: materials.contains(.checklist),
            facts: plannerFacts
        )
        let tasks: [String] = reportTaskPlan.reportItems.compactMap { item in
            let text = EvidenceTaskPlan.reportPrompt(for: item.kind, caseTypeRaw: effectiveCaseType.rawValue)
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
        }
        let userPrompt = """
        适用法域：\(legalRegion.name)（\(legalRegion.legalSystem)）
        案件类型：\(caseLabel)
        律师提供的案情描述：
        \(facts.isEmpty ? "（律师未填写，请仅依据证据材料梳理，缺失信息标注待核实）" : facts)

        请输出以下内容：
        \(tasks.joined(separator: "\n\n"))

        证据材料：
        \(evidenceBlocks.joined(separator: "\n\n"))

        严格要求：只能依据以上证据材料和案情描述分析；证据记载、当事人陈述与你的推断必须区分；不得虚构证据、时间、金额、法条、案例或案件细节；不能确认的内容统一标注【待核实：需核对原件】。使用简体中文，直接输出结果，不要寒暄。报告总长度控制在 8,000–10,000 个汉字，各专项任务精炼要点化，避免在不同章节重复展开同一事实；证据清单用简表。
        """
        let roleGuidance: String
        switch caseType {
        case .civil:
            roleGuidance = "你擅长民商事案件证据阅卷：围绕法律关系、请求权基础、举证责任分配、证据三性与证明力、争议焦点和诉讼可视化展开分析。"
        case .criminal:
            roleGuidance = "你擅长刑事案件证据阅卷与辩护阅卷：熟悉刑事诉讼法法定证据种类、证据合法性审查、非法证据排除、证据链完整性、证明标准（事实清楚、证据确实充分、排除合理怀疑）、诉讼程序节点、控辩焦点与量刑情节。只依据材料，不预设当事人有罪，不编造口供、鉴定或程序节点。"
        case .admin:
            roleGuidance = "你擅长行政案件证据阅卷：熟悉行政行为合法性审查（主体职权、事实证据、法定程序、法律适用、裁量明显不当）、被告对行政行为合法性的举证责任、原告诉讼主体资格与起诉期限、行政复议与诉讼程序节点。只依据材料，不编造行政程序或证据。"
        }
        let systemPrompt = """
        你是一名严谨的法律证据阅卷助手（服务中国律师办理跨法域案件），负责整理证据材料、梳理案件事实、生成证据清单与诉讼可视化/时间轴，辅助律师进行案件分析。
        \(legalRule)
        \(roleGuidance)
        \(effectiveCaseType.scopeRule)
        \(evidenceSkillContext.isEmpty ? "" : "律师为本次阅卷选择的技能/专家规范，请严格遵循：\n" + String(evidenceSkillContext.prefix(20_000)))
        绝不编造证据、事实、日期、金额、法条、案例或案件细节；无法确认时必须标注【待核实：需核对原件】。
        输出使用规范 Markdown，内容精炼、可直接用于办案。
        """

            do {
                deepProgress = max(deepProgress, 0.90)
                deepStatus = "正在汇总生成《阅卷分析报告》与专项任务（证据清单/时间轴/办案思路/人物关系图/起诉状补充清单）…"
                LargeCaseDistiller.appendLog("report generation start: prompt \(userPrompt.count) chars, tasks \(tasks.count)")
                let reportStartedAt = Date()
                var reply = try await LLMClient().completeLong(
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
                LargeCaseDistiller.appendLog("report generation done in \(String(format: "%.1f", Date().timeIntervalSince(reportStartedAt)))s: \(reply.count) chars")
                guard reviewRunID == runID, !Task.isCancelled else { return }
                deepProgress = max(deepProgress, 0.95)
                deepStatus = "阅卷分析报告已生成，正在建立证据总分账与交付文件…"
                var cleaned = DocumentTextCleaner.clean(reply)
                if cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    cleaned = reply
                }
                cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
                var check = EvidenceReviewCompleteness.assessAggregate(cleaned, caseType: effectiveCaseType.rawValue)
                if !check.isComplete, reviewRunID == runID, !Task.isCancelled {
                    deepStatus = "阅卷结果完整性检查：\(check.summary)，正在补全…"
                    let repairSystem = systemPrompt + "\n特别注意：上一次输出存在不完整风险（\(check.missingSections.isEmpty ? "可能被截断" : "缺失：" + check.missingSections.joined(separator: "、"))）。请重新输出完整、无删减的阅卷分析报告，必须包含全部要求内容。"
                    let repairUser = userPrompt + "\n\n上一次不完整输出（仅供参考，请输出补全后的完整版）：\n" + String(cleaned.prefix(30_000))
                    if let repairedReply = try? await LLMClient().completeLong(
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
                        guard reviewRunID == runID, !Task.isCancelled else { return }
                        var repaired = DocumentTextCleaner.clean(repairedReply).trimmingCharacters(in: .whitespacesAndNewlines)
                        if repaired.isEmpty { repaired = repairedReply.trimmingCharacters(in: .whitespacesAndNewlines) }
                        let repairedCheck = EvidenceReviewCompleteness.assessAggregate(repaired, caseType: effectiveCaseType.rawValue)
                        if !repaired.isEmpty, repairedCheck.isComplete || repaired.count > cleaned.count {
                            cleaned = repaired
                            check = repairedCheck
                            reply = repairedReply
                        }
                    }
                }
                _ = reply
                generating = false
                showProcessPopup = false
                deepStatus = ""
                deepProgress = 0
                if cleaned.isEmpty {
                    errorMessage = "模型没有返回阅卷结果，请重试。"
                } else {
                    let restored = privacyMap.isEmpty ? cleaned : PrivacyGate.restore(cleaned, mapping: privacyMap)
                    await saveCompletedReview(result: restored, caseType: effectiveCaseType, materials: selectedMaterials, facts: sanitizedFacts, files: originalReadable, skillRefs: selectedSkills, previousLedger: previousLedger, privacyMapping: privacyMap, privacyRedacted: usePrivacyRedaction, recordID: reviewRecordID, volumeDistillation: volumeResult, electronicSummary: electronicSummaryValue, legalRegionCode: legalRegionCode)
                }
            } catch {
                guard reviewRunID == runID, !Task.isCancelled else { return }
                generating = false
                showProcessPopup = false
                deepStatus = ""
                deepProgress = 0
                errorMessage = "阅卷分析失败：\(error.localizedDescription)"
            }
        }
        reviewTask = task
    }
}

// MARK: - 阅卷过程弹窗（逐文件卡片 + 整体进度 + 取消按钮）

private struct EvidenceProcessPopup: View {
    @EnvironmentObject var app: AppState
    @Binding var files: [EvidenceReadingFile]
    @Binding var activeLoadFileID: UUID?
    @Binding var activeLoadStage: String
    @Binding var activeLoadProgress: Double
    @Binding var generating: Bool
    @Binding var deepProgress: Double
    @Binding var deepStatus: String
    let recognizedTaskTitles: [String]
    let cancelAction: () -> Void

    @State private var confirmCancel = false

    private var pendingFiles: [EvidenceReadingFile] {
        files.filter { file in
            switch file.status {
            case .queued, .reading: return true
            default: return false
            }
        }
    }

    private var completedCount: Int {
        max(0, files.count - pendingFiles.count)
    }

    private var activeFile: EvidenceReadingFile? {
        guard let activeLoadFileID else { return nil }
        return files.first { $0.id == activeLoadFileID }
    }

    private var currentFileNumber: Int {
        if let activeFileID = activeLoadFileID,
           let index = files.firstIndex(where: { $0.id == activeFileID }) {
            return index + 1
        }
        return min(max(1, files.count), max(1, completedCount + (pendingFiles.isEmpty ? 0 : 1)))
    }

    private var loadOverallFraction: Double {
        let total = max(1, files.count)
        let done = completedCount
        let activeFraction = activeLoadFileID == nil ? 0 : min(0.99, max(0, activeLoadProgress))
        return min(1, max(0, (Double(done) + activeFraction) / Double(total)))
    }

    private var analysisFraction: Double {
        min(1, max(0, deepProgress))
    }

    private var isVolumeMode: Bool {
        deepStatus.contains("按卷") || deepStatus.contains("L2 ") || deepStatus.contains("L1 ") || deepStatus.contains("L0 ") || deepStatus.contains("蒸馏")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if generating {
                analysisSection
            } else {
                loadingSection
            }
            Divider().overlay(Theme.border)
            footer
        }
        .padding(20)
        .frame(width: 720, height: 620)
        .background(Theme.bg)
        .alert("确认取消阅卷？", isPresented: $confirmCancel) {
            Button("继续处理", role: .cancel) {}
            Button("确认取消", role: .destructive) {
                cancelAction()
            }
        } message: {
            Text("取消后将立即停止当前文件的解析/OCR 或模型阅卷分析；已经读取完成的证据文件会保留。")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                    Image(systemName: generating ? "sparkles" : "doc.text.magnifyingglass")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(generating ? "正在阅卷分析" : "正在读取证据文件")
                            .scaledFont(size: 16, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        if generating, deepProgress > 0 {
                            Text(isVolumeMode ? "按卷蒸馏" : "深度阅卷")
                                .scaledMono(8.5)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Theme.accent.opacity(0.14)))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    if generating {
                        Text(deepProgress > 0
                             ? "已完成 \(Int((analysisFraction * 100).rounded()))% · 正在执行\(isVolumeMode ? "按卷蒸馏流程（L2→L1→L0）" : "深度阅卷流程")"
                             : "正在向模型发送证据材料并生成阅卷分析结果…")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.muted)
                    } else {
                        Text("正在读取第 \(currentFileNumber) / \(max(1, files.count)) 个文件 · 已完成 \(completedCount) 个 · 整体 \(Int((loadOverallFraction * 100).rounded()))%")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                if generating {
                    Text("\(Int((analysisFraction * 100).rounded()))%")
                        .scaledMono(12)
                        .foregroundStyle(Theme.accent)
                } else {
                    Text("已读取 \(completedCount)/\(max(1, files.count))")
                        .scaledMono(11)
                        .foregroundStyle(Theme.accent)
                }
            }
            if generating {
                if deepProgress > 0 {
                    ProgressView(value: analysisFraction)
                        .tint(Theme.accent)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(Theme.accent)
                }
            } else {
                ProgressView(value: loadOverallFraction)
                    .tint(Theme.accent)
            }
        }
    }

    private var loadingSection: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                    if file.id == activeLoadFileID {
                        activeFileCard(file, index: index)
                    } else {
                        compactFileCard(file, index: index)
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxHeight: .infinity)
    }

    private func activeFileCard(_ file: EvidenceReadingFile, index: Int) -> some View {
        let fraction = min(1, max(0, activeLoadProgress))
        let step = stageIndex(for: fraction)
        let steps = ["打开文件", "解析 / OCR", "整理文本"]
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                    Image(systemName: fileIcon(file.url))
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text("第 \(index + 1) / \(max(1, files.count)) 个 · \(file.sizeText)")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                ProgressView().controlSize(.mini)
                Text("\(Int((fraction * 100).rounded()))%")
                    .scaledMono(10)
                    .foregroundStyle(Theme.accent)
            }
            HStack(spacing: 6) {
                ForEach(Array(steps.enumerated()), id: \.offset) { stepOffset, label in
                    HStack(spacing: 4) {
                        Image(systemName: stepOffset < step ? "checkmark.circle.fill" : (stepOffset == step ? "circle.dotted" : "circle"))
                            .scaledFont(size: 9)
                            .foregroundStyle(stepOffset < step ? Theme.green : (stepOffset == step ? Theme.accent : Theme.muted))
                        Text(label)
                            .scaledFont(size: 9.5, weight: stepOffset == step ? .semibold : .regular)
                            .foregroundStyle(stepOffset == step ? Theme.text : Theme.muted)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(stepOffset == step ? Theme.accent.opacity(0.12) : Theme.panelAlt.opacity(0.6))
                    )
                }
                Spacer()
            }
            Text(activeLoadStage.isEmpty ? "正在读取文件内容…" : activeLoadStage)
                .scaledFont(size: 11)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            ProgressView(value: fraction)
                .tint(Theme.accent)
                .controlSize(.small)
            Text("当前文件读取完成后会自动折叠收起，继续读取下一个文件")
                .scaledFont(size: 9)
                .foregroundStyle(Theme.muted)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.accent.opacity(0.4), lineWidth: 1.2)
        )
    }

    private func compactFileCard(_ file: EvidenceReadingFile, index: Int) -> some View {
        HStack(spacing: 8) {
            statusIcon(file)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(file.name)
                        .scaledFont(size: 11.5, weight: .medium)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text("第 \(index + 1) 个")
                        .scaledMono(8)
                        .foregroundStyle(Theme.muted)
                }
                Text(compactStatusText(file))
                    .scaledFont(size: 9.5)
                    .foregroundStyle(statusColor(file))
                    .lineLimit(1)
            }
            Spacer()
            Text(compactRightText(file))
                .scaledMono(8.5)
                .foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.panelAlt.opacity(0.7))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Theme.border.opacity(0.7), lineWidth: 1)
        )
    }

    private func statusIcon(_ file: EvidenceReadingFile) -> some View {
        Group {
            switch file.status {
            case .ready:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.green)
            case .failed:
                Image(systemName: "xmark.octagon.fill")
                    .foregroundStyle(Theme.red)
            case .needsPassword, .wrongPassword:
                Image(systemName: "lock.fill")
                    .foregroundStyle(Theme.amber)
            case .queued:
                Image(systemName: "clock")
                    .foregroundStyle(Theme.muted)
            case .reading:
                ProgressView().controlSize(.mini)
            }
        }
        .scaledFont(size: 11, weight: .semibold)
        .frame(width: 16)
    }

    private func compactStatusText(_ file: EvidenceReadingFile) -> String {
        switch file.status {
        case .queued:
            return "排队等待读取（\(file.sizeText)）"
        case .reading:
            return "正在读取…"
        case .ready:
            return "已读取完成，卡片已折叠收起"
        case .needsPassword, .wrongPassword:
            return "等待输入 PDF 密码后继续读取"
        case .failed(let message):
            return "未读取：\(message)"
        }
    }

    private func compactRightText(_ file: EvidenceReadingFile) -> String {
        switch file.status {
        case .ready(let count, let truncated):
            return truncated ? "\(count) 字（已截断）" : "\(count) 字"
        case .queued, .reading:
            return file.sizeText
        case .needsPassword, .wrongPassword:
            return "待解锁"
        case .failed:
            return "已跳过"
        }
    }

    private func statusColor(_ file: EvidenceReadingFile) -> Color {
        switch file.status {
        case .ready: return Theme.secondary
        case .failed: return Theme.red
        case .needsPassword, .wrongPassword: return Theme.amber
        case .queued, .reading: return Theme.muted
        }
    }

    private var analysisSection: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                let fraction = analysisFraction
                let stages: [(String, String, Double)] = isVolumeMode
                    ? [
                        ("1", "解析证据材料并按卷分组", 0.05),
                        ("2", "L2 按卷并行蒸馏 + 完整性硬门禁", 0.55),
                        ("3", "L1 争点摘要 + L0 全局总账", 0.86),
                        ("4", "生成阅卷分析报告并整理结果", 0.97),
                        ("5", "生成《律师代理意见》并保存到工作目录 Word", 1.01)
                    ]
                    : [
                        ("1", "解析证据材料并分组", 0.08),
                        ("2", "子 Agent 并行分组阅卷", 0.72),
                        ("3", "汇总阅卷分析报告", 0.90),
                        ("4", "起草文书并整理结果", 1.01)
                    ]
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.accent)
                        Text(fraction > 0 ? (isVolumeMode ? "按卷蒸馏进度" : "深度阅卷进度") : "模型分析进度")
                            .scaledFont(size: 12.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Spacer()
                        if fraction > 0 {
                            Text("\(Int((fraction * 100).rounded()))%")
                                .scaledMono(11)
                                .foregroundStyle(Theme.accent)
                        } else {
                            ProgressView().controlSize(.mini)
                        }
                    }
                    if fraction > 0 {
                        ProgressView(value: fraction)
                            .tint(Theme.accent)
                    } else {
                        ProgressView()
                            .progressViewStyle(.linear)
                            .tint(Theme.accent)
                    }
                    Text(deepStatus.isEmpty ? "正在准备阅卷分析…" : deepStatus)
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.secondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.accent.opacity(0.35), lineWidth: 1))

                if !recognizedTaskTitles.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "checklist")
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(Theme.accent)
                            Text("本次识别任务（\(recognizedTaskTitles.count) 项）")
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(Theme.text)
                        }
                        ForEach(Array(recognizedTaskTitles.enumerated()), id: \.offset) { index, title in
                            HStack(alignment: .top, spacing: 6) {
                                Text("\(index + 1).")
                                    .scaledMono(9)
                                    .foregroundStyle(Theme.accent)
                                Text(title)
                                    .scaledFont(size: 10)
                                    .foregroundStyle(Theme.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt.opacity(0.65)))
                }

                if fraction > 0 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("阅卷流程")
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        ForEach(Array(stages.enumerated()), id: \.offset) { _, stage in
                            let isDone = fraction >= stage.2
                            let isCurrent = fraction < stage.2 && fraction >= previousThreshold(for: stage.0, stages: stages)
                            HStack(spacing: 8) {
                                Image(systemName: isDone ? "checkmark.circle.fill" : (isCurrent ? "circle.dotted" : "circle"))
                                    .scaledFont(size: 11)
                                    .foregroundStyle(isDone ? Theme.green : (isCurrent ? Theme.accent : Theme.muted))
                                Text("\(stage.0). \(stage.1)")
                                    .scaledFont(size: 10.5, weight: isCurrent ? .semibold : .regular)
                                    .foregroundStyle(isCurrent ? Theme.text : (isDone ? Theme.secondary : Theme.muted))
                                Spacer()
                                if isCurrent {
                                    Text("进行中")
                                        .scaledMono(8)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Theme.accent.opacity(0.12)))
                                        .foregroundStyle(Theme.accent)
                                } else if isDone {
                                    Text("已完成")
                                        .scaledMono(8)
                                        .foregroundStyle(Theme.green)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isCurrent ? Theme.accent.opacity(0.07) : Theme.panelAlt.opacity(0.6))
                            )
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
                }

                let readyFiles = files.filter { file in
                    if case .ready = file.status { return true }
                    return false
                }
                if !readyFiles.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .scaledFont(size: 10)
                                .foregroundStyle(Theme.green)
                            Text("已读取证据材料（\(readyFiles.count) 个文件，已折叠）")
                                .scaledFont(size: 10.5, weight: .semibold)
                                .foregroundStyle(Theme.secondary)
                        }
                        Text(readyFiles.map(\.name).joined(separator: " · "))
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(3)
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt.opacity(0.65)))
                }
            }
            .padding(.vertical, 2)
        }
        .frame(maxHeight: .infinity)
    }

    private func previousThreshold(for stageNumber: String, stages: [(String, String, Double)]) -> Double {
        guard let index = stages.firstIndex(where: { $0.0 == stageNumber }), index > 0 else { return -0.01 }
        return stages[index - 1].2
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: "shield.lefthalf.filled")
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
            Text(generating
                 ? "正在根据已读取的证据材料进行本地阅卷分析，完成后会自动进入阅卷结果文档。"
                 : "文件在本地解析/OCR，不会上传原文件；读取完成后可开始阅卷分析，结果支持直接编辑与版本保存。")
                .scaledFont(size: 9.5)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button {
                confirmCancel = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(size: 11, weight: .semibold)
                    Text("取消阅卷")
                        .scaledFont(size: 12, weight: .semibold)
                }
            }
            .buttonStyle(DangerButtonStyle())
            .help("停止当前文件解析/OCR 或模型阅卷分析，已读取完成的文件会保留")
        }
    }

    private func fileIcon(_ url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf": return "doc.richtext"
        case "doc", "docx": return "doc.text"
        case "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp": return "photo"
        default: return "doc"
        }
    }

    /// 0 = 打开文件，1 = 解析/OCR，2 = 整理文本。
    private func stageIndex(for fraction: Double) -> Int {
        if fraction < 0.15 { return 0 }
        if fraction < 0.98 { return 1 }
        return 2
    }
}
