import XCTest
@testable import OpenLawyerCore

final class ThoughtMapTests: XCTestCase {
    private func sampleRoot() -> ThoughtMapNode {
        ThoughtMapNode(
            id: "root",
            title: "郑振律师代理案件检索",
            detail: "跨法院核验代理情况",
            children: [
                ThoughtMapNode(id: "a", title: "任务理解", detail: "律师/公司检索", children: [
                    ThoughtMapNode(id: "a1", title: "主体识别", detail: "郑振律师、青岛泰基置业有限公司"),
                    ThoughtMapNode(id: "a2", title: "地域判断", detail: "机构名不是地域限制")
                ]),
                ThoughtMapNode(id: "b", title: "类案检索", detail: "检索策略"),
                ThoughtMapNode(id: "c", title: "结论与交付", detail: "按法院层级输出")
            ]
        )
    }

    func testParsesJSONFromModelWithCodeFences() {
        let raw = """
        ```json
        {
          "title": "郑振律师代理案件检索",
          "detail": "跨法院核验代理情况",
          "children": [
            {"title": "任务理解", "detail": "明确律师、律所与公司", "children": []},
            {"title": "类案检索", "detail": "检索策略", "children": [
              {"title": "筛选标准", "detail": "关联公司与律师", "children": []}
            ]}
          ]
        }
        ```
        """
        let root = ThoughtMapGenerator.parseRoot(from: raw)
        XCTAssertNotNil(root)
        XCTAssertEqual(root?.title, "郑振律师代理案件检索")
        XCTAssertEqual(root?.children.count, 2)
        XCTAssertEqual(root?.children[1].children.first?.title, "筛选标准")
        XCTAssertNotNil(root?.children.first?.id)
    }

    func testInvalidJSONReturnsNil() {
        XCTAssertNil(ThoughtMapGenerator.parseRoot(from: "not json at all"))
        XCTAssertNil(ThoughtMapGenerator.parseRoot(from: "{}"))
    }

    func testHeuristicMapContainsCaseBranchesAndReplySections() {
        let items = [
            CaseSearchItem(id: "1", title: "某借款合同裁定书", court: "山东省高级人民法院", caseNo: "（2020）鲁执监38号"),
            CaseSearchItem(id: "2", title: "某执行裁定书", court: "山东省高级人民法院", caseNo: "（2020）鲁执监37号"),
            CaseSearchItem(id: "3", title: "某借款纠纷判决书", court: "青岛市市北区人民法院", caseNo: "（2018）鲁0203执异37号")
        ]
        let reply = """
        ## 一、检索范围与结果
        共检索到 3 篇真实文书。
        ## 二、类案分析
        法院层级覆盖省高院与基层法院。
        ## 三、结论与提示
        正式引用前请核对原文。
        """
        let root = ThoughtMapGenerator.heuristicRoot(
            request: "我想再让你查一下，山东天颐临律师事务所的郑振律师，他代理青岛泰基置业有限公司案件的情况。",
            reply: reply,
            caseItems: items,
            assistantName: "小文"
        )
        XCTAssertLessThanOrEqual(root.title.count, 22)
        XCTAssertTrue(root.children.contains { $0.title.contains("任务理解") })
        XCTAssertTrue(root.children.contains { $0.title.contains("类案检索与筛选") })
        let sections = root.children.first { $0.title.contains("分析与交付结构") }
        XCTAssertEqual(sections?.children.count, 3)
        XCTAssertTrue(root.children.contains { $0.title.contains("风险与核验") })
    }

    func testDragReparentNodeMovesSubtreeAndProtectsRootAndDescendants() {
        var document = ThoughtMapDocument(messageId: "m1", threadId: "group", taskId: "t1", request: "q", root: sampleRoot())
        // 把 a1 拖到 b 下面
        XCTAssertTrue(document.moveNode(id: "a1", toParent: "b"))
        let b = document.findNode(id: "b")
        XCTAssertEqual(b?.children.map(\.id), ["a1"])
        let a = document.findNode(id: "a")
        XCTAssertEqual(a?.children.map(\.id), ["a2"])

        // 不能把节点拖到自身或其其后代下
        XCTAssertFalse(document.moveNode(id: "b", toParent: "a1"))
        XCTAssertFalse(document.moveNode(id: "b", toParent: "b"))
        // 根节点不可移动
        XCTAssertFalse(document.moveNode(id: "root", toParent: "b"))
        // 节点可拖回顶层根节点
        XCTAssertTrue(document.moveNode(id: "a1", toParent: "root"))
        XCTAssertEqual(document.root.children.last?.id, "a1")
    }

    func testNodeIndentOutdentReorderEditRemoveAndOutline() {
        var document = ThoughtMapDocument(messageId: "m1", threadId: "group", taskId: "t1", request: "q", root: sampleRoot())
        // 同级上移
        XCTAssertTrue(document.moveSibling(id: "a2", by: -1))
        XCTAssertEqual(document.findNode(id: "a")?.children.map(\.id), ["a2", "a1"])
        // 提升一级：a1 挂到 root 下，排在 a 后
        XCTAssertTrue(document.outdentNode(id: "a1"))
        XCTAssertEqual(document.root.children.map(\.id), ["a", "a1", "b", "c"])
        // 根节点不可删除、不可上移
        XCTAssertFalse(document.removeNode(id: "root"))
        XCTAssertFalse(document.moveSibling(id: "root", by: 1))
        // 编辑节点文字
        XCTAssertTrue(document.updateNode(id: "b", title: "类案检索策略", detail: "按机构字号全文检索"))
        XCTAssertEqual(document.findNode(id: "b")?.title, "类案检索策略")
        // 删除子树
        XCTAssertTrue(document.removeNode(id: "a"))
        XCTAssertNil(document.findNode(id: "a"))
        XCTAssertNil(document.findNode(id: "a2"))
        // 添加子节点
        let newID = document.addChild(parentId: "c", title: "新增思路", detail: "补充说明")
        XCTAssertNotNil(newID)
        XCTAssertEqual(document.findNode(id: "c")?.children.last?.title, "新增思路")
        // 发送给模型的提纲保留层级与顺序
        let outline = document.outlineText()
        XCTAssertTrue(outline.contains("- "))
        XCTAssertTrue(outline.contains("  - "))
        XCTAssertTrue(outline.contains("类案检索策略：按机构字号全文检索"))
        XCTAssertTrue(outline.contains("新增思路：补充说明"))
    }

    func testStorePersistsThoughtMapAndDeletesByTask() throws {
        let store = try Store.inMemory()
        let document = ThoughtMapDocument(
            messageId: "msg-1",
            threadId: "group",
            taskId: "task-1",
            request: "查一下郑振律师代理案件",
            assistantId: "document",
            assistantName: "小文",
            root: sampleRoot(),
            revisedByLawyer: true,
            revisionCount: 2
        )
        try store.saveThoughtMap(document)
        let loaded = try XCTUnwrap(try store.thoughtMap(messageId: "msg-1"))
        XCTAssertEqual(loaded.root.title, document.root.title)
        XCTAssertEqual(loaded.root.children.count, 3)
        XCTAssertTrue(loaded.revisedByLawyer)
        XCTAssertEqual(loaded.revisionCount, 2)
        XCTAssertEqual(loaded.request, document.request)
        XCTAssertNil(try store.thoughtMap(messageId: "missing"))

        try store.deleteThoughtMaps(threadId: "group", taskId: "task-1")
        XCTAssertNil(try store.thoughtMap(messageId: "msg-1"))
    }
}
