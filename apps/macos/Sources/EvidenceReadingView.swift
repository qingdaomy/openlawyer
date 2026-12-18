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

private enum EvidenceFileReader {
    static var allowedTypes: [UTType] {
        var types: [UTType] = ContractFileImporter.allowedTypes
        if !types.contains(.image) { types.append(.image) }
        if let heic = UTType(filenameExtension: "heic"), !types.contains(heic) { types.append(heic) }
        return types
    }

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp"
    ]

    static func read(url: URL, password: String? = nil) -> Result<(String, Bool), EvidenceReadError> {
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) {
            guard let text = ocrImage(url), text.count >= 2 else {
                return .failure(.message("未能从图片中识别到文字，请确认图片清晰或换一张"))
            }
            let truncated = text.count > 40_000
            return .success((String(text.prefix(40_000)), truncated))
        }
        if ext == "pdf" {
            switch ContractFileImporter.readPDF(url, password: password) {
            case .success(let text):
                let truncated = text.count > 60_000
                return .success((String(text.prefix(60_000)), truncated))
            case .passwordRequired:
                return .failure(.passwordRequired)
            case .wrongPassword:
                return .failure(.wrongPassword)
            case .noText:
                // 加密 PDF 或普通 PDF 没有文字层时，自动按页 OCR（最多处理前 20 页）。
                guard let document = unlockedPDF(url, password: password) else {
                    return .failure(.message("PDF 无法打开，请确认文件未损坏"))
                }
                let maxPages = 20
                let ocrText = ocrPDF(document, maxPages: maxPages)
                guard let ocrText, ocrText.count >= 2 else {
                    return .failure(.message("PDF 已解锁，但未识别出文字；可能是空白扫描件或清晰度不足"))
                }
                let truncated = ocrText.count > 60_000 || document.pageCount > maxPages
                let clipped = String(ocrText.prefix(60_000))
                return .success((clipped, truncated || ocrText.count > 60_000))
            case .unreadable:
                return .failure(.message("PDF 无法打开，请确认文件未损坏"))
            }
        }
        if let text = ContractFileImporter.read(url) {
            let truncated = text.count > 60_000
            return .success((String(text.prefix(60_000)), truncated))
        }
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

    private static func ocrPDF(_ document: PDFDocument, maxPages: Int) -> String? {
        let pageCount = min(document.pageCount, maxPages)
        guard pageCount > 0 else { return nil }
        var pageTexts: [String] = []
        var total = 0
        for index in 0..<pageCount {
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
            if total >= 60_000 { break }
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

private enum EvidenceReadError: Error {
    case message(String)
    case passwordRequired
    case wrongPassword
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
    @State private var isDropTargeted = false
    @State private var generating = false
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
                    passwordField
                    if !files.isEmpty {
                        VStack(spacing: 6) {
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
                        Text(generating ? "正在阅卷分析…" : "开始阅卷")
                            .scaledFont(size: 13, weight: .semibold)
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(generating || files.isEmpty || !hasReadableFile)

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
            Text("支持 PDF（含加密 PDF）、Word、TXT、Markdown 与图片 OCR，覆盖民商事、刑事与行政案件证据阅卷")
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
            Text("点击、拖拽到此处，上传证据文件")
                .scaledFont(size: 13, weight: .medium)
                .foregroundStyle(Theme.text)
            Text("文件格式：PDF（支持加密 PDF 密码解锁与扫描件 OCR）、Word、图片、TXT；单文件最大 1.5GB")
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
        .dropDestination(for: URL.self) { urls, _ in
            addFiles(urls)
            return true
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
    }

    private func fileRow(_ file: EvidenceReadingFile) -> some View {
        HStack(spacing: 9) {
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
                    Text("正在解析 \(file.sizeText)…")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                case .ready(let count, let truncated):
                    Text(truncated ? "已读取约 \(count) 字（内容较长，仅使用前部分）· \(file.sizeText)" : "已读取约 \(count) 字 · \(file.sizeText)")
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
                files.removeAll { $0.id == file.id }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .scaledFont(size: 13)
                    .foregroundStyle(Theme.muted)
            }
            .buttonStyle(.plain)
            .help("移除文件")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt))
    }

    private func icon(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf": return "doc.richtext.fill"
        case "doc", "docx": return "doc.text.fill"
        case "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "bmp", "gif", "webp": return "photo.fill"
        default: return "doc.plaintext.fill"
        }
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = EvidenceFileReader.allowedTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK {
            addFiles(panel.urls)
        }
    }

    private func addFiles(_ urls: [URL]) {
        errorMessage = ""
        let initialPassword = detectedPassword(from: caseFacts)
            ?? (pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : pdfPassword.trimmingCharacters(in: .whitespacesAndNewlines))
        for url in urls {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey])
            let size = Int64(values?.fileSize ?? 0)
            guard size <= maxFileSize else {
                errorMessage = "文件「\(url.lastPathComponent)」超过 1.5GB 上限，未添加。"
                continue
            }
            var file = EvidenceReadingFile(url: url, name: url.lastPathComponent, size: size)
            file.status = .reading
            files.append(file)
            let id = file.id
            Task { @MainActor in
                await loadFile(id: id, url: url, password: initialPassword)
            }
        }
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
        let outcome = await Task.detached(priority: .userInitiated) {
            EvidenceFileReader.read(url: url, password: password)
        }.value
        applyOutcome(outcome, to: id)
    }

    @MainActor
    private func applyOutcome(_ outcome: Result<(String, Bool), EvidenceReadError>, to id: UUID) {
        guard let index = files.firstIndex(where: { $0.id == id }) else { return }
        switch outcome {
        case .success(let (text, truncated)):
            files[index].text = text
            files[index].status = .ready(characterCount: text.count, truncated: truncated)
        case .failure(let error):
            switch error {
            case .message(let message):
                files[index].status = .failed(message)
            case .passwordRequired:
                files[index].status = .needsPassword
            case .wrongPassword:
                files[index].status = .wrongPassword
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
        passwordRetryTask?.cancel()
        generating = true
        result = ""
        Task { @MainActor in
            if !effectivePassword.isEmpty {
                let lockedIDs = files.filter { $0.status.needsPasswordRetry }.map(\.id)
                for id in lockedIDs {
                    guard let index = files.firstIndex(where: { $0.id == id }) else { continue }
                    let file = files[index]
                    files[index].status = .reading
                    await loadFile(id: id, url: file.url, password: effectivePassword)
                }
            }
            let lockedCount = files.filter { $0.status.needsPasswordRetry }.count
            if lockedCount > 0 {
                generating = false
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
                errorMessage = "请先等待文件解析完成，或添加可读取的证据文件。"
                return
            }
            let materials = selectedMaterials
            let facts = factsWithoutPassword(caseFacts)
            let caseLabel = caseType.title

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
                result = DocumentTextCleaner.clean(reply)
                if result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    result = reply
                }
                generating = false
                if result.isEmpty {
                    errorMessage = "模型没有返回阅卷结果，请重试。"
                }
            } catch {
                generating = false
                errorMessage = "阅卷分析失败：\(error.localizedDescription)"
            }
        }
    }
}
