import SwiftUI
import AppKit
import UniformTypeIdentifiers
import PDFKit
import Vision
import ImageIO
import OpenLawyerCore

private enum EvidenceCaseType: String, CaseIterable, Identifiable {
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
    var status: Status = .reading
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
        if let heic = UTType(filenameExtension: "heic"), !types.contains(heic) { types.append(heic) }
        return types
    }

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"
    ]

    static func read(url: URL, password: String? = nil, isCancelled: @escaping () -> Bool = { false }) -> Result<(String, Bool), EvidenceReadError> {
        if isCancelled() { return .failure(.cancelled) }
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) {
            if isCancelled() { return .failure(.cancelled) }
            guard let text = ocrImage(url), text.count >= 2 else {
                if isCancelled() { return .failure(.cancelled) }
                return .failure(.message("未能从图片中识别到文字，请确认图片清晰或换一张"))
            }
            if isCancelled() { return .failure(.cancelled) }
            let limit = 300_000
            let truncated = text.count > limit
            return .success((String(text.prefix(limit)), truncated))
        }
        if ext == "pdf" {
            switch ContractFileImporter.readPDF(url, password: password, isCancelled: isCancelled) {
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
                guard let document = unlockedPDF(url, password: password) else {
                    return .failure(.message("PDF 无法打开，请确认文件未损坏"))
                }
                let maxPages = 400
                let charLimit = 1_000_000
                let ocrText = ocrPDF(document, maxPages: maxPages, isCancelled: isCancelled)
                if isCancelled() { return .failure(.cancelled) }
                guard let ocrText, ocrText.count >= 2 else {
                    return .failure(.message("PDF 已解锁，但未识别出文字；可能是空白扫描件或清晰度不足"))
                }
                let truncated = ocrText.count > charLimit || document.pageCount > maxPages
                let clipped = String(ocrText.prefix(charLimit))
                return .success((clipped, truncated))
            case .unreadable:
                return .failure(.message("PDF 无法打开，请确认文件未损坏"))
            }
        }
        if let text = ContractFileImporter.read(url, isCancelled: isCancelled) {
            if isCancelled() { return .failure(.cancelled) }
            let limit = 1_000_000
            let truncated = text.count > limit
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

    private static func ocrPDF(_ document: PDFDocument, maxPages: Int, isCancelled: () -> Bool = { false }) -> String? {
        let pageCount = min(document.pageCount, maxPages)
        guard pageCount > 0 else { return nil }
        var pageTexts: [String] = []
        var total = 0
        for index in 0..<pageCount {
            if isCancelled() { return nil }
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
        let joined = pageTexts.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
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
        let areaText = areas.isEmpty ? "刑事辩护" : areas
        return "\(displayFirm) \(displayLawyer)律师（执业方向：\(areaText)）"
    }

    static func run(
        files: [EvidenceReadingFile],
        caseType: EvidenceCaseType,
        facts: String,
        settings: AppSettings,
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
                        你是一名中国执业律师的阅卷子助理，服务于\(identity)。你是\(roleLabel)，负责第 \(index + 1)/\(groupCount) 组证据的初步阅卷。
                        只依据律师给出的任务说明和本组证据片段，不得编造证据、人物、时间、金额、法条、案号、罪名、程序节点或案件细节；无法确认的必须标注【待核实：需核对原件】。输出简体中文 Markdown，要点化、具体、克制。
                        """
                        let user = """
                        律师给出的任务说明与案情（节选）：
                        \(facts.isEmpty ? "（律师未填写额外说明，按\(roleLabel)证据阅卷处理）" : facts)

                        案件类型：\(caseType.title)
                        本组证据片段（第 \(index + 1)/\(groupCount) 组；可能跨文件、跨页）：
                        \(chunk)

                        请完成本组阅卷并只输出以下六部分：
                        1. 本组证据来源线索（文件名/页码/证据名称，材料未显示页码就写文件名片段）
                        2. 关键事实、人物、时间、地点、金额、行为（逐条列出）
                        3. 取证来源、法定证据种类、合法性/真实性/关联性疑点
                        4. 与其他证据、供述或常理可能存在的矛盾、缺口
                        5. 对辩护/代理有利与不利的要点
                        6. 需打开原件或补充核实的事项
                        """
                        do {
                            let reply = try await LLMClient().complete(
                                settings: settings,
                                system: system,
                                user: user,
                                temperature: 0.15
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
        let aggregateSystem = """
        你是\(identity)，一位经验丰富的\(roleLabel)和阅卷主办律师。
        你只能依据子 Agent 对真实证据材料的摘要进行汇总，不得补写材料中没有的证据、人物、日期、金额、法条或程序节点；摘要不足的地方写【待核实：需核对原件】。用简体中文 Markdown，直接输出，不要寒暄。
        """
        let aggregateUser = """
        律师原始任务说明：
        \(facts.isEmpty ? "（未提供额外说明）" : facts)

        案件类型：\(caseType.title)
        子 Agent 已分 \(groupCount) 组完成阅卷，以下是各组的真实摘要：
        \(subText)

        请汇总为一份可直接用于起草辩护文书的《阅卷分析报告》，至少包括：
        1. 案件材料与证据清单概览（按证据/文件分组，注明来源组号/文件名）
        2. 事实时间线（时间 | 事件 | 证据依据 | 争议/待核实）
        3. 控辩双方可能的争议焦点
        4. 各类证据的三性审查与证明力分析（重点：笔录、鉴定意见、电子数据、搜查扣押、辨认、到案经过等）
        5. 对我方有利/不利的证据与事实，证据链缺口、非法证据排除或瑕疵线索
        6. 法律适用、定罪量刑或处理意见的初步分析（只写有把握的现行法条，不虚构条文与案例；不确定标注【待核实】）
        7. 下一步补充阅卷、调取证据、申请证人/鉴定人出庭、非法证据排除等建议
        如果某组阅卷失败，在报告末尾明确注明未覆盖范围，不得凭空补齐。
        """
        try Task.checkCancellation()
        await progress(0.64, "正在汇总生成《阅卷分析报告》（依据 \(usable.count) 组子 Agent 摘要）…")
        let aggregated = try await LLMClient().complete(
            settings: settings,
            system: aggregateSystem,
            user: aggregateUser,
            temperature: 0.2
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !aggregated.isEmpty else {
            throw Failure(message: "汇总阅卷没有返回内容")
        }

        try Task.checkCancellation()
        await progress(0.76, "阅卷分析报告已生成，正在并行起草 3 份文书：辩护词/代理词、证据质证意见、法庭辩论意见…")
        let defenseTitle: String
        switch caseType {
        case .criminal: defenseTitle = "辩护词"
        case .civil: defenseTitle = "代理词"
        case .admin: defenseTitle = "行政诉讼代理词"
        }
        let styleRule = """
        语言风格（必须严格遵守）：去除 AI 腔，以自然人尤其是执业\(roleLabel)的实务语言起草；短句与长句结合，少用空泛排比、口号、模板化过渡词，不要出现“综上所述”“值得注意的是”“不难发现”“作为一名AI”“本文认为”等腔调；意见要具体落到证据名称、卷宗页码、人物、时间、金额与争点上，逻辑直接、有分寸，像律师准备提交法庭的文书。
        不得编造证据、事实、法条、案号、程序节点或承诺办案结果；材料没有的姓名、罪名、阶段、页码等写【待核实：需核对原件】；只引用有把握的现行法律条文，不确定的法条写“相关法条【待核实】”。
        """
        let draftContext = String((aggregated + "\n\n【子 Agent 摘要备查】\n" + subText).prefix(50_000))
        let baseInfo = """
        律师身份：\(identity)
        案件类型：\(caseType.title)
        律师原始任务说明：
        \(facts.isEmpty ? "（未提供额外说明）" : facts)
        """

        struct DraftSpec: Sendable {
            let key: String
            let title: String
            let instruction: String
        }
        let specs: [DraftSpec] = [
            DraftSpec(
                key: "defense",
                title: defenseTitle,
                instruction: """
                请起草一份《\(defenseTitle)》。
                要求：
                - 以律师本人第一人称，使用真实律师信息（\(identity)）；若材料显示被告人/委托人姓名则使用，未显示写【被告人/委托人姓名待核实】；
                - 结构：标题、致送法庭称谓（刑事用“审判长、审判员：”）、前言（依法接受委托或指派担任辩护人/代理人）、事实与证据分析、辩护/代理意见（从定性、证据、程序、量刑或裁量情节分点展开）、结论、落款（\(identity)及日期）；
                - 每一组辩护意见尽量对应具体证据文件和阅卷汇总中的依据；没有原文支撑的细节写【待核实：需核对原件】，不要补写；
                - 如涉及庭审策略，可在适当位置写明“以上意见，请合议庭充分考虑”。
                """
            ),
            DraftSpec(
                key: "evidence",
                title: "证据质证意见",
                instruction: """
                请起草一份《证据质证意见》。
                要求：
                - 先以简明表格列证据总览（证据名称/来源 | 证据种类 | 证明目的 | 合法性 | 真实性 | 关联性 | 证明力与初步意见）；
                - 然后按证据组逐项展开质证意见，重点关注来源与取证程序、笔录制作、鉴定意见、电子数据提取、搜查扣押、辨认笔录、到案经过等审查要点；
                - 结合阅卷汇总指出瑕疵、矛盾、缺口以及可申请补正、调取原件、通知证人/鉴定人出庭或申请非法证据排除的事项；
                - 不得编造证据内容或页码；未核实的写【待核实：需核对原件】，落款为\(identity)及日期。
                """
            ),
            DraftSpec(
                key: "debate",
                title: "法庭辩论意见",
                instruction: """
                请起草一份《法庭辩论意见》。
                要求：
                - 围绕事实认定、证据采信、法律适用、程序问题以及量刑/裁量情节展开，回应公诉人（或对方当事人）可能提出的观点；
                - 末尾必须附一节“模拟控辩交锋（公诉人/对方可能观点与辩护回应）”，用 Markdown 表格列出：对方可能观点 | 我方回应依据与要点；把 \(roleLabel)在庭审中可能被追问的问题和回应准备写具体；
                - 不得编造证据、法条或程序节点，未核实内容写【待核实：需核对原件】，落款为\(identity)及日期。
                """
            )
        ]

        var draftResults: [String: String] = [:]
        var draftErrors: [String] = []
        await withTaskGroup(of: (String, Result<String, Error>).self) { group in
            for spec in specs {
                group.addTask {
                    if Task.isCancelled { return (spec.key, .failure(CancellationError())) }
                    let system = """
                    你是一名中国执业律师，\(identity)，正在以本人身份起草诉讼文书。
                    \(styleRule)
                    只能依据提供的阅卷汇总和证据摘要写作，不得虚构材料；直接输出完整 Markdown 正文，不要输出写作说明或过程。
                    """
                    let user = """
                    \(baseInfo)

                    阅卷分析汇总与证据摘要：
                    \(draftContext)

                    \(spec.instruction)
                    """
                    do {
                        let reply = try await LLMClient().complete(
                            settings: settings,
                            system: system,
                            user: user,
                            temperature: 0.3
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
    @State private var showCancelLoadingConfirm = false
    @State private var loadTasks: [UUID: Task<Void, Never>] = [:]
    @State private var loadTokens: [UUID: EvidenceLoadToken] = [:]
    @State private var reviewTask: Task<Void, Never>?
    @State private var reviewRunID = UUID()
    @State private var selectedFileIDs: Set<UUID> = []
    @State private var showWorkDirectoryPicker = false
    @State private var result = ""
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
                .disabled(generating || files.isEmpty || !hasReadableFile)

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

                if !result.isEmpty {
                    Button("复制结果") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(result, forType: .string)
                        app.showToast("阅卷结果已复制")
                    }
                    .buttonStyle(GhostButtonStyle())
                    Button("导出 PDF") {
                        app.exportPDF(title: "证据阅卷报告", body: result)
                    }
                    .buttonStyle(GhostButtonStyle())
                    Button("导出 Word") {
                        app.exportWord(title: "证据阅卷报告", body: result)
                    }
                    .buttonStyle(GhostButtonStyle())
                    Button {
                        app.openVisualization(seed: result, moduleID: "V8")
                    } label: {
                        Label("生成诉讼可视化", systemImage: "chart.xyaxis.line")
                    }
                    .buttonStyle(GhostButtonStyle())
                    .help("带着本次阅卷结果进入「知识中心 → 可视化」，优先生成案件看板（也可切换时间轴/大事记等模块）")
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

            if !result.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("阅卷结果")
                            .scaledFont(size: 13.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("\(selectedMaterials.map(\.title).sorted().joined(separator: " · "))")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                        Spacer()
                    }
                    LegalMarkdownView(markdown: result, tint: Theme.accent)
                }
                .panel(padding: 16)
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

    private var readingFiles: [EvidenceReadingFile] {
        files.filter { file in
            if case .reading = file.status { return true }
            return false
        }
    }

    private var cancelReviewPromptMessage: String {
        let loadingCount = readingFiles.count
        if generating && loadingCount > 0 {
            return "当前正在阅卷分析，且还有 \(loadingCount) 个文件正在本地解析/OCR。确认取消本次阅卷及内容加载？已读取完成的文件会保留。"
        }
        if generating {
            return "当前正在阅卷分析，确认取消本次阅卷？已读取完成的文件会保留。"
        }
        return "当前有 \(loadingCount) 个文件正在本地解析/OCR，确认取消本次阅卷内容加载？已读取完成的文件会保留。"
    }

    /// 默认空闲时不显示；只要有一个文件正在解析/OCR，或正在阅卷分析，就可以取消。
    private var shouldShowCancelReview: Bool {
        !readingFiles.isEmpty || generating
    }

    private func cancelContentLoading() {
        let wasGenerating = generating
        let hadLoading = !readingFiles.isEmpty
        // 取消正在进行的阅卷模型分析。
        reviewRunID = UUID()
        reviewTask?.cancel()
        reviewTask = nil
        if wasGenerating {
            generating = false
            deepStatus = ""
            deepProgress = 0
        }
        // 取消所有文件解析/OCR 任务与加密重试任务。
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
            if case .reading = file.status { return true }
            return false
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
            Text("支持加密 PDF 自动解锁、扫描件 OCR、工作目录直接调取，以及 16 子 Agent 深度阅卷起草辩护词/质证意见/法庭辩论意见")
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
        for url in inputURLs {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey])
            let size = Int64(values?.fileSize ?? 0)
            guard size <= maxFileSize else {
                errorMessage = "文件「\(url.lastPathComponent)」超过 1.5GB 上限，未添加。"
                continue
            }
            var file = EvidenceReadingFile(url: url, name: url.lastPathComponent, size: size)
            file.status = .reading
            files.append(file)
            startLoadingFile(id: file.id, url: url, password: initialPassword)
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
    private func loadFile(id: UUID, url: URL, password: String?) async {
        let token = EvidenceLoadToken()
        loadTokens[id]?.cancel()
        loadTokens[id] = token
        let outcome = await Task.detached(priority: .userInitiated) {
            EvidenceFileReader.read(url: url, password: password, isCancelled: { token.isCancelled })
        }.value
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
                    let url = files[index].url
                    files[index].status = .reading
                    startLoadingFile(id: id, url: url, password: known)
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
        if !showPasswordPrompt {
            passwordPromptError = nil
            passwordPromptInput = ""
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
        let useDeepReview = deepMode || totalEvidenceChars > 90_000
        let effectiveCaseType: EvidenceCaseType = (useDeepReview && DeepEvidenceReviewer.isCriminalInstruction(sanitizedFacts)) ? .criminal : caseType
        passwordRetryTask?.cancel()
        reviewTask?.cancel()
        let runID = UUID()
        reviewRunID = runID
        generating = true
        deepProgress = useDeepReview ? 0.01 : 0
        deepStatus = useDeepReview ? (deepMode ? "准备深度阅卷：正在准备分组材料…" : "材料较长（\(totalEvidenceChars) 字），自动切换分组深度阅卷…") : ""
        result = ""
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
                deepStatus = ""
                deepProgress = 0
                errorMessage = "请先等待文件解析完成，或添加可读取的证据文件。"
                return
            }
            if useDeepReview {
                do {
                    let output = try await DeepEvidenceReviewer.run(
                        files: readableFiles,
                        caseType: effectiveCaseType,
                        facts: sanitizedFacts,
                        settings: settings,
                        progress: { fraction, message in
                            guard reviewRunID == runID else { return }
                            deepProgress = min(1, max(0, fraction))
                            deepStatus = message
                        }
                    )
                    guard reviewRunID == runID, !Task.isCancelled else { return }
                    result = output.trimmingCharacters(in: .whitespacesAndNewlines)
                    generating = false
                    deepStatus = ""
                    deepProgress = 0
                    if result.isEmpty {
                        errorMessage = "模型没有返回阅卷结果，请重试。"
                    }
                } catch {
                    guard reviewRunID == runID, !Task.isCancelled else { return }
                    generating = false
                    deepStatus = ""
                    deepProgress = 0
                    errorMessage = "深度阅卷失败：\(error.localizedDescription)"
                }
                return
            }
            let materials = selectedMaterials
            let facts = sanitizedFacts
            let caseLabel = effectiveCaseType.title

        var evidenceBlocks: [String] = []
        var remaining = 90_000
        for (index, file) in readableFiles.enumerated() {
            let budget = min(file.text.count, max(2_000, remaining / max(1, readableFiles.count - index)))
            let snippet = String(file.text.prefix(budget))
            remaining -= snippet.count
            evidenceBlocks.append("【证据文件 \(index + 1)：\(file.name)】\n\(snippet)")
        }

        var tasks: [String] = []
        if materials.contains(.checklist) {
            switch caseType {
            case .civil:
                tasks.append("""
                一、证据清单
                输出 Markdown 表格，列包括：序号 | 证据名称 | 证据来源/形式 | 证明目的 | 关键内容摘录 | 质证要点/风险。按证据对案件事实的证明方向合理编号；如果材料不足以确定某项，写【待核实：需核对原件】，不得编造。最后单独列出“建议补充证据”（如需要）。
                """)
            case .criminal:
                tasks.append("""
                一、刑事证据清单
                输出 Markdown 表格，列包括：序号 | 证据名称 | 法定证据种类（物证/书证/证人证言/被害人陈述/犯罪嫌疑人、被告人供述和辩解/鉴定意见/勘验检查辨认侦查实验等笔录/视听资料、电子数据） | 来源及取证程序 | 证明内容 | 合法性/真实性/关联性审查 | 质证与辩护要点。继续输出“证据链与证明标准分析”：按待证事实列出关键证据、证据缺口、非法证据排除线索、有利与不利情节；不能确认的写【待核实：需核对原件】。
                """)
            case .admin:
                tasks.append("""
                一、行政案件证据清单
                输出 Markdown 表格，列包括：序号 | 证据名称 | 证据类型（职权依据/程序证据/事实证据/法律适用依据） | 来源及形成时间 | 证明内容 | 质证与合法性审查要点。继续输出“行政行为合法性审查”：分主体与职权、事实与证据、法定程序、法律适用、裁量是否明显不当逐项分析，并提示被告举证责任及原告需补强的证据；不能确认的写【待核实：需核对原件】。
                """)
            }
        }
        if materials.contains(.timeline) {
            switch caseType {
            case .civil:
                tasks.append("""
                二、诉讼可视化 · 案件时间轴
                先输出按时间先后排序的 Markdown 表格，列包括：时间 | 事件 | 依据（证据文件） | 备注/争议点。时间无法确定的写【时间待核实】，不要猜测。随后输出“事实梳理”和“争议焦点”小节，指出证据之间或证据与案情描述之间的矛盾。
                """)
            case .criminal:
                tasks.append("""
                二、刑事诉讼可视化 · 程序与事实时间轴
                先输出按时间先后排序的 Markdown 表格，列包括：时间 | 事件/诉讼程序节点（如案发、报案、立案、拘留、逮捕、侦查终结、移送审查起诉、提起公诉、开庭、判决等，仅写材料中出现或可确认的节点） | 依据（证据文件） | 备注/争点。时间无法确定的写【时间待核实】。随后输出“事实还原”“控辩争议焦点”“量刑与程序情节”小节，并标明证据之间的矛盾与缺口。
                """)
            case .admin:
                tasks.append("""
                二、行政诉讼可视化 · 行政程序与事实时间轴
                先输出按时间先后排序的 Markdown 表格，列包括：时间 | 行政行为/程序节点（如申请、受理、调查、告知、听证、决定、送达、复议、起诉等，仅写材料中出现或可确认的节点） | 依据（证据文件） | 备注/争议点。时间无法确定的写【时间待核实】。随后输出“行政争议梳理”“原被告主张对比”“争议焦点”小节，并指出程序违法或证据不足之处。
                """)
            }
        }
        let userPrompt = """
        案件类型：\(caseLabel)
        律师提供的案情描述：
        \(facts.isEmpty ? "（律师未填写，请仅依据证据材料梳理，缺失信息标注待核实）" : facts)

        请输出以下内容：
        \(tasks.joined(separator: "\n\n"))

        证据材料：
        \(evidenceBlocks.joined(separator: "\n\n"))

        严格要求：只能依据以上证据材料和案情描述分析；证据记载、当事人陈述与你的推断必须区分；不得虚构证据、时间、金额、法条、罪名或案例；不能确认的内容统一标注【待核实：需核对原件】。使用简体中文，直接输出结果，不要寒暄。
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
        你是一名严谨的中国执业律师证据阅卷助手，负责整理证据材料、梳理案件事实、生成证据清单与诉讼可视化/时间轴，辅助律师进行案件分析。
        \(roleGuidance)
        绝不编造证据、事实、日期、金额、法条、罪名或案例；无法确认时必须标注【待核实：需核对原件】。
        输出使用规范 Markdown，内容精炼、可直接用于办案。
        """

            do {
                let reply = try await LLMClient().complete(
                    settings: settings,
                    system: systemPrompt,
                    user: userPrompt,
                    temperature: 0.2
                )
                guard reviewRunID == runID, !Task.isCancelled else { return }
                result = DocumentTextCleaner.clean(reply)
                if result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    result = reply
                }
                generating = false
                deepStatus = ""
                deepProgress = 0
                if result.isEmpty {
                    errorMessage = "模型没有返回阅卷结果，请重试。"
                }
            } catch {
                guard reviewRunID == runID, !Task.isCancelled else { return }
                generating = false
                deepStatus = ""
                deepProgress = 0
                errorMessage = "阅卷分析失败：\(error.localizedDescription)"
            }
        }
        reviewTask = task
    }
}
