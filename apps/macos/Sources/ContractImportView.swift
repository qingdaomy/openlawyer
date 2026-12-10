import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ImportContractsSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var files: [URL] = []
    @State private var makeRecipes = true
    @State private var busy = false
    @State private var progress = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("批量导入合同")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("支持 PDF、Word、RTF、TXT、Markdown；本地解析，不上传原文。")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("选择文件") { pickFiles() }
                    .buttonStyle(GhostButtonStyle())
            }

            ScrollView {
                if files.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.badge.plus")
                            .font(.system(size: 28))
                            .foregroundStyle(Theme.muted)
                        Text("还没有选择文件")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                        Text("可以一次选中多份合同，导入后自动转成可复用的配方。")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, minHeight: 220)
                } else {
                    VStack(spacing: 6) {
                        ForEach(files, id: \.self) { url in
                            HStack(spacing: 8) {
                                Image(systemName: icon(for: url))
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.purple)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(url.lastPathComponent)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(Theme.text)
                                        .lineLimit(1)
                                    Text(sizeText(url))
                                        .font(.mono(8))
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                Button {
                                    files.removeAll { $0 == url }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9))
                                }
                                .buttonStyle(GhostButtonStyle())
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(Theme.panelAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                    }
                }
            }
            .frame(height: 230)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )

            Toggle("同时提炼为合同配方（可复制给小文修改生成）", isOn: $makeRecipes)
                .toggleStyle(.checkbox)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.secondary)

            Text("批量提炼先使用本地结构识别，不消耗模型额度；导入后可直接使用、复制给小文或继续编辑。")
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.muted)

            HStack(spacing: 8) {
                if busy {
                    ProgressView().controlSize(.small)
                    Text(progress)
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.accent)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .disabled(busy)
                Button("导入 \(files.count) 份") { startImport() }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(files.isEmpty || busy)
            }
        }
        .padding(20)
        .frame(width: 680, height: 500)
        .background(Theme.bg)
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = ContractFileImporter.allowedTypes
        panel.prompt = "选择"
        panel.message = "一次可以选择多份合同"
        if panel.runModal() == .OK {
            for url in panel.urls where !files.contains(url) {
                files.append(url)
            }
        }
    }

    private func startImport() {
        guard !busy else { return }
        busy = true
        progress = "正在解析 1/\(files.count)…"
        let selected = files
        let recipes = makeRecipes

        Task {
            var items: [(title: String, body: String)] = []
            var failed: [String] = []
            for (index, url) in selected.enumerated() {
                progress = "正在解析 \(index + 1)/\(selected.count)…"
                await Task.yield()
                if let text = ContractFileImporter.read(url) {
                    let title = url.deletingPathExtension().lastPathComponent
                    items.append((title, text))
                } else {
                    failed.append(url.lastPathComponent)
                }
            }

            progress = "正在生成配方…"
            await Task.yield()
            let result = app.importContractDocuments(items, makeRecipes: recipes)
            busy = false

            if !failed.isEmpty {
                app.showToast("导入 \(result.documents) 份，失败 \(failed.count) 份：\(failed.prefix(2).joined(separator: "、"))")
            }
            dismiss()
        }
    }

    private func icon(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf": return "doc.richtext"
        case "doc", "docx": return "doc.text"
        default: return "doc.plaintext"
        }
    }

    private func sizeText(_ url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size < 1024 { return "\(size) B" }
        if size < 1024 * 1024 { return String(format: "%.0f KB", Double(size) / 1024) }
        return String(format: "%.1f MB", Double(size) / 1024 / 1024)
    }
}
