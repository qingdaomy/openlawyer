import SwiftUI
import UIKit
import QuickLook
import OpenLawyerCore

private struct RemoteDownloadedFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct RemoteSharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

struct MobileWorkDirectoryView: View {
    @EnvironmentObject var state: MobileState

    @State private var path = ""
    @State private var entries: [WorkDirectoryEntry] = []
    @State private var loading = false
    @State private var loaded = false
    @State private var errorText = ""
    @State private var downloadingID: String?
    @State private var previewFile: RemoteDownloadedFile?
    @State private var sharePayload: RemoteSharePayload?

    private var title: String {
        if path.isEmpty { return "Agent 工作目录" }
        return (path as NSString).lastPathComponent
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                pathHeader
                if loading && !loaded {
                    loadingCard
                } else if !errorText.isEmpty && entries.isEmpty {
                    errorCard
                } else if entries.isEmpty {
                    emptyCard
                } else {
                    entryList
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .background(MTheme.bg)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .refreshable { await reload() }
        .task { await reload() }
        .sheet(item: $previewFile) { file in
            RemoteFilePreviewSheet(url: file.url)
        }
        .sheet(item: $sharePayload) { payload in
            ActivityView(items: payload.items)
        }
    }

    private var pathHeader: some View {
        HStack(spacing: 10) {
            Image(systemName: "externaldrive.connected.to.line.below.fill")
                .scaledFont(size: 16, weight: .medium)
                .foregroundStyle(MTheme.amber)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(MTheme.amber.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(path.isEmpty ? "Mac Agent · 工作文档" : path)
                    .scaledFont(size: 12.5, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                    .lineLimit(2)
                    .truncationMode(.middle)
                Text(state.hubConnected ? "已连接 Mac · 支持下载、打开和分享" : "未连接 Mac，无法读取远程目录")
                    .scaledFont(size: 10)
                    .foregroundStyle(state.hubConnected ? MTheme.secondary : MTheme.amber)
            }
            Spacer(minLength: 4)
            if !path.isEmpty {
                Button("上一级") {
                    goParent()
                }
                .scaledFont(size: 11, weight: .medium)
                .foregroundStyle(MTheme.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(MTheme.accent.opacity(0.12)))
                .buttonStyle(.plain)
            }
            Button {
                Task { await reload() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundStyle(MTheme.accent)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(MTheme.accent.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .disabled(loading)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(MTheme.panel))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(MTheme.border, lineWidth: 1))
    }

    private var loadingCard: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text("正在读取 Mac 工作目录…")
                .scaledFont(size: 11.5)
                .foregroundStyle(MTheme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 13)
    }

    private var errorCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .scaledFont(size: 12)
                    .foregroundStyle(MTheme.red)
                Text(errorText)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(MTheme.secondary)
                    .lineSpacing(3)
            }
            Button("重试") {
                Task { await reload() }
            }
            .scaledFont(size: 11.5, weight: .semibold)
            .foregroundStyle(MTheme.accent)
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 13)
    }

    private var emptyCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "folder")
                .scaledFont(size: 26)
                .foregroundStyle(MTheme.muted)
            Text(path.isEmpty ? "工作目录为空" : "这个文件夹是空的")
                .scaledFont(size: 12, weight: .medium)
                .foregroundStyle(MTheme.secondary)
            Text("在 Mac 上让助理生成交付物、保存合同或导出文档后，会出现在这里")
                .scaledFont(size: 10)
                .foregroundStyle(MTheme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .mCard(padding: 0)
    }

    private var entryList: some View {
        VStack(spacing: 8) {
            ForEach(entries) { entry in
                entryRow(entry)
            }
        }
    }

    private func entryRow(_ entry: WorkDirectoryEntry) -> some View {
        HStack(spacing: 8) {
            Button {
                handleTap(entry)
            } label: {
                HStack(spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(entry.isDirectory ? MTheme.amber.opacity(0.15) : fileTint(entry).opacity(0.13))
                        Image(systemName: symbol(for: entry))
                            .scaledFont(size: 15, weight: .medium)
                            .foregroundStyle(entry.isDirectory ? MTheme.amber : fileTint(entry))
                    }
                    .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.name)
                            .scaledFont(size: 12.5, weight: .medium)
                            .foregroundStyle(MTheme.text)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(subtitle(entry))
                            .scaledFont(size: 9.5)
                            .foregroundStyle(MTheme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if downloadingID == entry.id {
                        ProgressView().controlSize(.small)
                    } else if entry.isDirectory {
                        Image(systemName: "chevron.right")
                            .scaledFont(size: 10, weight: .semibold)
                            .foregroundStyle(MTheme.muted)
                    } else {
                        Image(systemName: "arrow.down.circle")
                            .scaledFont(size: 15)
                            .foregroundStyle(MTheme.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(downloadingID != nil)

            if !entry.isDirectory {
                Button {
                    download(entry, shareAfter: true)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .scaledFont(size: 13, weight: .medium)
                        .foregroundStyle(MTheme.accent)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(MTheme.accent.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .disabled(downloadingID != nil)
                .accessibilityLabel("下载并分享 \(entry.name)")
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MTheme.panel))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MTheme.border, lineWidth: 1))
    }

    private func subtitle(_ entry: WorkDirectoryEntry) -> String {
        let date = Date(timeIntervalSince1970: entry.modifiedAt)
        let dateText = entry.modifiedAt > 0
            ? date.formatted(.dateTime.year().month(.twoDigits).day(.twoDigits).hour().minute())
            : ""
        if entry.isDirectory {
            return dateText.isEmpty ? "文件夹 · 点击进入" : "文件夹 · \(dateText)"
        }
        let sizeText = ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file)
        let ext = (entry.name as NSString).pathExtension.uppercased()
        return ([ext.isEmpty ? nil : ext, sizeText, dateText.isEmpty ? nil : dateText]
            .compactMap { $0 })
            .joined(separator: " · ")
    }

    private func symbol(for entry: WorkDirectoryEntry) -> String {
        if entry.isDirectory { return "folder.fill" }
        let ext = (entry.name as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf": return "doc.richtext.fill"
        case "doc", "docx": return "doc.text.fill"
        case "xls", "xlsx", "csv": return "tablecells.fill"
        case "ppt", "pptx": return "rectangle.on.rectangle.fill"
        case "png", "jpg", "jpeg", "heic", "webp", "gif": return "photo.fill"
        case "mp4", "mov", "m4v": return "play.rectangle.fill"
        case "mp3", "m4a", "wav": return "music.note"
        case "txt", "md", "log": return "doc.plaintext.fill"
        case "html", "htm": return "safari.fill"
        case "zip": return "doc.zipper"
        default: return "doc.fill"
        }
    }

    private func fileTint(_ entry: WorkDirectoryEntry) -> Color {
        let ext = (entry.name as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf": return MTheme.red
        case "doc", "docx", "txt", "md": return MTheme.accent
        case "xls", "xlsx", "csv": return MTheme.green
        case "ppt", "pptx": return MTheme.amber
        case "png", "jpg", "jpeg", "heic", "webp", "gif": return MTheme.purple
        case "mp4", "mov", "m4v": return MTheme.teal
        default: return MTheme.secondary
        }
    }

    // MARK: 操作

    @MainActor
    private func reload() async {
        guard !loading else { return }
        loading = true
        defer {
            loading = false
            loaded = true
        }
        guard let client = state.hubClient, state.hubConnected || (!state.hubURL.isEmpty && !state.hubToken.isEmpty) else {
            entries = []
            errorText = "请先在「设置 → 连接 Mac」连接 Mac 工作助理"
            return
        }
        do {
            let listing = try await client.workDirectory(path: path)
            path = listing.path
            entries = listing.entries
            errorText = ""
        } catch {
            entries = []
            errorText = "读取工作目录失败：\(error.localizedDescription)"
        }
    }

    private func handleTap(_ entry: WorkDirectoryEntry) {
        if entry.isDirectory {
            path = entry.relativePath
            entries = []
            loaded = false
            Task { await reload() }
        } else {
            download(entry, shareAfter: false)
        }
    }

    private func goParent() {
        guard !path.isEmpty else { return }
        let parent = (path as NSString).deletingLastPathComponent
        path = parent == "." ? "" : parent
        entries = []
        loaded = false
        Task { await reload() }
    }

    private func download(_ entry: WorkDirectoryEntry, shareAfter: Bool) {
        guard downloadingID == nil else { return }
        guard let client = state.hubClient, state.hubConnected || (!state.hubURL.isEmpty && !state.hubToken.isEmpty) else {
            state.show(ToastText: "请先连接 Mac 工作助理")
            return
        }
        downloadingID = entry.id
        Task {
            do {
                let data = try await client.downloadWorkFile(path: entry.relativePath)
                let url = try saveRemoteFile(relativePath: entry.relativePath, data: data)
                await MainActor.run {
                    downloadingID = nil
                    if shareAfter {
                        sharePayload = RemoteSharePayload(items: [url])
                    } else {
                        previewFile = RemoteDownloadedFile(url: url)
                    }
                }
            } catch {
                await MainActor.run {
                    downloadingID = nil
                    let message = "下载失败：\(error.localizedDescription)"
                    state.show(ToastText: message)
                    if entries.isEmpty { errorText = message }
                }
            }
        }
    }

    private func saveRemoteFile(relativePath: String, data: Data) throws -> URL {
        let parts = relativePath.split(separator: "/").map(String.init)
        guard !parts.isEmpty, !parts.contains(where: { $0 == ".." || $0 == "." || $0.isEmpty }) else {
            throw HubError.invalidURL
        }
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("RemoteWorkDir", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        var target = base
        for part in parts {
            target.appendPathComponent(part)
        }
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: target, options: .atomic)
        return target
    }
}

private struct RemoteFilePreviewSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var showShare = false

    var body: some View {
        NavigationStack {
            Group {
                if url.pathExtension.lowercased() == "pdf" {
                    PDFKitRepresentedView(url: url)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    QuickLookPreview(url: url)
                        .ignoresSafeArea(edges: .bottom)
                }
            }
            .navigationTitle(url.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showShare = true
                    } label: {
                        Label("分享", systemImage: "square.and.arrow.up")
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                ActivityView(items: [url])
            }
        }
    }
}

// 复用 MobilePDFPreview 中的 PDFKitRepresentedView（同模块内部可见）。

private struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator {
        Coordinator(url: url)
    }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {
        context.coordinator.url = url
        controller.reloadData()
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL

        init(url: URL) {
            self.url = url
        }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}
