import SwiftUI
import OpenLawyerCore

// MARK: - 思路脑图独立窗口（可全屏投屏共享讨论）

@MainActor
final class ThoughtMapWindowPresenter: NSObject, NSWindowDelegate {
    static let shared = ThoughtMapWindowPresenter()
    private var windows: [String: NSWindow] = [:]

    func open(message: ChatMessage, app: AppState) {
        if let existing = windows[message.id] {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let root = ThoughtMapSheet(message: message) { [weak self] in
            self?.close(messageId: message.id)
        }
        .environmentObject(app)
        let hosting = NSHostingView(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1220, height: 800),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "思路脑图"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 960, height: 620)
        window.contentView = hosting
        window.delegate = self
        window.collectionBehavior = [.fullScreenPrimary]
        window.center()
        windows[message.id] = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close(messageId: String) {
        guard let window = windows.removeValue(forKey: messageId) else { return }
        window.delegate = nil
        window.close()
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            windows = windows.filter { $0.value !== window }
        }
    }
}

// MARK: - 思路脑图弹窗

struct ThoughtMapSheet: View {
    let message: ChatMessage
    let onClose: () -> Void
    @EnvironmentObject var app: AppState

    @State private var document: ThoughtMapDocument?
    @State private var root = ThoughtMapNode(title: "工作思路")
    @State private var originalRoot: ThoughtMapNode?
    @State private var selectedID: String?
    @State private var loading = true
    @State private var errorText: String?
    @State private var dirty = false
    @State private var regenerating = false
    @State private var isFullScreen = false
    @State private var editRequestID: String?
    @State private var showVersions = false
    @State private var versions: [ThoughtMapVersion] = []
    @State private var previewVersion: ThoughtMapVersion?

    private static let versionTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    private var assistantName: String {
        document?.assistantName ?? app.assistants.first { $0.id == message.assistantId }?.name ?? "助理"
    }

    private var requestSummary: String {
        let raw = (document?.request.isEmpty == false ? document?.request : app.thoughtMapRequest(for: message)) ?? ""
        return raw.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider().overlay(Theme.border)
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    if let previewVersion {
                        previewBanner(previewVersion)
                        Divider().overlay(Theme.border)
                        previewCanvas(previewVersion)
                    } else {
                        toolBar
                        Divider().overlay(Theme.border)
                        if loading {
                            loadingView
                        } else if let errorText {
                            errorView(errorText)
                        } else {
                            mapArea
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if showVersions {
                    Divider().overlay(Theme.border)
                    versionPanel
                        .frame(width: 330)
                        .transition(.move(edge: .trailing))
                }
            }
        }
        .frame(minWidth: 960, maxWidth: .infinity, minHeight: 620, maxHeight: .infinity)
        .background(Theme.bg)
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didEnterFullScreenNotification)) { note in
            guard (note.object as? NSWindow)?.title == "思路脑图" else { return }
            isFullScreen = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didExitFullScreenNotification)) { note in
            guard (note.object as? NSWindow)?.title == "思路脑图" else { return }
            isFullScreen = false
        }
    }

    // MARK: 顶部第一行：标题 / 全屏 / 还原 / 关闭 / 保存并重新调整

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accent.opacity(0.14))
                Image(systemName: "map.fill")
                    .scaledFont(size: 16, weight: .medium)
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text("思路脑图")
                        .scaledFont(size: 15.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("展示\(assistantName)的思考与交付逻辑 · 不是技能")
                        .scaledFont(size: 9.5, weight: .medium)
                        .foregroundStyle(Theme.purple)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.purple.opacity(0.13)))
                }
                Text(requestSummary.isEmpty ? "拖动节点调整思路从属关系，保存后按新思路重新整理交付内容" : "任务：\(String(requestSummary.prefix(100)))")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            topIconButton(
                title: isFullScreen ? "退出全屏" : "全屏",
                symbol: isFullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                help: isFullScreen ? "退出全屏，回到窗口" : "全屏展示脑图，方便投屏共享、一起讨论修改"
            ) {
                toggleFullScreen()
            }

            topIconButton(
                title: "版本\(versions.isEmpty ? "" : " \(versions.count)")",
                symbol: "clock.arrow.circlepath",
                help: "查看每个时间点的历史版本与变更细节，可随时恢复到指定时间版本",
                active: showVersions
            ) {
                showVersions.toggle()
                if showVersions { reloadVersions() }
            }

            if dirty {
                topIconButton(title: "还原", symbol: "arrow.counterclockwise", help: "还原为本次打开时的脑图") {
                    if let originalRoot {
                        root = originalRoot
                        selectedID = originalRoot.id
                        dirty = false
                    }
                }
            }

            topIconButton(title: "关闭", symbol: "xmark", help: "关闭思路脑图（不保存本次修改）") {
                onClose()
            }

            Button {
                saveAndRegenerate()
            } label: {
                HStack(spacing: 6) {
                    if regenerating {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                    }
                    Text(regenerating ? "正在保存…" : "保存并重新调整")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(loading || regenerating || document == nil)
            .help("保存修改后的思路脑图，并按新思路重新调整输出内容")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func topIconButton(
        title: String,
        symbol: String,
        help: String,
        active: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .scaledFont(size: 11.5, weight: .semibold)
                Text(title)
                    .scaledFont(size: 11.5, weight: .medium)
            }
            .foregroundStyle(active ? Theme.accent : Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? Theme.accent.opacity(0.13) : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(active ? Theme.accent.opacity(0.6) : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: 顶部第二行：选中节点编辑 + 全部节点操作工具（带图标）

    @ViewBuilder
    private var toolBar: some View {
        if !loading && errorText == nil, let document {
            let selected = root.findNode(id: selectedID ?? root.id) ?? root
            let isRoot = selected.id == root.id
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "cursorarrow.rays")
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.accent)
                        Text(isRoot ? "根节点" : "选中")
                            .scaledFont(size: 10.5, weight: .semibold)
                            .foregroundStyle(Theme.secondary)
                    }
                    .padding(.trailing, 2)

                    HStack(spacing: 5) {
                        Image(systemName: "pencil")
                            .scaledFont(size: 10, weight: .medium)
                            .foregroundStyle(Theme.muted)
                        TextField("节点标题", text: titleBinding(for: selected.id))
                            .textFieldStyle(.plain)
                            .scaledFont(size: 11.5, weight: .medium)
                            .foregroundStyle(Theme.text)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(width: 220)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.border, lineWidth: 1))

                    HStack(spacing: 5) {
                        Image(systemName: "text.alignleft")
                            .scaledFont(size: 10, weight: .medium)
                            .foregroundStyle(Theme.muted)
                        TextField("节点说明（可选）", text: detailBinding(for: selected.id))
                            .textFieldStyle(.plain)
                            .scaledFont(size: 11.5)
                            .foregroundStyle(Theme.text)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(width: 260)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.border, lineWidth: 1))

                    toolDivider

                    nodeToolButton(title: "子节点", symbol: "plus.circle.fill", tint: Theme.accent, help: "在选中节点下添加一个子节点") {
                        addChild(to: selected.id)
                    }
                    nodeToolButton(title: "上移", symbol: "arrow.up.circle.fill", tint: Theme.secondary, help: "同一层级中上移", disabled: isRoot) {
                        moveSibling(selected.id, by: -1)
                    }
                    nodeToolButton(title: "下移", symbol: "arrow.down.circle.fill", tint: Theme.secondary, help: "同一层级中下移", disabled: isRoot) {
                        moveSibling(selected.id, by: 1)
                    }
                    nodeToolButton(title: "提升一级", symbol: "arrow.up.left.circle.fill", tint: Theme.teal, help: "提升一级：移到父节点的同级", disabled: isRoot) {
                        outdent(selected.id)
                    }
                    nodeToolButton(title: "删除", symbol: "trash.circle.fill", tint: Theme.red, help: "删除选中节点及其子节点", disabled: isRoot) {
                        deleteNode(selected.id)
                    }

                    toolDivider

                    HStack(spacing: 5) {
                        Image(systemName: "hand.draw.fill")
                            .scaledFont(size: 10, weight: .medium)
                            .foregroundStyle(Theme.muted)
                        Text("拖动节点调整从属关系 · 双击节点原地编辑")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    .padding(.leading, 2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .background(Theme.panel)
        }
    }

    private var toolDivider: some View {
        Rectangle()
            .fill(Theme.border)
            .frame(width: 1, height: 22)
            .padding(.horizontal, 2)
    }

    private func nodeToolButton(
        title: String,
        symbol: String,
        tint: Color,
        help: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(disabled ? Theme.muted.opacity(0.5) : tint)
                Text(title)
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundStyle(disabled ? Theme.muted.opacity(0.6) : Theme.text)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    // MARK: 历史版本面板与预览

    private func versionTime(_ date: Date) -> String {
        Self.versionTimeFormatter.string(from: date)
    }

    private var versionPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "clock.arrow.circlepath")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text("版本记录")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("每次保存都会记录时间与变更细节")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                Button {
                    previewVersion = nil
                    showVersions = false
                } label: {
                    Image(systemName: "xmark")
                        .scaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Theme.panelAlt))
                }
                .buttonStyle(.plain)
                .help("收起版本记录")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            Divider().overlay(Theme.border)

            if versions.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock")
                        .scaledFont(size: 22)
                        .foregroundStyle(Theme.muted)
                    Text("暂无历史版本")
                        .scaledFont(size: 11.5, weight: .medium)
                        .foregroundStyle(Theme.secondary)
                    Text("保存后会自动生成带时间与变更细节的版本。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(20)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(Array(versions.enumerated()), id: \.element.id) { index, version in
                            versionCard(version, number: versions.count - index, isCurrent: index == 0)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .background(Theme.panel)
    }

    private func versionCard(_ version: ThoughtMapVersion, number: Int, isCurrent: Bool) -> some View {
        let isPreviewing = previewVersion?.id == version.id
        return Button {
            previewVersion = version
            editRequestID = nil
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text("v\(number)")
                        .scaledFont(size: 11.5, weight: .bold)
                        .foregroundStyle(isPreviewing ? Theme.accent : Theme.text)
                    Text(version.source.label)
                        .scaledFont(size: 9, weight: .medium)
                        .foregroundStyle(version.source == .restored ? Theme.amber : Theme.purple)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill((version.source == .restored ? Theme.amber : Theme.purple).opacity(0.12)))
                    if isCurrent {
                        Text("最新")
                            .scaledFont(size: 9, weight: .medium)
                            .foregroundStyle(Theme.green)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.green.opacity(0.12)))
                    }
                    Spacer(minLength: 2)
                    if isPreviewing {
                        Image(systemName: "eye.fill")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.accent)
                    }
                }
                HStack(spacing: 5) {
                    Image(systemName: "clock")
                        .scaledFont(size: 9)
                        .foregroundStyle(Theme.secondary)
                    Text(versionTime(version.savedAt))
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.text)
                }
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(version.changes.enumerated()), id: \.offset) { _, change in
                        HStack(alignment: .top, spacing: 4) {
                            Text("•")
                                .scaledFont(size: 9)
                                .foregroundStyle(Theme.muted)
                            Text(change)
                                .scaledFont(size: 9.5)
                                .foregroundStyle(Theme.secondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if isPreviewing && !isCurrent {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.utcforward.circle.fill")
                            .scaledFont(size: 10)
                        Text("点击顶部「恢复到此版本」回到该时间点")
                            .scaledFont(size: 9)
                    }
                    .foregroundStyle(Theme.accent)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isPreviewing ? Theme.accent.opacity(0.10) : Theme.panelAlt)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isPreviewing ? Theme.accent : Theme.border, lineWidth: isPreviewing ? 1.6 : 1)
            )
        }
        .buttonStyle(.plain)
        .help("查看 \(versionTime(version.savedAt)) 的版本")
    }

    private func previewBanner(_ version: ThoughtMapVersion) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "eye.fill")
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.amber)
            Text("正在查看 \(versionTime(version.savedAt)) 的历史版本（只读）")
                .scaledFont(size: 11, weight: .medium)
                .foregroundStyle(Theme.text)
            Text(version.source.label)
                .scaledFont(size: 9, weight: .medium)
                .foregroundStyle(Theme.purple)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Theme.purple.opacity(0.12)))
            Spacer(minLength: 8)
            Button {
                previewVersion = nil
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.uturn.backward")
                        .scaledFont(size: 10, weight: .semibold)
                    Text("返回当前编辑")
                        .scaledFont(size: 10.5, weight: .medium)
                }
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                restorePreview(version)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.utcforward.circle.fill")
                        .scaledFont(size: 10.5, weight: .semibold)
                    Text("恢复到此版本")
                        .scaledFont(size: 10.5, weight: .semibold)
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.accent))
            }
            .buttonStyle(.plain)
            .help("恢复到 \(versionTime(version.savedAt)) 的脑图版本；恢复动作本身也会记录为一个新版本")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.amber.opacity(0.07))
    }

    private func previewCanvas(_ version: ThoughtMapVersion) -> some View {
        ThoughtMapCanvas(
            root: .constant(version.root),
            selectedID: .constant(nil),
            editRequestID: .constant(nil),
            readOnly: true,
            onChanged: {}
        )
    }

    private func reloadVersions() {
        versions = app.thoughtMapVersions(for: message.id)
        if let previewVersion, !versions.contains(where: { $0.id == previewVersion.id }) {
            self.previewVersion = nil
        }
    }

    private func restorePreview(_ version: ThoughtMapVersion) {
        guard let restored = app.restoreThoughtMapVersion(version, for: message) else { return }
        document = restored
        root = restored.root
        originalRoot = restored.root
        selectedID = restored.root.id
        dirty = false
        previewVersion = nil
        reloadVersions()
    }

    // MARK: 画布

    private var loadingView: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("正在梳理\(assistantName)的工作思路…")
                .scaledFont(size: 12.5, weight: .medium)
                .foregroundStyle(Theme.text)
            Text("会结合本次需求、交付内容和检索结果生成可拖拽调整的思路脑图。")
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorView(_ text: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .scaledFont(size: 24)
                .foregroundStyle(Theme.amber)
            Text(text)
                .scaledFont(size: 12)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            Button("重试") {
                Task { await load(forceRegenerate: true) }
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var mapArea: some View {
        ThoughtMapCanvas(root: $root, selectedID: $selectedID, editRequestID: $editRequestID) {
            dirty = true
        }
    }

    // MARK: 全屏

    private func fullScreenWindow() -> NSWindow? {
        if let key = NSApp.keyWindow, !key.isSheet, key.title == "思路脑图" { return key }
        return NSApp.windows.first { $0.isVisible && !$0.isSheet && $0.title == "思路脑图" }
    }

    private func toggleFullScreen() {
        if let window = fullScreenWindow() {
            window.toggleFullScreen(nil)
        } else {
            isFullScreen.toggle()
        }
    }

    // MARK: 数据绑定与操作

    private func load(forceRegenerate: Bool = false) async {
        loading = true
        errorText = nil
        regenerating = false
        if !forceRegenerate, let existing = app.thoughtMap(for: message.id) {
            document = existing
            root = existing.root
            originalRoot = existing.root
            selectedID = existing.root.id
            dirty = false
            loading = false
            reloadVersions()
            return
        }
        let generated = await app.loadOrGenerateThoughtMap(for: message)
        document = generated
        root = generated.root
        originalRoot = generated.root
        selectedID = generated.root.id
        dirty = false
        loading = false
        reloadVersions()
    }

    private func titleBinding(for id: String) -> Binding<String> {
        Binding(
            get: { root.findNode(id: id)?.title ?? "" },
            set: { newValue in
                guard let node = root.findNode(id: id) else { return }
                var updated = root
                if updated.updateNode(id: id, title: newValue, detail: node.detail) {
                    root = updated
                    dirty = true
                }
            }
        )
    }

    private func detailBinding(for id: String) -> Binding<String> {
        Binding(
            get: { root.findNode(id: id)?.detail ?? "" },
            set: { newValue in
                guard let node = root.findNode(id: id) else { return }
                var updated = root
                if updated.updateNode(id: id, title: node.title, detail: newValue) {
                    root = updated
                    dirty = true
                }
            }
        )
    }

    private func addChild(to id: String) {
        var updated = root
        if let newID = updated.addChild(parentId: id, title: "", detail: "") {
            root = updated
            selectedID = newID
            dirty = true
            // 新子节点直接进入原地编辑，键盘输入即可命名。
            editRequestID = newID
        }
    }

    private func moveSibling(_ id: String, by offset: Int) {
        var updated = root
        if updated.moveSibling(id: id, by: offset) {
            root = updated
            dirty = true
        }
    }

    private func outdent(_ id: String) {
        var updated = root
        if updated.outdentNode(id: id) {
            root = updated
            dirty = true
        }
    }

    private func deleteNode(_ id: String) {
        guard id != root.id else { return }
        var updated = root
        if updated.removeNode(id: id) {
            root = updated
            selectedID = updated.id
            dirty = true
        }
    }

    private func saveAndRegenerate() {
        guard var doc = document, !regenerating else { return }
        doc.root = root
        let saved = app.saveThoughtMap(doc)
        document = saved
        dirty = false
        regenerating = true
        app.regenerateWithThoughtMap(saved, for: message)
        DispatchQueue.main.async { [onClose] in
            onClose()
        }
    }
}

// MARK: - 可拖拽脑图画布

private struct MindMapLayout {
    struct NodeItem: Identifiable {
        let node: ThoughtMapNode
        let depth: Int
        var id: String { node.id }
    }

    let frames: [String: CGRect]
    let nodes: [NodeItem]
    let edges: [(parent: String, child: String)]
    let size: CGSize

    static func compute(root: ThoughtMapNode) -> MindMapLayout {
        let nodeWidth: CGFloat = 206
        let nodeHeight: CGFloat = 82
        let gapX: CGFloat = 64
        let gapY: CGFloat = 16
        let padding: CGFloat = 28

        var frames: [String: CGRect] = [:]
        var nodes: [NodeItem] = []
        var edges: [(parent: String, child: String)] = []
        var nextY = padding

        func place(_ node: ThoughtMapNode, depth: Int) -> CGFloat {
            nodes.append(NodeItem(node: node, depth: depth))
            let x = padding + CGFloat(depth) * (nodeWidth + gapX)
            if node.children.isEmpty {
                let frame = CGRect(x: x, y: nextY, width: nodeWidth, height: nodeHeight)
                frames[node.id] = frame
                nextY += nodeHeight + gapY
                return frame.midY
            }
            var childCenters: [CGFloat] = []
            for child in node.children {
                edges.append((node.id, child.id))
                childCenters.append(place(child, depth: depth + 1))
            }
            let centerY = ((childCenters.first ?? nextY) + (childCenters.last ?? nextY)) / 2
            let frame = CGRect(x: x, y: centerY - nodeHeight / 2, width: nodeWidth, height: nodeHeight)
            frames[node.id] = frame
            return centerY
        }

        _ = place(root, depth: 0)
        let maxX = frames.values.map(\.maxX).max() ?? padding + nodeWidth
        let maxY = frames.values.map(\.maxY).max() ?? padding + nodeHeight
        return MindMapLayout(
            frames: frames,
            nodes: nodes,
            edges: edges,
            size: CGSize(width: maxX + padding, height: max(padding + nodeHeight + padding, maxY + padding))
        )
    }
}

private struct ThoughtMapCanvas: View {
    @Binding var root: ThoughtMapNode
    @Binding var selectedID: String?
    @Binding var editRequestID: String?
    var readOnly: Bool = false
    let onChanged: () -> Void

    @State private var dragNodeID: String?
    @State private var dragPoint: CGPoint = .zero
    @State private var dragGrabOffset: CGSize = .zero
    @State private var dropTargetID: String?
    @State private var editingNodeID: String?
    @FocusState private var inlineTitleFocused: Bool
    @FocusState private var inlineDetailFocused: Bool

    var body: some View {
        let layout = MindMapLayout.compute(root: root)
        ScrollView([.horizontal, .vertical]) {
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for edge in layout.edges {
                        guard let parentFrame = displayedFrame(edge.parent, in: layout),
                              let childFrame = displayedFrame(edge.child, in: layout) else { continue }
                        let start = CGPoint(x: parentFrame.maxX, y: parentFrame.midY)
                        let end = CGPoint(x: childFrame.minX, y: childFrame.midY)
                        let dx = max(28, (end.x - start.x) * 0.45)
                        var path = Path()
                        path.move(to: start)
                        path.addCurve(
                            to: end,
                            control1: CGPoint(x: start.x + dx, y: start.y),
                            control2: CGPoint(x: end.x - dx, y: end.y)
                        )
                        let active = dragNodeID != nil && (edge.parent == dragNodeID || edge.child == dragNodeID)
                        context.stroke(
                            path,
                            with: .color(active ? Theme.accent.opacity(0.7) : Theme.border.opacity(0.9)),
                            lineWidth: active ? 2.2 : 1.6
                        )
                    }
                }
                .frame(width: layout.size.width, height: layout.size.height)

                ForEach(layout.nodes) { item in
                    nodeView(item, layout: layout)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
            .coordinateSpace(name: "mindmap")
            .padding(8)
        }
        .background(
            ZStack {
                Theme.bg
                GeometryReader { proxy in
                    Path { path in
                        let step: CGFloat = 24
                        var x: CGFloat = 0
                        while x <= proxy.size.width {
                            path.move(to: CGPoint(x: x, y: 0))
                            path.addLine(to: CGPoint(x: x, y: proxy.size.height))
                            x += step
                        }
                        var y: CGFloat = 0
                        while y <= proxy.size.height {
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                            y += step
                        }
                    }
                    .stroke(Theme.border.opacity(0.16), lineWidth: 0.5)
                }
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            if let request = editRequestID {
                beginEditing(request)
                editRequestID = nil
            }
        }
        .onChange(of: editRequestID) { _, newValue in
            guard let request = newValue else { return }
            beginEditing(request)
            editRequestID = nil
        }
    }

    private func beginEditing(_ id: String) {
        guard !readOnly else { return }
        selectedID = id
        editingNodeID = id
        DispatchQueue.main.async {
            inlineTitleFocused = true
        }
    }

    private func endEditing() {
        editingNodeID = nil
        inlineTitleFocused = false
        inlineDetailFocused = false
    }

    private func titleBinding(for id: String) -> Binding<String> {
        Binding(
            get: { root.findNode(id: id)?.title ?? "" },
            set: { newValue in
                guard let node = root.findNode(id: id) else { return }
                var updated = root
                if updated.updateNode(id: id, title: newValue, detail: node.detail) {
                    root = updated
                    onChanged()
                }
            }
        )
    }

    private func detailBinding(for id: String) -> Binding<String> {
        Binding(
            get: { root.findNode(id: id)?.detail ?? "" },
            set: { newValue in
                guard let node = root.findNode(id: id) else { return }
                var updated = root
                if updated.updateNode(id: id, title: node.title, detail: newValue) {
                    root = updated
                    onChanged()
                }
            }
        )
    }

    private func displayedFrame(_ id: String, in layout: MindMapLayout) -> CGRect? {
        guard let base = layout.frames[id] else { return nil }
        if dragNodeID == id {
            return CGRect(
                x: dragPoint.x - dragGrabOffset.width,
                y: dragPoint.y - dragGrabOffset.height,
                width: base.width,
                height: base.height
            )
        }
        return base
    }

    private func nodeView(_ item: MindMapLayout.NodeItem, layout: MindMapLayout) -> some View {
        let node = item.node
        let frame = displayedFrame(node.id, in: layout) ?? .zero
        let isSelected = selectedID == node.id
        let isDragging = dragNodeID == node.id
        let isDropTarget = dropTargetID == node.id && dragNodeID != node.id
        let isRoot = item.depth == 0

        let fill: Color = {
            if isDropTarget { return Theme.green.opacity(0.16) }
            if isDragging { return Theme.panel }
            if isRoot { return Theme.accent.opacity(isSelected ? 0.24 : 0.16) }
            if item.depth == 1 { return Theme.panel }
            return Theme.panelAlt
        }()
        let stroke: Color = {
            if isDropTarget { return Theme.green }
            if isSelected { return Theme.accent }
            if isRoot { return Theme.accent.opacity(0.55) }
            return Theme.border
        }()
        let lineWidth: CGFloat = isDropTarget ? 2.5 : (isSelected ? 2 : 1)

        let isEditing = editingNodeID == node.id
        return VStack(alignment: .leading, spacing: 3) {
            if isEditing {
                TextField("输入思路标题…", text: titleBinding(for: node.id))
                    .textFieldStyle(.plain)
                    .scaledFont(size: item.depth == 0 ? 13 : 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                    .focused($inlineTitleFocused)
                    .onSubmit { inlineDetailFocused = true }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.accent.opacity(0.10)))
                TextField("输入说明（可选），回车完成", text: detailBinding(for: node.id))
                    .textFieldStyle(.plain)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.secondary)
                    .focused($inlineDetailFocused)
                    .onSubmit { endEditing() }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.accent.opacity(0.06)))
                Text("双击节点即可原地修改 · 回车完成")
                    .scaledFont(size: 8.5)
                    .foregroundStyle(Theme.muted)
                    .padding(.leading, 2)
            } else {
                Text(node.title.isEmpty ? "双击输入思路…" : node.title)
                    .scaledFont(size: item.depth == 0 ? 13 : 12, weight: .semibold)
                    .foregroundStyle(node.title.isEmpty ? Theme.muted : Theme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !node.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(node.detail)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if isDropTarget {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down.right.circle.fill")
                        .scaledFont(size: 9)
                    Text("松手挂到此思路下")
                        .scaledFont(size: 9, weight: .medium)
                }
                .foregroundStyle(Theme.green)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: frame.width, height: frame.height, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(stroke, lineWidth: lineWidth))
        .shadow(color: Color.black.opacity(isDragging ? 0.22 : 0.06), radius: isDragging ? 12 : 3, y: isDragging ? 6 : 1)
        .scaleEffect(isDragging ? 1.03 : 1)
        .opacity(isDragging ? 0.97 : 1)
        .position(x: frame.midX, y: frame.midY)
        .zIndex(isEditing ? 30 : (isDragging ? 20 : (isSelected ? 5 : 0)))
        .onTapGesture(count: 2) {
            guard !readOnly else { return }
            beginEditing(node.id)
        }
        .onTapGesture {
            guard !readOnly else { return }
            selectedID = node.id
        }
        .gesture(
            dragGesture(for: node, baseFrame: layout.frames[node.id] ?? frame, layout: layout),
            including: (isEditing || readOnly) ? .none : .all
        )
        .onExitCommand {
            if isEditing { endEditing() }
        }
        .help(readOnly ? "历史版本只读预览；点击上方「恢复到此版本」回到该时间点" : "拖动到另一个节点上可改变从属关系；双击节点原地编辑文字")
    }

    private func dragGesture(for node: ThoughtMapNode, baseFrame: CGRect, layout: MindMapLayout) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("mindmap"))
            .onChanged { value in
                if editingNodeID == node.id { return }
                if dragNodeID != node.id {
                    dragNodeID = node.id
                    selectedID = node.id
                    dragGrabOffset = CGSize(
                        width: value.startLocation.x - baseFrame.minX,
                        height: value.startLocation.y - baseFrame.minY
                    )
                }
                dragPoint = value.location
                dropTargetID = validDropTarget(at: value.location, draggedID: node.id, layout: layout)
            }
            .onEnded { value in
                let target = validDropTarget(at: value.location, draggedID: node.id, layout: layout)
                if let target, target != node.id {
                    var updated = root
                    if updated.moveNode(id: node.id, toParent: target) {
                        root = updated
                        selectedID = node.id
                        onChanged()
                    }
                }
                dragNodeID = nil
                dropTargetID = nil
                dragPoint = .zero
                dragGrabOffset = .zero
            }
    }

    private func validDropTarget(at point: CGPoint, draggedID: String, layout: MindMapLayout) -> String? {
        guard let dragged = root.findNode(id: draggedID) else { return nil }
        let candidates = layout.frames.filter { id, frame in
            id != draggedID && !dragged.containsNode(id: id) && frame.contains(point)
        }
        return candidates.min(by: { $0.value.width * $0.value.height < $1.value.width * $1.value.height })?.key
    }
}
