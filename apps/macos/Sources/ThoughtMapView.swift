import SwiftUI
import OpenLawyerCore

// MARK: - 思路脑图弹窗

struct ThoughtMapSheet: View {
    let message: ChatMessage
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var document: ThoughtMapDocument?
    @State private var root = ThoughtMapNode(title: "工作思路")
    @State private var originalRoot: ThoughtMapNode?
    @State private var selectedID: String?
    @State private var loading = true
    @State private var errorText: String?
    @State private var dirty = false
    @State private var regenerating = false

    private var assistantName: String {
        document?.assistantName ?? app.assistants.first { $0.id == message.assistantId }?.name ?? "助理"
    }

    private var requestSummary: String {
        let raw = (document?.request.isEmpty == false ? document?.request : app.thoughtMapRequest(for: message)) ?? ""
        return raw.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)
            if loading {
                loadingView
            } else if let errorText {
                errorView(errorText)
            } else {
                mapArea
                Divider().overlay(Theme.border)
                inspector
            }
        }
        .frame(minWidth: 1020, idealWidth: 1140, maxWidth: .infinity, minHeight: 700, idealHeight: 780, maxHeight: .infinity)
        .background(Theme.bg)
        .task { await load() }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accent.opacity(0.14))
                Image(systemName: "map.fill")
                    .scaledFont(size: 16, weight: .medium)
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("思路脑图")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("展示\(assistantName)的思考与交付逻辑，不是技能")
                        .scaledFont(size: 9.5, weight: .medium)
                        .foregroundStyle(Theme.purple)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.purple.opacity(0.13)))
                }
                Text(requestSummary.isEmpty ? "查看工作思路；拖动节点调整从属关系，保存后按新思路重新整理交付内容" : "任务：\(String(requestSummary.prefix(92)))")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 12)

            if dirty {
                Button("还原") {
                    if let originalRoot {
                        root = originalRoot
                        selectedID = originalRoot.id
                        dirty = false
                    }
                }
                .buttonStyle(GhostButtonStyle())
                .help("还原为本次打开时的脑图")
            }
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
            Button {
                saveAndRegenerate()
            } label: {
                HStack(spacing: 6) {
                    if regenerating {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                    }
                    Text(regenerating ? "正在保存…" : (dirty ? "保存并重新调整" : "按此思路重新调整"))
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(loading || regenerating || document == nil)
            .help("保存修改后的思路脑图，并让\(assistantName)严格按新思路重新整理交付内容")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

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

    // MARK: 画布 + 节点编辑栏

    private var mapArea: some View {
        ThoughtMapCanvas(root: $root, selectedID: $selectedID) {
            dirty = true
        }
    }

    private var inspector: some View {
        let selected = root.findNode(id: selectedID ?? root.id) ?? root
        let isRoot = selected.id == root.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: isRoot ? "target" : "square.text.square")
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundStyle(isRoot ? Theme.accent : Theme.secondary)
                    Text(isRoot ? "选中：根节点" : "选中节点")
                        .scaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Theme.secondary)
                }
                TextField("节点标题", text: titleBinding(for: selected.id))
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11.5, weight: .medium)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    .frame(width: 240)
                TextField("节点说明（可选）", text: detailBinding(for: selected.id))
                    .textFieldStyle(.plain)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    .frame(maxWidth: .infinity)
            }

            HStack(spacing: 8) {
                Button {
                    addChild(to: selected.id)
                } label: {
                    Label("添加子节点", systemImage: "plus.circle")
                }
                .buttonStyle(GhostButtonStyle())

                Button {
                    moveSibling(selected.id, by: -1)
                } label: {
                    Label("上移", systemImage: "arrow.up")
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(isRoot)

                Button {
                    moveSibling(selected.id, by: 1)
                } label: {
                    Label("下移", systemImage: "arrow.down")
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(isRoot)

                Button {
                    outdent(selected.id)
                } label: {
                    Label("提升一级", systemImage: "arrow.up.left")
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(isRoot)

                Button {
                    deleteNode(selected.id)
                } label: {
                    Label("删除节点", systemImage: "trash")
                }
                .buttonStyle(DangerButtonStyle())
                .disabled(isRoot)

                Spacer()

                Text("拖动节点到另一个节点上可改变思路从属关系 · 修改后点“保存并重新调整”")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 11)
        .background(Theme.panel)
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
            return
        }
        let generated = await app.loadOrGenerateThoughtMap(for: message)
        document = generated
        root = generated.root
        originalRoot = generated.root
        selectedID = generated.root.id
        dirty = false
        loading = false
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
        if let newID = updated.addChild(parentId: id, title: "新思路", detail: "点击下方输入框补充说明") {
            root = updated
            selectedID = newID
            dirty = true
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
        // 让对话页看到“正在按新思路重新整理”的进度；关闭脑图弹窗即可。
        DispatchQueue.main.async {
            dismiss()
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
    let onChanged: () -> Void

    @State private var dragNodeID: String?
    @State private var dragPoint: CGPoint = .zero
    @State private var dragGrabOffset: CGSize = .zero
    @State private var dropTargetID: String?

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

        return VStack(alignment: .leading, spacing: 3) {
            Text(node.title.isEmpty ? "未命名思路" : node.title)
                .scaledFont(size: item.depth == 0 ? 13 : 12, weight: .semibold)
                .foregroundStyle(Theme.text)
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
        .zIndex(isDragging ? 20 : (isSelected ? 5 : 0))
        .onTapGesture {
            selectedID = node.id
        }
        .gesture(dragGesture(for: node, baseFrame: layout.frames[node.id] ?? frame, layout: layout))
        .help("拖动到另一个节点上可改变从属关系；点击选中后可编辑文字或调整顺序")
    }

    private func dragGesture(for node: ThoughtMapNode, baseFrame: CGRect, layout: MindMapLayout) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("mindmap"))
            .onChanged { value in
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
