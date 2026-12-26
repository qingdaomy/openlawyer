import SwiftUI
import AppKit
import OpenLawyerCore

struct EvidenceSkillRef: Codable, Hashable, Identifiable {
    var kind: String
    var refId: String
    var name: String
    var summary: String = ""
    var autoMatched: Bool?

    var id: String { "\(kind):\(refId)" }
}

struct EvidenceFollowUpEntry: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var question: String
    var createdAt: Date = Date()
}

struct EvidenceReviewRecord: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString
    var caseTypeRaw: String = EvidenceCaseType.civil.rawValue
    var materialTitles: [String] = []
    var facts: String = ""
    var evidenceContext: String = ""
    var result: String = ""
    var followUps: [EvidenceFollowUpEntry] = []
    var skillRefs: [EvidenceSkillRef]?
    var documentRTF: String?
    var versions: [EvidenceReviewVersion]?
    var documentFileName: String?
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// L0/L1/L2 证据总分账（旧记录可为空，新阅卷自动生成）
    var ledger: EvidenceLedger?
    /// 本地脱敏代号 -> 原文映射，只保存在本机
    var privacyMapping: [String: String]?
    var privacyRedacted: Bool?
    /// 法源与案例引用核验快照
    var legalSnapshot: LegalSourceSnapshot?
    /// 大案卷按卷蒸馏结果（L2 硬门禁 / L1 Map-Reduce / L0 总账）
    var volumeDistillation: VolumeDistillationResult?
    /// 电子数据治理摘要（全量脱敏入 SQLite，仅命中行进入 L2）
    var electronicSummary: ElectronicDataSummary?
    /// 从大案卷阅卷过程沉淀的本地自定义技能
    var learnedSkillID: String?
    var learnedSkillName: String?
    /// 本地 .lawmap 加密映射文件名（映射明文不写入阅卷 JSON）
    var privacyVaultFile: String?
    /// 旧字段（向后兼容）；当前版本仅本机本地处理 + 用户指定模型，无其他云端选项
    var visualPrivacyMode: String?
    /// 本案适用法域（国家/地区代码；旧记录为空时按中国大陆处理）
    var legalRegionCode: String?
    /// 与阅卷报告并列显示的律师代理意见（Word 可编辑，自动保存到工作目录）
    var opinion: EvidenceOpinionDocument? = nil

    var caseType: EvidenceCaseType {
        EvidenceCaseType(rawValue: caseTypeRaw) ?? .civil
    }

    var legalRegion: LegalRegion {
        LegalRegions.region(code: legalRegionCode ?? LegalRegions.currentCode)
    }

    var caseTypeTitle: String { caseType.title }

    var versionList: [EvidenceReviewVersion] { versions ?? [] }

    var latestVersion: EvidenceReviewVersion? { versionList.last }
}

enum EvidenceReviewStore {
    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/evidence-review.json")
    }

    static func load() -> EvidenceReviewRecord? {
        guard let data = try? Data(contentsOf: fileURL),
              let record = try? JSONDecoder().decode(EvidenceReviewRecord.self, from: data),
              !record.result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return record
    }

    static func save(_ record: EvidenceReviewRecord?) {
        guard let record else {
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(record)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // 本地保存失败不应影响当前窗口使用，内存中仍保留结果。
        }
    }
}

enum EvidenceReviewDocumentStore {
    static func defaultFileName(for record: EvidenceReviewRecord) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        return "证据阅卷报告-\(record.caseTypeTitle)-\(formatter.string(from: Date())).docx"
    }

    /// 让文档内容与格式自动适配，返回补充了初始版本/RTF 的记录。
    static func normalized(record: EvidenceReviewRecord) -> EvidenceReviewRecord {
        var updated = record
        if updated.versionList.isEmpty, !updated.result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let isMarkdown = updated.documentRTF == nil && MarkdownDocumentExporter.looksLikeMarkdown(updated.result)
            let attributed: NSAttributedString
            if let rtf = updated.documentRTF, let decoded = EvidenceDocumentRenderer.decodeRTF(rtf), decoded.length > 0 {
                attributed = decoded
            } else if isMarkdown {
                attributed = EvidenceDocumentRenderer.markdownAttributed(updated.result)
            } else {
                attributed = EvidenceDocumentRenderer.plainAttributed(updated.result)
            }
            let plain = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
            let finalText = plain.isEmpty ? updated.result : plain
            if updated.documentRTF == nil {
                updated.documentRTF = EvidenceDocumentRenderer.cleanRTF(from: attributed)
            }
            updated.result = finalText
            updated.versions = [
                EvidenceReviewVersion(
                    timestamp: updated.createdAt,
                    text: finalText,
                    summary: "AI 生成阅卷分析报告",
                    source: "generated",
                    changedRanges: []
                )
            ]
        }
        if updated.documentFileName == nil {
            updated.documentFileName = defaultFileName(for: updated)
        }
        return updated
    }

    @discardableResult
    static func syncWord(
        record: EvidenceReviewRecord,
        lawyerName: String,
        firmName: String,
        redRanges: [NSRange] = []
    ) -> URL? {
        WorkDocumentsFolder.prepare()
        let fileName = record.documentFileName ?? defaultFileName(for: record)
        let url = WorkDocumentsFolder.exports.appendingPathComponent(fileName)
        var exportBody = record.result
        if let snapshot = record.legalSnapshot, !snapshot.items.isEmpty {
            exportBody = snapshot.declaration + "\n\n---\n\n" + record.result
        }
        let ok = MarkdownDocumentExporter.writeWord(
            title: "证据阅卷报告",
            body: exportBody,
            lawyerName: lawyerName,
            firmName: firmName,
            to: url,
            redRanges: redRanges
        )
        if ok {
            DispatchQueue.main.async {
                WorkDocumentHistoryStore.shared.scanNow()
            }
            return url
        }
        return nil
    }
}

enum EvidenceReviewFollowUp {
    static let incrementalReminder = """
    【增量追加原则（最高优先级）】
    1. 本次是对现有《阅卷分析报告》的增量补充，不是重写全文。必须逐字保留原报告已有的全部标题、段落、编号、表格、句子与结论，并保持原有顺序；不得压缩、概括、合并、删减或改写未被要求修改的原有内容。
    2. 只允许两类改动：① 在合适位置新增律师本次要求的章节/表格/清单（可追加在报告末尾或对应章节之后）；② 对律师明确指定的局部内容做最小修改。其他内容原样保留。
    3. 如果律师要求“添加/补充/整理”时间轴、时间线、清单、表格等：必须真正新增对应结构化章节（如 `## 时间轴` + Markdown 表格：时间｜事件｜证据/依据｜备注/待核实），同时原报告全部内容必须完整保留，不得以新内容替换旧报告。
    4. 输出前必须自检：原报告的每一个一级/二级标题、表格和关键段落是否仍然全部存在？如有缺失立即补回。只有律师明确说“删除/只保留/重写全文”时才允许删除或重写。
    """

    static func systemPrompt(record: EvidenceReviewRecord, skillContext: String = "") -> String {
        let skills = skillContext.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
        你是一名严谨的法律证据阅卷助手（服务中国律师办理跨法域案件）。律师正在查看已生成的《阅卷分析报告》，并会继续追问、要求补充或修改内容。
        \(LegalRegions.promptRule(code: record.legalRegion.code))
        \(record.caseType.scopeRule)
        \(skills.isEmpty ? "" : "律师为本次阅卷选择的技能/专家规范如下，后续更新必须继续遵守：\n" + skills + "\n")
        你必须严格基于律师提供的证据材料、案情说明和现有阅卷报告进行更新，不得编造证据、人物、时间、金额、法条、案号、案例或裁判结论；无法确认处标注【待核实：需核对原件】。
        输出要求：只输出“原有报告全文（原样保留）+ 本次追问新增/修改内容”合并后的完整阅卷分析报告（简体中文 Markdown）；不要只输出差异片段，不要寒暄，不要解释过程。

        \(incrementalReminder)

        结构指令解析（必须严格执行）：
        1. 当律师要求“添加 / 增加 / 补充 / 整理 / 生成 / 列一条 / 做一份”时间轴、时间线、时间表、大事记、表格、清单、目录、对比表、争议焦点、证据清单、待核实清单等结构化内容时，必须在完整报告中真正新增或完善对应的结构化章节与组件（Markdown 标题 + 表格或分条列表），并保留原有全部内容；不得只把原文改写成按时间顺序叙述的段落，也不得声称已添加却未输出对应结构化内容。
        2. 当律师要求时间轴/时间线/时间线索时：必须新增 `## 时间轴`（或 `## 时间线索`）章节，使用 Markdown 表格（列：时间｜事件｜证据/依据｜备注/待核实），按时间先后逐项列出材料中可确认的时间节点；时间不确定的写【时间待核实】。不得用散文式顺序描述替代时间轴表格，更不得删除原报告其他章节。
        3. 追问中出现“给一个时间……”“整理清楚一点”等口语表达时，要结合上下文识别其真实结构需求（如时间轴、时间线、清单、表格），并落到对应的结构化章节与可读格式中。
        """
    }

    /// 判断是否为追加型请求（仅新增章节/表格/清单，不要求修改或删除原文）。
    static func isAdditiveRequest(_ question: String) -> Bool {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let additiveWords = ["添加", "增加", "追加", "补充", "新增", "加一个", "加个", "加上", "再列", "列一个", "列一条", "整理出", "整理一下", "梳理", "整理", "归纳", "列出", "给出", "附上", "做一个", "做一份"]
        let modifyWords = ["修改", "改写", "重写", "调整", "删除", "删掉", "只保留", "只留下", "精简", "压缩", "展开", "缩短", "改一下", "重新整理全文"]
        guard additiveWords.contains(where: { q.contains($0) }) else { return false }
        guard !modifyWords.contains(where: { q.contains($0) }) else { return false }
        return true
    }

    static func additiveSystemPrompt(record: EvidenceReviewRecord, skillContext: String = "") -> String {
        let skills = skillContext.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
        你是一名严谨的法律证据阅卷助手（服务中国律师办理跨法域案件）。律师希望在现有《阅卷分析报告》中追加新的章节/表格/清单。
        \(LegalRegions.promptRule(code: record.legalRegion.code))
        \(record.caseType.scopeRule)
        \(skills.isEmpty ? "" : "律师为本次阅卷选择的技能/专家规范如下，请继续遵守：\n" + skills + "\n")
        本次为【纯追加模式】：
        1. 只输出律师本次要求新增的章节内容（简体中文 Markdown，从新章节标题开始），不要输出原报告全文，不要重复、改写或删减原报告的任何内容；系统会自动把你的输出追加到原报告全文之后。
        2. 不得编造证据、人物、时间、金额、法条、案号、案例或裁判结论；无法确认处标注【待核实：需核对原件】。
        3. 如果要求添加时间轴/时间线：只输出 `## 时间轴`（或 `## 时间线索`）及 Markdown 表格（时间｜事件｜证据/依据｜备注/待核实），不要解释过程，不要寒暄。
        """
    }

    static func additiveUserPrompt(record: EvidenceReviewRecord, question: String) -> String {
        let skills = (record.skillRefs ?? []).map(\.name).joined(separator: "、")
        return """
        适用法域：\(record.legalRegion.name)（\(record.legalRegion.legalSystem)）
        案件类型：\(record.caseTypeTitle)
        已选材料：\(record.materialTitles.joined(separator: " · "))\(skills.isEmpty ? "" : "\n已选技能/专家：\(skills)")

        律师案情说明：
        \(record.facts.isEmpty ? "（未填写额外说明）" : String(record.facts.prefix(4000)))

        现有阅卷分析报告（仅供理解结构与事实，不要重复输出）：
        \(String(record.result.prefix(30_000)))

        证据材料摘录：
        \(String(record.evidenceContext.prefix(25_000)))

        律师本次追问 / 追加要求：
        \(question)

        请只输出需要追加的新章节/表格内容（Markdown），不要输出原报告，不要解释。
        """
    }

    static func userPrompt(record: EvidenceReviewRecord, question: String) -> String {
        let skills = (record.skillRefs ?? []).map(\.name).joined(separator: "、")
        return """
        适用法域：\(record.legalRegion.name)（\(record.legalRegion.legalSystem)）
        案件类型：\(record.caseTypeTitle)
        已选材料：\(record.materialTitles.joined(separator: " · "))\(skills.isEmpty ? "" : "\n已选技能/专家：\(skills)")

        律师案情说明：
        \(record.facts.isEmpty ? "（未填写额外说明）" : String(record.facts.prefix(4000)))

        现有阅卷分析报告：
        \(String(record.result.prefix(30_000)))

        证据材料摘录：
        \(String(record.evidenceContext.prefix(25_000)))

        律师本次追问 / 修改要求：
        \(question)

        请按本次追问更新完整阅卷分析报告，并严格保持\(record.caseTypeTitle)的案件类型边界。
        请记住：原报告全文必须原样保留，只追加或最小修改本次追问要求的内容；如要求时间轴/时间线/清单/表格等结构化内容，必须实际新增对应章节和 Markdown 表格/列表，不得删除原有章节。
        """
    }
}

@MainActor
final class EvidenceReviewWindowPresenter: NSObject, NSWindowDelegate {
    static let shared = EvidenceReviewWindowPresenter()
    private var windows: [String: NSWindow] = [:]
    private let key = "evidence-review-summary"

    func open(app: AppState) {
        if let existing = windows[key] {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let root = EvidenceReviewWindowView()
            .environmentObject(app)
        let hosting = NSHostingView(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1580, height: 920),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "阅卷分析汇总"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 1120, height: 640)
        window.contentView = hosting
        window.delegate = self
        window.center()
        windows[key] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        guard let window = windows.removeValue(forKey: key) else { return }
        window.delegate = nil
        window.close()
    }

    /// 关闭阅卷汇总窗口并返回上一页（阅卷页），保留案卷文件与原始提示词，便于律师继续补充或修改问题描述。
    func returnToPrevious(app: AppState) {
        let panel = windows[key]
        let mainCandidates = NSApp.windows.filter { window in
            window !== panel && !(window is NSPanel) && window.canBecomeMain
        }
        if app.section != .practice {
            // 只有主窗口已离开办案页时才切回阅卷页；若本来就在阅卷页，保持现有 @State，
            // 不重建 EvidenceReadingView，避免清空已选文件和案情提示词。
            app.section = .practice
            app.practiceRequest = "evidence"
        }
        close()
        NSApp.activate(ignoringOtherApps: true)
        let target = mainCandidates.first(where: { $0.isVisible }) ?? mainCandidates.first
        target?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        windows = windows.filter { $0.value !== window }
    }
}

struct EvidenceReviewWindowView: View {
    @EnvironmentObject var app: AppState
    @State private var question = ""
    @State private var draftText = ""
    @State private var editorSourceText = ""
    @State private var editorSourceRTF: String?
    @State private var editorSourceIsMarkdown = false
    @State private var baselineText = ""
    @State private var reloadToken = UUID().uuidString
    @State private var loadedRecordID: String?
    @State private var loadedRecordUpdatedAt: Date?
    @State private var editRevision = 0
    @State private var savedRevision = 0
    @State private var showVersionHistory = false
    @State private var activeSectionID: String?
    @State private var statusMessage = ""
    @State private var showDocumentDrafting = false
    @State private var showRevisionView = false
    @State private var showLedgerSheet = false
    @State private var revisionRTF: String?
    @State private var revisionToken = UUID().uuidString
    @State private var editorBridge = EvidenceEditorBridge()
    @State private var opinionText = ""
    @State private var opinionBaselineText = ""
    @State private var opinionSourceText = ""
    @State private var opinionSourceRTF: String?
    @State private var opinionReloadToken = UUID().uuidString
    @State private var opinionBridge = EvidenceEditorBridge()
    @State private var opinionLoadedID: String?
    @State private var opinionLoadedUpdatedAt: Date?
    @State private var opinionSaveTask: Task<Void, Never>?
    @State private var showOpinionPrompt = false
    @State private var opinionPromptText = ""
    @State private var opinionPromptExcerpt = ""
    @State private var opinionPromptIsRevision = false

    var body: some View {
        Group {
            if let record = app.evidenceReview, !record.result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(spacing: 0) {
                    header(record)
                    Divider().overlay(Theme.border)
                    HStack(spacing: 0) {
                        editorArea(record)
                        Divider().overlay(Theme.border)
                        opinionArea(record)
                        Divider().overlay(Theme.border)
                        rightAnalysisPanel(record)
                    }
                }
                .sheet(isPresented: $showOpinionPrompt) {
                    EvidenceOpinionPromptSheet(
                        excerpt: opinionPromptExcerpt,
                        isRevision: opinionPromptIsRevision,
                        prompt: $opinionPromptText
                    ) { text in
                        if opinionPromptIsRevision {
                            app.generateEvidenceOpinion(instruction: text, selectedText: opinionPromptExcerpt, isRevision: true)
                        } else {
                            let instruction = text.isEmpty ? record.facts : text
                            app.generateEvidenceOpinion(instruction: instruction, selectedText: nil, isRevision: false)
                        }
                    }
                    .environmentObject(app)
                }
                .sheet(isPresented: $showDocumentDrafting) {
                    DocumentDraftingSheet(reviewRecord: app.evidenceReview ?? record)
                        .environmentObject(app)
                }
                .sheet(isPresented: $showLedgerSheet) {
                    EvidenceLedgerSheetView(record: app.evidenceReview ?? record)
                        .environmentObject(app)
                }
                .onAppear {
                    if loadedRecordID != record.id || loadedRecordUpdatedAt != record.updatedAt {
                        loadRecord(record)
                    }
                    if opinionLoadedID != record.opinion?.id || opinionLoadedUpdatedAt != record.opinion?.updatedAt {
                        loadOpinion(record)
                    }
                }
                .onChange(of: app.evidenceReview?.updatedAt) { _, _ in
                    guard let latest = app.evidenceReview else { return }
                    if latest.id != loadedRecordID || latest.updatedAt != loadedRecordUpdatedAt {
                        loadRecord(latest)
                    }
                }
                .onChange(of: app.evidenceReview?.id) { _, _ in
                    guard let latest = app.evidenceReview else { return }
                    loadRecord(latest)
                    loadOpinion(latest)
                }
                .onChange(of: app.evidenceReview?.opinion?.updatedAt) { _, _ in
                    guard let latest = app.evidenceReview else { return }
                    if opinionLoadedID != latest.opinion?.id || opinionLoadedUpdatedAt != latest.opinion?.updatedAt {
                        loadOpinion(latest)
                    }
                }
                .task(id: record.id) {
                    while !Task.isCancelled {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        guard !Task.isCancelled else { return }
                        await app.syncEvidenceOpinionFromDiskIfChanged(recordID: record.id)
                    }
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .scaledFont(size: 28, weight: .light)
                        .foregroundStyle(Theme.muted)
                    Text("还没有阅卷结果")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("在证据阅卷中完成阅卷后，这里会保留阅卷分析汇总。")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
            }
        }
        .frame(minWidth: 1040, minHeight: 640)
        .background(Theme.bg)
    }

    private func header(_ record: EvidenceReviewRecord) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                EvidenceReviewWindowPresenter.shared.returnToPrevious(app: app)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .scaledFont(size: 10, weight: .semibold)
                    Text("返回阅卷页")
                        .scaledFont(size: 11.5, weight: .medium)
                }
            }
            .buttonStyle(GhostButtonStyle())
            .help("关闭阅卷汇总窗口，返回阅卷页继续补充或修改问题描述（保留当前案卷材料和提示词）")
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accent.opacity(0.14))
                Image(systemName: "doc.text.magnifyingglass")
                    .scaledFont(size: 16, weight: .semibold)
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 38, height: 38)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("阅卷分析汇总")
                        .scaledFont(size: 15.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(record.caseTypeTitle)
                        .scaledMono(8.5)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.accent.opacity(0.12)))
                        .foregroundStyle(Theme.accent)
                    Text("\(record.legalRegion.flag) \(record.legalRegion.shortName)")
                        .scaledMono(8.5)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.teal.opacity(0.12)))
                        .foregroundStyle(Theme.teal)
                    Text("第 \(max(1, record.versionList.count)) 版")
                        .scaledMono(8.5)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.panelAlt))
                        .foregroundStyle(Theme.secondary)
                    if isDirty(record) {
                        Text("未保存")
                            .scaledMono(8.5)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.amber.opacity(0.16)))
                            .foregroundStyle(Theme.amber)
                    }
                }
                Text("\(record.materialTitles.joined(separator: " · ")) · \(record.updatedAt.formatted(date: .abbreviated, time: .shortened)) · \(draftText.count) 字")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                showLedgerSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "books.vertical.fill")
                        .scaledFont(size: 10.5, weight: .semibold)
                    Text("证据总分账")
                        .scaledFont(size: 11, weight: .medium)
                    if let ledger = record.ledger {
                        Text("\(ledger.audit.coveragePercent)%")
                            .scaledMono(8)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill((ledger.audit.issueCount == 0 ? Theme.green : Theme.amber).opacity(0.16)))
                            .foregroundStyle(ledger.audit.issueCount == 0 ? Theme.green : Theme.amber)
                    }
                }
            }
            .buttonStyle(GhostButtonStyle())
            .help("查看 L0/L1/L2 证据总分账、对账审计、法源核验并导出 Excel 总台账")
            Button("复制文本") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(draftText, forType: .string)
                app.showToast("阅卷结果已复制")
            }
            .buttonStyle(GhostButtonStyle())
            Button("导出 PDF") {
                app.exportPDF(title: "证据阅卷报告", body: draftText)
            }
            .buttonStyle(GhostButtonStyle())
            Button("导出 Word") {
                app.exportWord(title: "证据阅卷报告", body: draftText, redRanges: currentRedRanges(record))
            }
            .buttonStyle(GhostButtonStyle())
            Button {
                showDocumentDrafting = true
            } label: {
                Label("起草文书", systemImage: "doc.badge.plus")
            }
            .buttonStyle(PrimaryButtonStyle())
            .help("选择文书模板，基于本次阅卷分析直接起草起诉状、代理词、质证意见、律师函等文书")
            Button("保存版本") {
                saveCurrentVersion(record)
            }
            .buttonStyle(GhostButtonStyle())
            .disabled(!isDirty(record))
            .help("保存为新的版本，红色标出修改内容，并自动同步到工作文档版本历史")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Theme.panel)
    }

    private func editorArea(_ record: EvidenceReviewRecord) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    toolbarButton("arrow.uturn.backward", help: "撤销") { editorBridge.undo() }
                    toolbarButton("arrow.uturn.forward", help: "重做") { editorBridge.redo() }
                    Divider().frame(height: 16).overlay(Theme.border)
                    toolbarButton("bold", help: "加粗") { editorBridge.toggleBold() }
                    toolbarButton("italic", help: "斜体") { editorBridge.toggleItalic() }
                    toolbarButton("underline", help: "下划线") { editorBridge.toggleUnderline() }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt))

                HStack(spacing: 8) {
                    legendItem("新增", color: EvidenceColor.addedText)
                    legendItem("修改", color: EvidenceColor.changedText)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(EvidenceColor.deletedText)
                            .frame(width: 7, height: 7)
                        Text("删除")
                            .scaledFont(size: 10)
                            .strikethrough(true, color: EvidenceColor.deletedText)
                            .foregroundStyle(EvidenceColor.deletedText)
                    }
                    .help("删除的内容在「修订对比」视图中以灰色删除线显示")
                }

                if !statusMessage.isEmpty {
                    Text(statusMessage)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.green)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    toggleRevisionView()
                } label: {
                    Label(showRevisionView ? "返回编辑" : "修订对比", systemImage: showRevisionView ? "square.and.pencil" : "rectangle.2.swap")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                .help("修订对比：灰色删除线=删除内容，绿色=新增内容，红色=修改内容")
                Button {
                    showVersionHistory.toggle()
                } label: {
                    Label("版本记录（\(record.versionList.count)）", systemImage: "clock.arrow.circlepath")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                .popover(isPresented: $showVersionHistory, arrowEdge: .bottom) {
                    versionHistoryPopover(app.evidenceReview ?? record)
                        .environmentObject(app)
                }
                .help("查看历史版本、恢复版本；当前版本与修改内容会保存在本机并同步到工作文档")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.panel)

            Divider().overlay(Theme.border)

            if showRevisionView {
                EvidenceReadOnlyDocumentView(
                    rtfBase64: revisionRTF,
                    fallbackText: draftText,
                    reloadToken: revisionToken
                )
            } else {
                EvidenceDocumentEditor(
                    text: $draftText,
                    baselineText: baselineText,
                    sourceText: editorSourceText,
                    sourceRTF: editorSourceRTF,
                    isMarkdownSource: editorSourceIsMarkdown,
                    reloadToken: reloadToken,
                    bridge: editorBridge,
                    onEdit: {
                        editRevision += 1
                        statusMessage = ""
                    }
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func legendItem(_ text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text)
                .scaledFont(size: 10)
                .foregroundStyle(Theme.secondary)
        }
    }

    private func toggleRevisionView() {
        if showRevisionView {
            showRevisionView = false
            return
        }
        let cleanRTF = editorBridge.cleanRTF()
        if let cleanRTF {
            editorSourceText = draftText
            editorSourceRTF = cleanRTF
            editorSourceIsMarkdown = false
        }
        revisionRTF = editorBridge.redlineRTF(old: baselineText, new: draftText)
            ?? EvidenceDocumentRenderer.cleanRTF(from: EvidenceDocumentRenderer.plainAttributed(draftText))
        revisionToken = UUID().uuidString
        showRevisionView = true
    }

    private func toolbarButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .scaledFont(size: 11, weight: .semibold)
                .foregroundStyle(Theme.secondary)
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func versionHistoryPopover(_ record: EvidenceReviewRecord) -> some View {
        let versions = record.versionList
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath")
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                Text("版本管理")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("\(versions.count) 个版本")
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button {
                    showVersionHistory = false
                } label: {
                    Image(systemName: "xmark")
                        .scaledFont(size: 10, weight: .semibold)
                        .foregroundStyle(Theme.muted)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            Divider().overlay(Theme.border)
            if versions.isEmpty {
                Text("保存后会自动生成版本快照")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.muted)
                    .padding(14)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(Array(versions.enumerated().reversed()), id: \.element.id) { index, version in
                            versionCard(version, number: index + 1, total: versions.count, record: record)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(width: 330, height: 520)
        .background(Theme.bg)
    }

    private func versionCard(_ version: EvidenceReviewVersion, number: Int, total: Int, record: EvidenceReviewRecord) -> some View {
        let isLatest = number == total
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("第 \(number) 版")
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text(version.sourceLabel)
                    .scaledMono(8)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(isLatest ? Theme.accent.opacity(0.14) : Theme.panelAlt))
                    .foregroundStyle(isLatest ? Theme.accent : Theme.secondary)
                if isLatest {
                    Text("当前")
                        .scaledMono(8)
                        .foregroundStyle(Theme.green)
                }
                Spacer()
            }
            Text(version.timestamp.formatted(date: .abbreviated, time: .shortened))
                .scaledMono(8.5)
                .foregroundStyle(Theme.muted)
            if !version.summary.isEmpty {
                Text(version.summary)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 7) {
                Text("\(version.text.count) 字")
                    .scaledMono(8)
                    .foregroundStyle(Theme.muted)
                if version.changedCount > 0 {
                    Text("修改 \(version.changedCount) 字（红色）")
                        .scaledMono(8)
                        .foregroundStyle(EvidenceColor.changedText)
                }
                Spacer()
                if !isLatest {
                    Button("恢复") {
                        restoreVersion(version, number: number, record: record)
                    }
                    .buttonStyle(.plain)
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                    .help("把此版本恢复为新的当前版本，原版本仍保留在版本记录中")
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isLatest ? Theme.accent.opacity(0.06) : Theme.bg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(isLatest ? Theme.accent.opacity(0.35) : Theme.border, lineWidth: 1)
        )
    }

    // MARK: - 中部右侧：律师代理意见（与阅卷报告并列，Word 可编辑并自动保存）

    private func opinionArea(_ record: EvidenceReviewRecord) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.purple.opacity(0.14))
                    Image(systemName: "doc.text.fill")
                        .scaledFont(size: 11, weight: .semibold)
                        .foregroundStyle(Theme.purple)
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text("律师代理意见")
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(record.opinion?.fileName.map { "Word：\($0)" } ?? "自动保存到工作目录 · 可直接编辑")
                        .scaledFont(size: 9)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if app.evidenceOpinionGenerating {
                    ProgressView().controlSize(.mini)
                }
                Button(app.evidenceOpinionGenerating ? "生成中…" : (opinionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "生成代理意见" : "重新生成")) {
                    opinionPromptExcerpt = ""
                    opinionPromptIsRevision = false
                    opinionPromptText = ""
                    showOpinionPrompt = true
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(app.evidenceOpinionGenerating)
                .help("基于阅卷分析报告生成/重新生成《律师代理意见》，自动保存到工作目录 Word")
                Button("选中追问") {
                    let selected = opinionBridge.selectedText()
                    guard !selected.isEmpty else {
                        app.showToast("请先在左侧代理意见中选中需要修改的文字")
                        return
                    }
                    opinionPromptExcerpt = selected
                    opinionPromptIsRevision = true
                    opinionPromptText = ""
                    showOpinionPrompt = true
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(app.evidenceOpinionGenerating || opinionText.isEmpty)
                .help("在代理意见中选中文字（也可右键选择“用选中内容追问修改…”），输入追加提示词后只修改选中部分")
                if let fileName = record.opinion?.fileName {
                    Button("打开 Word") {
                        let url = EvidenceOpinionStore.fileURL(for: record, fileName: fileName)
                        if FileManager.default.fileExists(atPath: url.path) { NSWorkspace.shared.open(url) }
                    }
                    .buttonStyle(GhostButtonStyle())
                    .help("用 Word 打开代理意见；外部编辑保存后应用会自动检测并更新")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Theme.panel)
            Divider().overlay(Theme.border)
            if app.evidenceOpinionGenerating || !app.evidenceOpinionStatus.isEmpty || app.evidenceOpinionError != nil {
                VStack(alignment: .leading, spacing: 3) {
                    if app.evidenceOpinionGenerating {
                        ProgressView(value: 0.55).tint(Theme.purple)
                    }
                    if let error = app.evidenceOpinionError, !error.isEmpty {
                        Text(error).scaledFont(size: 9.5).foregroundStyle(Theme.red)
                    } else if !app.evidenceOpinionStatus.isEmpty {
                        Text(app.evidenceOpinionStatus).scaledFont(size: 9.5).foregroundStyle(Theme.green).lineLimit(2)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.panelAlt.opacity(0.5))
                Divider().overlay(Theme.border)
            }
            if opinionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !app.evidenceOpinionGenerating {
                VStack(spacing: 10) {
                    Image(systemName: "doc.badge.plus")
                        .scaledFont(size: 26, weight: .light)
                        .foregroundStyle(Theme.muted)
                    Text("还没有代理意见")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(Theme.secondary)
                    Text("点击「生成代理意见」，基于左侧阅卷报告起草；生成后在此与报告并列显示、可直接编辑，并自动保存为工作目录 Word。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2.5)
                        .padding(.horizontal, 18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                EvidenceDocumentEditor(
                    text: $opinionText,
                    baselineText: opinionBaselineText,
                    sourceText: opinionSourceText,
                    sourceRTF: opinionSourceRTF,
                    isMarkdownSource: false,
                    reloadToken: opinionReloadToken,
                    bridge: opinionBridge,
                    onEdit: {
                        scheduleOpinionSave(recordID: record.id)
                    },
                    onAskSelection: { selected in
                        guard !app.evidenceOpinionGenerating else { return }
                        opinionPromptExcerpt = selected
                        opinionPromptIsRevision = true
                        opinionPromptText = ""
                        showOpinionPrompt = true
                    }
                )
            }
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .scaledFont(size: 8.5)
                    .foregroundStyle(Theme.muted)
                Text("选中文字右键或点「选中追问」可追加提示词；编辑自动保存到工作目录；外部 Word 保存后自动同步")
                    .scaledFont(size: 8.5)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Theme.panel)
        }
        .frame(minWidth: 390, idealWidth: 480, maxWidth: 620)
        .background(Theme.bg)
    }

    private func scheduleOpinionSave(recordID: String) {
        opinionSaveTask?.cancel()
        let text = opinionText
        let rtf = opinionBridge.cleanRTF()
        opinionSaveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled else { return }
            app.saveEvidenceOpinionDraft(recordID: recordID, text: text, rtfBase64: rtf)
        }
    }

    private func loadOpinion(_ record: EvidenceReviewRecord) {
        let opinion = record.opinion
        opinionText = opinion?.text ?? ""
        opinionBaselineText = opinion?.text ?? ""
        opinionSourceText = opinion?.text ?? ""
        opinionSourceRTF = opinion?.rtfBase64
        opinionReloadToken = UUID().uuidString
        opinionLoadedID = opinion?.id
        opinionLoadedUpdatedAt = opinion?.updatedAt
    }

    // MARK: - 右侧：段落分析与跳转 + 底部追问

    private func rightAnalysisPanel(_ record: EvidenceReviewRecord) -> some View {
        VStack(spacing: 0) {
            paragraphAnalysisPanel(record)
            Divider().overlay(Theme.border)
            followUpBox(record)
        }
        .frame(width: 330)
        .background(Theme.panel)
    }

    private func paragraphAnalysisPanel(_ record: EvidenceReviewRecord) -> some View {
        let changed = currentRedRanges(record)
        let sections = EvidenceDocumentAnalyzer.sections(from: draftText, changedRanges: changed)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.accent.opacity(0.13))
                    Image(systemName: "list.bullet.indent")
                        .scaledFont(size: 11, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text("段落分析与跳转")
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("点击段落可快速定位左侧 Word 对应内容")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Text("\(sections.count) 节")
                    .scaledMono(8.5)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.panelAlt))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            Divider().overlay(Theme.border)
            if sections.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "list.bullet.rectangle")
                        .scaledFont(size: 24, weight: .light)
                        .foregroundStyle(Theme.muted)
                    Text("暂无段落分析")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(Theme.secondary)
                    Text("左侧文档有正文后，这里会自动按章节/段落生成要点总结与快速跳转目录。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(sections) { section in
                            sectionSummaryRow(section)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }

    private func sectionSummaryRow(_ section: EvidenceSectionSummary) -> some View {
        let isActive = activeSectionID == section.id
        return Button {
            activeSectionID = section.id
            editorBridge.jump(toSection: section.range, anchor: section.anchorRange)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 6) {
                    Text("\(section.index)")
                        .scaledMono(8)
                        .foregroundStyle(isActive ? Theme.onAccent : Theme.accent)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(isActive ? Theme.accent : Theme.accent.opacity(0.12)))
                    Text(section.title)
                        .scaledFont(size: 11.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if section.hasChanges {
                        Text("已修改")
                            .scaledMono(7.5)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(EvidenceColor.changedText.opacity(0.12)))
                            .foregroundStyle(EvidenceColor.changedText)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: isActive ? "location.fill" : "arrow.turn.down.right")
                        .scaledFont(size: 9, weight: .semibold)
                        .foregroundStyle(isActive ? Theme.accent : Theme.muted)
                        .padding(.top, 2)
                }
                Text(section.summary)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(2.5)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 7) {
                    Text("第 \(section.paragraphCount) 段 · \(section.charCount) 字")
                        .scaledMono(8)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if isActive {
                        Text("当前定位")
                            .scaledMono(8)
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isActive ? Theme.accent.opacity(0.09) : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(isActive ? Theme.accent.opacity(0.45) : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help("点击跳转到左侧文档对应段落")
    }

    private func followUpBox(_ record: EvidenceReviewRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "text.bubble.fill")
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                Text("继续追问并更新阅卷结果")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                if app.evidenceFollowUpRunning {
                    HStack(spacing: 4) {
                        ProgressView().controlSize(.mini)
                        Text("\(Int((min(1, max(0, app.evidenceFollowUpProgress)) * 100).rounded()))%")
                            .scaledMono(9)
                            .foregroundStyle(Theme.accent)
                    }
                } else if !record.followUps.isEmpty {
                    Text("\(record.followUps.count) 条追问记录")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
            }

            if app.evidenceFollowUpRunning || !app.evidenceFollowUpCurrentQuestion.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: app.evidenceFollowUpRunning ? "hourglass.circle.fill" : "exclamationmark.circle.fill")
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(app.evidenceFollowUpRunning ? Theme.accent : Theme.amber)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.evidenceFollowUpRunning ? "正在处理你的追问" : "追问未完成")
                                .scaledFont(size: 9.5, weight: .semibold)
                                .foregroundStyle(app.evidenceFollowUpRunning ? Theme.accent : Theme.amber)
                            Text(app.evidenceFollowUpCurrentQuestion)
                                .scaledFont(size: 10.5, weight: .medium)
                                .foregroundStyle(Theme.text)
                                .lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    if app.evidenceFollowUpRunning {
                        ProgressView(value: min(1, max(0, app.evidenceFollowUpProgress)))
                            .tint(Theme.accent)
                        Text(app.evidenceFollowUpStatus.isEmpty ? "正在根据追问更新阅卷结果…" : app.evidenceFollowUpStatus)
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accent.opacity(0.06)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.accent.opacity(0.2), lineWidth: 1))
            }

            if !record.followUps.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("已完成的追问")
                            .scaledFont(size: 9.5, weight: .semibold)
                            .foregroundStyle(Theme.secondary)
                        Spacer()
                        Text("按时间倒序 · 问题全文保留")
                            .scaledMono(8)
                            .foregroundStyle(Theme.muted)
                    }
                    ScrollView {
                        VStack(spacing: 4) {
                            ForEach(record.followUps.reversed()) { entry in
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "checkmark.circle.fill")
                                        .scaledFont(size: 9.5)
                                        .foregroundStyle(Theme.green)
                                        .padding(.top, 1)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(entry.question)
                                            .scaledFont(size: 10)
                                            .foregroundStyle(Theme.text)
                                            .lineSpacing(2)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Text(entry.createdAt.formatted(date: .abbreviated, time: .shortened))
                                            .scaledMono(8)
                                            .foregroundStyle(Theme.muted)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.bg))
                                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.border.opacity(0.75), lineWidth: 1))
                            }
                        }
                    }
                    .frame(maxHeight: 96)
                }
            }

            TextField("请输入你对报告的追问或修改要求，AI 会保留原文并追加更新…", text: $question, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(3...6)
                .onSubmit { sendFollowUp(record) }
            HStack(alignment: .center, spacing: 8) {
                if isDirty(record) {
                    Text("当前文档有未保存修改，请先保存版本后再追问，避免修改被覆盖。")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.amber)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("追问采用追加合并：完整保留原报告，仅增加或最小修改本次要求的内容")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button(app.evidenceFollowUpRunning ? "更新中…" : "追问并更新") {
                    sendFollowUp(record)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(app.evidenceFollowUpRunning || isDirty(record) || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let error = app.evidenceFollowUpError, !error.isEmpty {
                Text(error)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(Theme.panel)
    }

    // MARK: - State helpers

    private func isDirty(_ record: EvidenceReviewRecord) -> Bool {
        let latest = record.latestVersion?.text ?? record.result
        return draftText != latest || editRevision != savedRevision
    }

    private func currentRedRanges(_ record: EvidenceReviewRecord) -> [NSRange] {
        EvidenceDocumentRenderer.changedRanges(from: baselineText, to: draftText)
    }

    private func loadRecord(_ record: EvidenceReviewRecord) {
        let normalized = EvidenceReviewDocumentStore.normalized(record: record)
        if normalized != record {
            loadedRecordUpdatedAt = normalized.updatedAt
            app.saveEvidenceReview(normalized)
        }
        draftText = normalized.result
        editorSourceText = normalized.result
        editorSourceRTF = normalized.documentRTF
        editorSourceIsMarkdown = normalized.documentRTF == nil && MarkdownDocumentExporter.looksLikeMarkdown(normalized.result)
        let versions = normalized.versionList
        baselineText = versions.count >= 2 ? versions[versions.count - 2].text : ""
        reloadToken = UUID().uuidString
        loadedRecordID = normalized.id
        loadedRecordUpdatedAt = normalized.updatedAt
        editRevision = 0
        savedRevision = 0
        statusMessage = ""
        showRevisionView = false
        activeSectionID = EvidenceDocumentAnalyzer.sections(from: normalized.result).first?.id
    }

    private func saveCurrentVersion(_ record: EvidenceReviewRecord) {
        let latest = record.latestVersion?.text ?? record.result
        guard draftText != latest || editRevision != savedRevision else {
            app.showToast("文档没有修改")
            return
        }
        let rtf = editorBridge.cleanRTF()
            ?? EvidenceDocumentRenderer.cleanRTF(from: EvidenceDocumentRenderer.plainAttributed(draftText))
        let summary = draftText == latest ? "调整文档格式并保存" : "律师编辑并保存"
        commitVersion(record: record, text: draftText, rtfBase64: rtf, source: "manual", summary: summary, reloadEditor: false)
    }

    private func restoreVersion(_ version: EvidenceReviewVersion, number: Int, record: EvidenceReviewRecord) {
        let attributed = EvidenceDocumentRenderer.plainAttributed(version.text)
        let rtf = EvidenceDocumentRenderer.cleanRTF(from: attributed)
        let summary = "恢复到第 \(number) 版（\(version.sourceLabel)）"
        commitVersion(record: app.evidenceReview ?? record, text: version.text, rtfBase64: rtf, source: "restored", summary: summary, reloadEditor: true)
    }

    private func commitVersion(
        record: EvidenceReviewRecord,
        text: String,
        rtfBase64: String?,
        source: String,
        summary: String,
        reloadEditor: Bool
    ) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            app.showToast("文档内容为空，无法保存")
            return
        }
        let versions = record.versionList
        let previousText = versions.last?.text ?? ""
        let ranges = EvidenceDocumentRenderer.storedRanges(from: previousText, to: text)
        var updated = record
        var nextVersions = versions
        let version = EvidenceReviewVersion(
            timestamp: Date(),
            text: text,
            summary: summary,
            source: source,
            changedRanges: ranges
        )
        nextVersions.append(version)
        updated.versions = nextVersions
        updated.result = text
        updated.documentRTF = rtfBase64
            ?? EvidenceDocumentRenderer.cleanRTF(from: EvidenceDocumentRenderer.plainAttributed(text))
        updated.updatedAt = Date()
        if updated.documentFileName == nil {
            updated.documentFileName = EvidenceReviewDocumentStore.defaultFileName(for: updated)
        }
        let syncedURL = EvidenceReviewDocumentStore.syncWord(
            record: updated,
            lawyerName: app.settings.lawyerName,
            firmName: app.settings.firmName,
            redRanges: ranges.map(\.nsRange)
        )

        loadedRecordUpdatedAt = updated.updatedAt
        loadedRecordID = updated.id
        app.saveEvidenceReview(updated)
        baselineText = previousText
        savedRevision = editRevision
        statusMessage = syncedURL == nil ? "已保存第 \(nextVersions.count) 版（工作文档同步失败）" : "已保存第 \(nextVersions.count) 版并同步到工作文档"
        app.showToast(syncedURL == nil ? "版本已保存，但同步 Word 到工作文档失败" : "已保存并生成新版本（红色为修改内容）")

        if reloadEditor {
            draftText = text
            editorSourceText = text
            editorSourceRTF = updated.documentRTF
            editorSourceIsMarkdown = false
            reloadToken = UUID().uuidString
            editRevision = 0
            savedRevision = 0
            showRevisionView = false
            activeSectionID = EvidenceDocumentAnalyzer.sections(from: text).first?.id
        } else {
            editorSourceText = text
            editorSourceRTF = updated.documentRTF
            editorSourceIsMarkdown = false
        }
    }

    private func sendFollowUp(_ record: EvidenceReviewRecord) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isDirty(record) else { return }
        question = ""
        app.followUpEvidenceReview(question: trimmed)
    }
}

private enum EvidenceColor {
    static let addedText = Color(red: 0.08, green: 0.56, blue: 0.28)
    static let changedText = Color(red: 0.82, green: 0.08, blue: 0.08)
    static let deletedText = Color(red: 0.46, green: 0.48, blue: 0.52)
}

struct EvidenceSkillPickerSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Binding var selected: [EvidenceSkillRef]

    enum Tab: String, CaseIterable, Identifiable {
        case skill = "技能"
        case expert = "专家"
        case custom = "我的技能"
        var id: String { rawValue }
    }

    @State private var tab: Tab = .skill
    @State private var query = ""

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var skills: [LegalSkill] {
        LegalSkillLibrary.searchSkills(trimmedQuery)
    }

    private var experts: [LegalExpert] {
        LegalSkillLibrary.searchExperts(trimmedQuery)
    }

    private var customSkills: [CustomSkill] {
        let q = trimmedQuery.lowercased()
        guard !q.isEmpty else { return app.customSkills }
        return app.customSkills.filter {
            $0.name.lowercased().contains(q) || $0.summary.lowercased().contains(q) || $0.body.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("选择阅卷分析技能")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("从知识库的技能、专家或我的技能中选择本次阅卷分析要遵循的规范，可多选；已选 \(selected.count) 项")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                if !selected.isEmpty {
                    Button("清空") { selected.removeAll() }
                        .buttonStyle(GhostButtonStyle())
                }
                Button("完成") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                TextField("搜索技能名称、场景或关键词，例如：证据审查、合同、质证、劳动争议…", text: $query)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.text)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.bg))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border, lineWidth: 1))

            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Divider().overlay(Theme.border)

            ScrollView {
                LazyVStack(spacing: 7) {
                    switch tab {
                    case .skill:
                        ForEach(skills) { skill in
                            let ref = EvidenceSkillRef(kind: "skill", refId: skill.id, name: skill.name, summary: skill.summary)
                            skillRow(ref, symbol: LegalSkillIcons.skillSymbol(skill), tag: skill.categoryName)
                        }
                    case .expert:
                        ForEach(experts) { expert in
                            let ref = EvidenceSkillRef(kind: "expert", refId: expert.id, name: expert.name, summary: expert.summary)
                            skillRow(ref, symbol: LegalSkillIcons.expertSymbol(expert), tag: expert.categoryName)
                        }
                    case .custom:
                        if customSkills.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "sparkles")
                                    .scaledFont(size: 20)
                                    .foregroundStyle(Theme.muted)
                                Text(trimmedQuery.isEmpty ? "还没有自定义技能" : "没有匹配的自定义技能")
                                    .scaledFont(size: 12, weight: .medium)
                                    .foregroundStyle(Theme.secondary)
                                Text("可到 知识 → 技能库 → 新建技能创建自己的私有技能")
                                    .scaledFont(size: 10.5)
                                    .foregroundStyle(Theme.muted)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 50)
                        } else {
                            ForEach(customSkills) { skill in
                                let ref = EvidenceSkillRef(kind: "custom", refId: skill.id, name: skill.name, summary: skill.summary)
                                skillRow(ref, symbol: "sparkles", tag: "我的技能")
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(minHeight: 360, maxHeight: 480)

            HStack {
                Text("技能规范会与阅卷报告一起发送给模型；勾选或取消不会修改知识库本身。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
            }
        }
        .padding(18)
        .frame(width: 700, height: 660)
        .background(Theme.bg)
    }

    private func skillRow(_ ref: EvidenceSkillRef, symbol: String, tag: String) -> some View {
        let isSelected = selected.contains { $0.id == ref.id }
        return Button {
            if let index = selected.firstIndex(where: { $0.id == ref.id }) {
                selected.remove(at: index)
            } else {
                selected.append(ref)
            }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .scaledFont(size: 15, weight: .medium)
                    .foregroundStyle(isSelected ? Theme.accent : Theme.muted)
                    .padding(.top, 1)
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill((isSelected ? Theme.accent : Theme.muted).opacity(0.12))
                    Image(systemName: symbol)
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(isSelected ? Theme.accent : Theme.secondary)
                }
                .frame(width: 30, height: 30)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(ref.name)
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text(tag)
                            .scaledMono(8)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.panelAlt))
                            .foregroundStyle(Theme.muted)
                    }
                    if !ref.summary.isEmpty {
                        Text(ref.summary)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                            .lineSpacing(2)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? Theme.accent.opacity(0.08) : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(isSelected ? Theme.accent.opacity(0.4) : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
