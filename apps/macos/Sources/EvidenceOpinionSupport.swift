import SwiftUI
import Foundation
import AppKit
import OpenLawyerCore

struct EvidenceOpinionDocument: Codable, Hashable {
    var id: String = UUID().uuidString
    var title: String = "律师代理意见"
    var text: String = ""
    var rtfBase64: String?
    var fileName: String?
    var updatedAt: Date = Date()
    /// 最近一次由本应用写入/确认的文件 mtime，用于识别律师在外部 Word 中的独立保存
    var lastFileModifiedAt: TimeInterval?
    var lastInstruction: String?
}

enum EvidenceOpinionStore {
    static var directory: URL {
        WorkDocumentsFolder.prepare()
        return WorkDocumentsFolder.exports
    }

    static func fileURL(for record: EvidenceReviewRecord, fileName: String?) -> URL {
        let name = fileName ?? defaultFileName(for: record)
        return directory.appendingPathComponent(name)
    }

    static func defaultFileName(for record: EvidenceReviewRecord) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyyMMdd"
        let caseHint = caseNameHint(record)
        return "律师代理意见-\(record.caseTypeTitle)-\(caseHint)-\(formatter.string(from: Date())).docx"
    }

    static func caseNameHint(_ record: EvidenceReviewRecord) -> String {
        let text = record.facts.trimmingCharacters(in: .whitespacesAndNewlines)
        if let regex = try? NSRegularExpression(pattern: #"(?:代理律师|辩护人|律师)[^，。；\n]{0,8}|(?:为|是)([\u4e00-\u9fa5]{2,4})(?:的)?(?:代理律师|辩护人)"#),
           let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) {
            if match.numberOfRanges > 1, match.range(at: 1).location != NSNotFound {
                let name = (text as NSString).substring(with: match.range(at: 1))
                if name.count >= 2 { return safeFileComponent(name) }
            }
        }
        let firstLine = text.components(separatedBy: CharacterSet(charactersIn: "\n，,。.；;：: ")).first(where: { $0.count >= 2 }) ?? ""
        let hint = safeFileComponent(firstLine)
        return hint.isEmpty ? "案件" : String(hint.prefix(20))
    }

    static func safeFileComponent(_ raw: String) -> String {
        raw.replacingOccurrences(of: "[\\\\/:*?\"<>|]", with: "-", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func fileModificationDate(_ url: URL) -> TimeInterval? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate?.timeIntervalSince1970
    }

    /// 应用内自动保存 / 更新代理意见 Word（同一文件路径覆盖，工作文档历史自动记录版本）。
    @discardableResult
    static func writeDocx(record: EvidenceReviewRecord, text: String, fileName: String?, lawyerName: String, firmName: String) -> (fileName: String, modifiedAt: TimeInterval)? {
        let targetName = fileName ?? defaultFileName(for: record)
        let url = directory.appendingPathComponent(targetName)
        let ok = MarkdownDocumentExporter.writeWord(
            title: "律师代理意见",
            body: text,
            lawyerName: lawyerName,
            firmName: firmName,
            to: url
        )
        guard ok else { return nil }
        let mtime = fileModificationDate(url) ?? Date().timeIntervalSince1970
        WorkDocumentHistoryStore.shared.scanNow()
        return (targetName, mtime)
    }

    /// 读取外部 Word 保存后的正文，剥离应用导出时附加的标题与律师信息行。
    static func readExternalText(record: EvidenceReviewRecord) -> (text: String, modifiedAt: TimeInterval)? {
        let url = fileURL(for: record, fileName: record.opinion?.fileName)
        guard FileManager.default.fileExists(atPath: url.path),
              let mtime = fileModificationDate(url) else { return nil }
        let outcome = DocumentAttachmentReader.read(url: url)
        guard case .success(let (raw, _)) = outcome else { return nil }
        let cleaned = stripGeneratedHeader(raw)
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return (trimmed, mtime)
    }

    static func stripGeneratedHeader(_ raw: String) -> String {
        let lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var index = 0
        while index < min(lines.count, 4) {
            let line = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)
            if line == "律师代理意见" || line.isEmpty || line.contains("导出日期：") || (line.contains("律师：") && line.contains("律所：")) {
                index += 1
                continue
            }
            break
        }
        return lines[index...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct EvidenceOpinionPromptSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let excerpt: String
    let isRevision: Bool
    @Binding var prompt: String
    let onSubmit: (_ promptText: String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: isRevision ? "text.cursor" : "doc.badge.plus")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                Text(isRevision ? "对选中内容追加修改要求" : "生成律师代理意见")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }
            if !excerpt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("选中的代理意见内容（仅按提示修改/补强这部分，其余内容保持原样）")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                    ScrollView {
                        Text(excerpt)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 110)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt.opacity(0.7)))
                }
            }
            Text("追加提示词")
                .scaledFont(size: 10.5, weight: .semibold)
                .foregroundStyle(Theme.secondary)
            ZStack(alignment: .topLeading) {
                if prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(isRevision ? "例如：把这段改成更有说服力的表述，补充证据依据，并结合二审改判理由回应对方…" : "例如：请作为王新宇二审代理律师，基于阅卷报告起草一份全新的律师代理意见…")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $prompt)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 95, maxHeight: 150)
                    .padding(4)
            }
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.bg))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
            HStack {
                Text("修改后会更新右侧代理意见并自动保存到工作目录 Word")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button(isRevision ? "提交并修改选中内容" : "开始生成代理意见") {
                    let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSubmit(text)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isRevision)
            }
        }
        .padding(18)
        .frame(width: 620)
        .background(Theme.bg)
    }
}
