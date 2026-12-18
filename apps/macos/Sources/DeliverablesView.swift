import SwiftUI
import AppKit
import OpenLawyerCore

struct DeliverablesView: View {
    @EnvironmentObject var app: AppState
    @State private var viewerImage: NSImage?
    @State private var viewerTitle = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "交付物",
                    subtitle: "对话里直接生成，这里统一汇总"
                ) {
                    Button("打开文件夹") {
                        NSWorkspace.shared.open(DeliverablesFolder.url)
                    }
                    .buttonStyle(GhostButtonStyle())
                    Button("去对话生成") {
                        app.openChat(threadId: "group")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("在群聊里直接说：")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.secondary)
                    Text("“帮我做一张律师个人专属海报”")
                    Text("“帮我做一份介绍 PPT”")
                    Text("“帮我做一个对外展示 H5”")
                }
                .scaledFont(size: 12)
                .foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .panel(padding: 14)

                if app.deliverables.isEmpty {
                    EmptyHint(
                        symbol: "square.stack.3d.up",
                        title: "还没有交付物",
                        detail: "在对话里让小媒生成海报、PPT 或 H5，完成后会自动汇总到这里"
                    )
                } else {
                    VStack(spacing: 8) {
                        ForEach(app.deliverables) { item in
                            row(item)
                        }
                    }
                }
            }
            .padding(24)
        }
        .overlay {
            if let viewerImage {
                ImagePreviewOverlay(image: viewerImage, title: viewerTitle) {
                    self.viewerImage = nil
                }
                .zIndex(10)
            }
        }
    }

    private func row(_ item: DeliverableItem) -> some View {
        HStack(spacing: 12) {
            thumbnail(item)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.title)
                    .scaledFont(size: 12.5, weight: .medium)
                    .foregroundStyle(Theme.text)
                Text("\(typeLabel(item.type)) · \(item.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
                if let url = item.url, !url.isEmpty {
                    Text(url)
                        .scaledMono(9)
                        .foregroundStyle(Theme.accent)
                        .textSelection(.enabled)
                        .lineLimit(1)
                }
            }

            Spacer()

            if let path = item.path, !path.isEmpty {
                Button(item.type == "h5" ? "打开海报" : "打开") {
                    NSWorkspace.shared.open(URL(fileURLWithPath: path))
                }
                .buttonStyle(GhostButtonStyle())
                Button("在 Finder 显示") {
                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                }
                .buttonStyle(GhostButtonStyle())
            }
            if let url = item.url, !url.isEmpty {
                Button("复制链接") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url, forType: .string)
                    app.showToast("链接已复制")
                }
                .buttonStyle(GhostButtonStyle())
            }
        }
        .panel(padding: 12)
    }

    @ViewBuilder
    private func thumbnail(_ item: DeliverableItem) -> some View {
        if (item.type == "poster" || item.type == "h5"),
           let path = item.path,
           let image = NSImage(contentsOfFile: path) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 46, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1))
        } else {
            Image(systemName: symbol(item.type))
                .scaledFont(size: 14, weight: .medium)
                .foregroundStyle(tint(item.type))
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint(item.type).opacity(0.12)))
        }
    }

    private func symbol(_ type: String) -> String {
        switch type {
        case "poster": return "photo.on.rectangle"
        case "ppt": return "rectangle.on.rectangle"
        case "h5": return "safari"
        default: return "doc.text"
        }
    }

    private func tint(_ type: String) -> Color {
        switch type {
        case "poster": return Theme.purple
        case "ppt": return Theme.accent
        case "h5": return Theme.green
        default: return Theme.secondary
        }
    }

    private func typeLabel(_ type: String) -> String {
        switch type {
        case "poster": return "海报"
        case "ppt": return "PPT"
        case "h5": return "H5"
        default: return "文件"
        }
    }
}
