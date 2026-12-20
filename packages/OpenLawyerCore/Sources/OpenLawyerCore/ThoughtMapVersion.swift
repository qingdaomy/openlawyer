import Foundation

// MARK: - 思路脑图版本记录

public enum ThoughtMapVersionSource: String, Codable, Sendable {
    case generated
    case edited
    case restored
    case regenerated

    public var label: String {
        switch self {
        case .generated: return "AI 生成"
        case .edited: return "律师保存"
        case .restored: return "恢复历史版本"
        case .regenerated: return "按新思路重调"
        }
    }
}

/// 思路脑图每次保存留下的时间版本快照。
public struct ThoughtMapVersion: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var messageId: String
    public var savedAt: Date
    public var root: ThoughtMapNode
    public var source: ThoughtMapVersionSource
    /// 一行摘要，便于列表展示。
    public var changeSummary: String
    /// 逐条变更细节。
    public var changes: [String]
    public var revisionCount: Int

    public var nodeCount: Int { root.nodeCount }

    public init(
        id: String = UUID().uuidString,
        messageId: String,
        savedAt: Date = Date(),
        root: ThoughtMapNode,
        source: ThoughtMapVersionSource,
        changeSummary: String,
        changes: [String],
        revisionCount: Int = 0
    ) {
        self.id = id
        self.messageId = messageId
        self.savedAt = savedAt
        self.root = root
        self.source = source
        self.changeSummary = changeSummary
        self.changes = changes
        self.revisionCount = revisionCount
    }
}

// MARK: - 脑图变更对比

public enum ThoughtMapDiff {
    private struct FlatNode {
        let id: String
        let title: String
        let detail: String
        let parentID: String?
        let parentTitle: String?
        let depth: Int
        let orderInParent: Int

        var displayTitle: String {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "未命名思路" : trimmed
        }
    }

    private static func flatten(
        _ node: ThoughtMapNode,
        parentID: String? = nil,
        parentTitle: String? = nil,
        depth: Int = 0,
        orderInParent: Int = 0,
        into result: inout [FlatNode]
    ) {
        result.append(FlatNode(
            id: node.id,
            title: node.title,
            detail: node.detail,
            parentID: parentID,
            parentTitle: parentTitle,
            depth: depth,
            orderInParent: orderInParent
        ))
        let ownTitle = node.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未命名思路" : node.title
        for (index, child) in node.children.enumerated() {
            flatten(child, parentID: node.id, parentTitle: ownTitle, depth: depth + 1, orderInParent: index, into: &result)
        }
    }

    /// 对比新旧脑图，返回律师可读的变更细节列表。
    public static func describeChanges(from old: ThoughtMapNode?, to new: ThoughtMapNode) -> [String] {
        guard let old else {
            let rootTitle = new.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "未命名思路" : new.title
            return ["生成初始思路脑图：共 \(new.nodeCount) 个节点，根节点「\(rootTitle)」"]
        }
        if old == new {
            return ["内容无变化（共 \(new.nodeCount) 个节点）"]
        }

        var oldFlat: [FlatNode] = []
        var newFlat: [FlatNode] = []
        flatten(old, into: &oldFlat)
        flatten(new, into: &newFlat)
        let oldByID = Dictionary(uniqueKeysWithValues: oldFlat.map { ($0.id, $0) })
        let newByID = Dictionary(uniqueKeysWithValues: newFlat.map { ($0.id, $0) })

        var changes: [String] = []

        // 新增节点（按新树顺序）
        for item in newFlat where oldByID[item.id] == nil {
            if let parent = item.parentTitle {
                changes.append("新增「\(item.displayTitle)」（挂在「\(parent)」下）")
            } else {
                changes.append("新增根节点「\(item.displayTitle)」")
            }
        }

        // 删除节点
        for item in oldFlat where newByID[item.id] == nil {
            changes.append("删除「\(item.displayTitle)」")
        }

        // 重命名 / 说明 / 从属调整
        for item in newFlat {
            guard let before = oldByID[item.id] else { continue }
            let oldTitle = before.title
            let newTitle = item.title
            if oldTitle != newTitle {
                changes.append("重命名「\(before.displayTitle)」→「\(item.displayTitle)」")
            }
            if before.detail != item.detail {
                changes.append("修改「\(item.displayTitle)」的说明")
            }
            if before.parentID != item.parentID {
                let from = before.parentTitle.map { "「\($0)」" } ?? "顶层"
                let to = item.parentTitle.map { "「\($0)」" } ?? "顶层"
                changes.append("调整从属：「\(item.displayTitle)」从\(from)移到\(to)下")
            }
        }

        // 同一父节点下既有子节点的相对顺序变化
        var seenParents = Set<String>()
        for item in newFlat {
            let key = item.parentID ?? "__root__"
            guard seenParents.insert(key).inserted else { continue }
            let oldChildren = oldFlat.filter { ($0.parentID ?? "__root__") == key }.map(\.id)
            let newChildren = newFlat.filter { ($0.parentID ?? "__root__") == key }.map(\.id)
            let commonOld = oldChildren.filter { newByID[$0] != nil }
            let commonNew = newChildren.filter { oldByID[$0] != nil }
            if commonOld != commonNew && commonOld.count > 1 {
                let parentTitle = item.parentTitle ?? (new.title.isEmpty ? "根节点" : new.title)
                changes.append("调整「\(parentTitle)」下子节点顺序")
            }
        }

        if changes.isEmpty {
            changes.append("内容已更新（共 \(new.nodeCount) 个节点）")
        }
        return changes
    }
}
