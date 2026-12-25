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

    var caseType: EvidenceCaseType {
        EvidenceCaseType(rawValue: caseTypeRaw) ?? .civil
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
        let ok = MarkdownDocumentExporter.writeWord(
            title: "证据阅卷报告",
            body: record.result,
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
    static func systemPrompt(record: EvidenceReviewRecord, skillContext: String = "") -> String {
        let skills = skillContext.trimmingCharacters(in: .whitespacesAndNewlines)
        return """
        你是一名严谨的中国执业律师证据阅卷助手。律师正在查看已生成的《阅卷分析报告》，并会继续追问、要求补充或修改内容。
        \(record.caseType.scopeRule)
        \(skills.isEmpty ? "" : "律师为本次阅卷选择的技能/专家规范如下，后续更新必须继续遵守：\n" + skills + "\n")
        你必须严格基于律师提供的证据材料、案情说明和现有阅卷报告进行更新，不得编造证据、人物、时间、金额、法条、案号、案例或裁判结论；无法确认处标注【待核实：需核对原件】。
        输出要求：只输出更新后的完整阅卷分析报告（简体中文 Markdown），保留原有的正确结构并把律师本次追问的修改合并进去；不要只输出差异片段，不要寒暄，不要解释过程。
        """
    }

    static func userPrompt(record: EvidenceReviewRecord, question: String) -> String {
        let skills = (record.skillRefs ?? []).map(\.name).joined(separator: "、")
        return """
        案件类型：\(record.caseTypeTitle)
        已选材料：\(record.materialTitles.joined(separator: " · "))\(skills.isEmpty ? "" : "\n已选技能/专家：\(skills)")

        律师案情说明：
        \(record.facts.isEmpty ? "（未填写额外说明）" : String(record.facts.prefix(4000)))

        现有阅卷分析报告：
        \(String(record.result.prefix(30_000)))

        证据材料摘录：
        \(String(record.evidenceContext.prefix(80_000)))

        律师本次追问 / 修改要求：
        \(question)

        请按本次追问更新完整阅卷分析报告，并严格保持\(record.caseTypeTitle)的案件类型边界。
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
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 860),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "阅卷分析汇总"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 920, height: 640)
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
    @State private var showVersions = true
    @State private var statusMessage = ""
    @State private var showDocumentDrafting = false
    @State private var editorBridge = EvidenceEditorBridge()

    var body: some View {
        Group {
            if let record = app.evidenceReview, !record.result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(spacing: 0) {
                    header(record)
                    Divider().overlay(Theme.border)
                    HStack(spacing: 0) {
                        editorArea(record)
                        if showVersions {
                            Divider().overlay(Theme.border)
                            versionSidebar(record)
                        }
                    }
                    Divider().overlay(Theme.border)
                    followUpBox(record)
                }
                .sheet(isPresented: $showDocumentDrafting) {
                    DocumentDraftingSheet(reviewRecord: app.evidenceReview ?? record)
                        .environmentObject(app)
                }
                .onAppear {
                    if loadedRecordID != record.id || loadedRecordUpdatedAt != record.updatedAt {
                        loadRecord(record)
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
        .frame(minWidth: 920, minHeight: 640)
        .background(Theme.bg)
    }

    private func header(_ record: EvidenceReviewRecord) -> some View {
        HStack(alignment: .center, spacing: 12) {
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

                HStack(spacing: 5) {
                    Circle()
                        .fill(EvidenceColor.changedText)
                        .frame(width: 7, height: 7)
                    Text("红色文字 = 本次修改内容")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                }

                if !statusMessage.isEmpty {
                    Text(statusMessage)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.green)
                        .lineLimit(1)
                }
                Spacer()
                Text("可直接在文档中编辑，保存后纳入版本管理与工作文档")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Button {
                    showVersions.toggle()
                } label: {
                    Label("版本记录（\(record.versionList.count)）", systemImage: "clock.arrow.circlepath")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.panel)

            Divider().overlay(Theme.border)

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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private func versionSidebar(_ record: EvidenceReviewRecord) -> some View {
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
        .frame(width: 272)
        .background(Theme.panel)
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

    private func followUpBox(_ record: EvidenceReviewRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "text.bubble.fill")
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                Text("继续追问并更新阅卷结果")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                if let last = record.followUps.last {
                    Text("已完成 \(record.followUps.count) 次追问 · 最近：\(String(last.question.prefix(26)))")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("输入追问，例如：补充争议焦点 / 把第三部分展开 / 只保留对我方有利的证据…", text: $question, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...4)
                    .onSubmit { sendFollowUp(record) }
                Button(app.evidenceFollowUpRunning ? "更新中…" : "追问并更新") {
                    sendFollowUp(record)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(app.evidenceFollowUpRunning || isDirty(record) || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if isDirty(record) {
                Text("当前文档有未保存修改，请先点击右上角「保存版本」后再继续追问，避免修改被覆盖。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.amber)
            }
            if app.evidenceFollowUpRunning {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(app.evidenceFollowUpStatus.isEmpty ? "正在根据追问更新阅卷结果…" : app.evidenceFollowUpStatus)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                }
            }
            if let error = app.evidenceFollowUpError, !error.isEmpty {
                Text(error)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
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
        commitVersion(record: record, text: version.text, rtfBase64: rtf, source: "restored", summary: summary, reloadEditor: true)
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
    static let changedText = Color(red: 0.82, green: 0.08, blue: 0.08)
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
