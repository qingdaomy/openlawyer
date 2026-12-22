import SwiftUI
import AppKit
import OpenLawyerCore

private enum DeliverableFilter: String, CaseIterable, Identifiable {
    case all
    case poster
    case ppt
    case h5

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .poster: return "海报"
        case .ppt: return "PPT"
        case .h5: return "H5"
        }
    }

    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .poster: return "photo.on.rectangle"
        case .ppt: return "rectangle.on.rectangle"
        case .h5: return "safari"
        }
    }

    var tint: Color {
        switch self {
        case .all: return Theme.accent
        case .poster: return Theme.purple
        case .ppt: return Theme.accent
        case .h5: return Theme.green
        }
    }

    func matches(_ type: String) -> Bool {
        self == .all || rawValue == type
    }
}

private func deliverableTypeLabel(_ type: String) -> String {
    switch type {
    case "poster": return "海报"
    case "ppt": return "PPT"
    case "h5": return "H5"
    default: return "文件"
    }
}

private func deliverableSymbol(_ type: String) -> String {
    switch type {
    case "poster": return "photo.on.rectangle"
    case "ppt": return "rectangle.on.rectangle"
    case "h5": return "safari"
    default: return "doc.text"
    }
}

private func deliverableTint(_ type: String) -> Color {
    switch type {
    case "poster": return Theme.purple
    case "ppt": return Theme.accent
    case "h5": return Theme.green
    default: return Theme.secondary
    }
}

struct DeliverablesView: View {
    @EnvironmentObject var app: AppState
    @State private var showList = false

    private var sortedItems: [DeliverableItem] {
        app.deliverables.sorted { $0.createdAt > $1.createdAt }
    }

    private func count(_ filter: DeliverableFilter) -> Int {
        sortedItems.filter { filter.matches($0.type) }.count
    }

    var body: some View {
        if showList {
            DeliverablesListPage(onBack: { showList = false })
                .environmentObject(app)
        } else {
            mainContent
        }
    }

    private var mainContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(
                    title: "交付物",
                    subtitle: "对话里直接生成，已生成内容按类型归档"
                ) {
                    Button("打开工作文档") {
                        _ = WorkDocumentsFolder.prepare()
                        app.showWorkDocuments = true
                    }
                    .buttonStyle(GhostButtonStyle())
                    Button("去对话生成") {
                        app.openChat(threadId: "group")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }

                VStack(alignment: .leading, spacing: 8) {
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
                .panel(padding: 18)

                Button {
                    showList = true
                } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Theme.accent.opacity(0.13))
                            Image(systemName: "square.stack.3d.up.fill")
                                .scaledFont(size: 17, weight: .semibold)
                                .foregroundStyle(Theme.accent)
                        }
                        .frame(width: 42, height: 42)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text("已生成")
                                    .scaledFont(size: 15, weight: .semibold)
                                    .foregroundStyle(Theme.text)
                                Text("\(sortedItems.count) 项")
                                    .scaledMono(10)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Theme.accent.opacity(0.13)))
                                    .foregroundStyle(Theme.accent)
                            }
                            Text("全部 \(count(.all)) · 海报 \(count(.poster)) · PPT \(count(.ppt)) · H5 \(count(.h5))")
                                .scaledFont(size: 11)
                                .foregroundStyle(Theme.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .panel(padding: 18)
                }
                .buttonStyle(.plain)

                Text("生成结果会回到群聊或小媒对话，并在「已生成」列表中按海报、PPT、H5 分类查看。")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.muted)
            }
            .padding(24)
        }
    }
}

struct DeliverablesListPage: View {
    @EnvironmentObject var app: AppState
    let onBack: () -> Void
    var embedded: Bool = false
    @State private var filter: DeliverableFilter = .all
    @State private var viewerImage: NSImage?
    @State private var viewerTitle = ""
    @State private var pendingDelete: DeliverableItem?

    private var sortedItems: [DeliverableItem] {
        app.deliverables.sorted { $0.createdAt > $1.createdAt }
    }

    private var filteredItems: [DeliverableItem] {
        sortedItems.filter { filter.matches($0.type) }
    }

    private func count(_ filter: DeliverableFilter) -> Int {
        sortedItems.filter { filter.matches($0.type) }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    if !embedded {
                        Button { onBack() } label: {
                            Label("返回交付物", systemImage: "chevron.left")
                        }
                        .buttonStyle(GhostButtonStyle())
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(embedded ? "交付物" : "已生成列表")
                            .scaledFont(size: embedded ? 15 : 20, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("按海报、PPT、H5 分类查看与下载")
                            .scaledFont(size: 11)
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    Text("共 \(sortedItems.count) 项")
                        .scaledMono(10)
                        .foregroundStyle(Theme.muted)
                }

                HStack(spacing: 8) {
                    ForEach(DeliverableFilter.allCases) { item in
                        let selected = filter == item
                        Button {
                            filter = item
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: item.symbol)
                                    .scaledFont(size: 10.5, weight: .semibold)
                                Text(item.title)
                                    .scaledFont(size: 11.5, weight: selected ? .semibold : .medium)
                                Text("\(count(item))")
                                    .scaledMono(9)
                                    .opacity(0.8)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(selected ? item.tint.opacity(0.16) : Theme.panel)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .stroke(selected ? item.tint.opacity(0.45) : Theme.border, lineWidth: 1)
                            )
                            .foregroundStyle(selected ? Theme.text : Theme.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if filteredItems.isEmpty {
                    EmptyHint(
                        symbol: "square.stack.3d.up",
                        title: "还没有\(filter == .all ? "交付物" : filter.title)",
                        detail: "在对话里让小媒生成海报、PPT 或 H5，完成后会自动出现在这里"
                    )
                    .panel(padding: 18)
                } else {
                    VStack(spacing: 10) {
                        ForEach(filteredItems) { item in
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
        .alert("删除这项交付物？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("删除", role: .destructive) {
                if let item = pendingDelete {
                    app.deleteDeliverable(item)
                }
                pendingDelete = nil
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("删除后会从 Mac 和移动端的已生成列表中同步移除。")
        }
    }

    private func row(_ item: DeliverableItem) -> some View {
        HStack(spacing: 12) {
            thumbnail(item)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundStyle(Theme.text)
                HStack(spacing: 6) {
                    Text(deliverableTypeLabel(item.type))
                        .scaledMono(9)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(deliverableTint(item.type).opacity(0.13)))
                        .foregroundStyle(deliverableTint(item.type))
                    Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                }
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
            Button("删除") {
                pendingDelete = item
            }
            .buttonStyle(DangerButtonStyle())
        }
        .panel(padding: 14)
    }

    @ViewBuilder
    private func thumbnail(_ item: DeliverableItem) -> some View {
        if (item.type == "poster" || item.type == "h5"),
           let path = item.path,
           let image = NSImage(contentsOfFile: path) {
            Button {
                viewerImage = image
                viewerTitle = item.title
            } label: {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
        } else {
            Image(systemName: deliverableSymbol(item.type))
                .scaledFont(size: 15, weight: .medium)
                .foregroundStyle(deliverableTint(item.type))
                .frame(width: 40, height: 40)
                .background(Circle().fill(deliverableTint(item.type).opacity(0.12)))
        }
    }
}
