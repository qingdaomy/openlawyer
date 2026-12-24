import XCTest
@testable import OpenLawyerCore

final class ChatTaskResolverTests: XCTestCase {
    private func user(_ id: String, _ text: String, taskId: String? = nil) -> ChatMessage {
        ChatMessage(id: id, role: "user", text: text, threadId: "group", taskId: taskId ?? id)
    }

    private func assistant(
        _ id: String,
        _ text: String,
        taskId: String,
        quickReplies: [String]? = nil
    ) -> ChatMessage {
        ChatMessage(
            id: id,
            role: "assistant",
            assistantId: "content",
            text: text,
            threadId: "group",
            taskId: taskId,
            quickReplies: quickReplies
        )
    }

    func testActiveTaskIgnoresLaterCompletionFromOtherTask() throws {
        let script = assistant(
            "a1",
            "标题：试用期被辞退怎么办\n口播文案……\n片头片尾用默认，还是你给一句？",
            taskId: "u1",
            quickReplies: ChatQuickReplies.videoScript
        )
        let otherReply = ChatMessage(
            id: "a2",
            role: "assistant",
            assistantId: "document",
            text: "律师函草稿如下：……",
            threadId: "group",
            taskId: "u2"
        )
        let videoDone = assistant(
            "a3",
            "成片已生成（墨金律师风格），请审片。确认通过后我再安排发布。",
            taskId: "u1",
            quickReplies: ChatQuickReplies.videoReview
        )
        let messages = [
            user("u1", "做一条试用期辞退的视频"),
            script,
            user("u2", "帮我起草一份律师函"),
            otherReply,
            videoDone
        ]

        let active = try XCTUnwrap(ChatTaskResolver.activeTask(in: messages))
        XCTAssertEqual(active.taskId, "u2")
        XCTAssertEqual(active.lastReply?.id, "a2")
        let roleKey = "document"
        let replies = ChatQuickReplies.suggestions(
            for: try XCTUnwrap(active.lastReply),
            assistantRoleKey: roleKey
        )
        XCTAssertFalse(replies.contains("审片通过"))

        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "审片通过", in: messages),
            "u1"
        )
    }

    func testFollowUpResolvesToExplicitQuickReplyTask() {
        let messages = [
            user("u1", "做一条视频"),
            assistant(
                "a1",
                "标题：测试标题\n这是足够长的口播文案。\n片头片尾用默认，还是你给一句？",
                taskId: "u1",
                quickReplies: ChatQuickReplies.videoScript
            ),
            user("u2", "帮我查一下明天的日程"),
            ChatMessage(
                id: "a2",
                role: "assistant",
                assistantId: "schedule",
                text: "明天暂无日程。",
                threadId: "group",
                taskId: "u2"
            )
        ]
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "直接进成片", in: messages),
            "u1"
        )
        XCTAssertNil(
            ChatTaskResolver.resolveTaskId(for: "帮我新建客户李总", in: messages)
        )
    }

    func testQuickRepliesFollowStageNotStaleContext() {
        XCTAssertEqual(
            ChatQuickReplies.suggestions(for: "审片已通过。请选择要发布的平台，直接输入即可：\n全部发布 / 抖音 / 小红书 / 视频号 / 快手"),
            ChatQuickReplies.platformSelection
        )
        XCTAssertEqual(
            ChatQuickReplies.suggestions(for: "开始按律师专属墨金风格制作成片，完成后我第一时间发到这里，请你审片。"),
            []
        )
        XCTAssertEqual(
            ChatQuickReplies.suggestions(for: "发布已确认，正在上传到已登录平台并完成发布。完成后我会把结果发回这里。"),
            []
        )
        XCTAssertEqual(
            ChatQuickReplies.suggestions(for: "成片已生成（墨金律师风格），请审片。确认通过后我再安排发布。"),
            ChatQuickReplies.videoReview
        )
        XCTAssertEqual(
            ChatQuickReplies.suggestions(for: "标题：测试标题\n正文……\n片头片尾用默认，还是你给一句？"),
            ChatQuickReplies.videoScript
        )
        // 模型常见格式：没有“标题：”冒号，只有“**发布标题**”和“推荐：”
        let modelScript = "**《试用期辞退》口播稿**\n\n【0–3秒】\n公司辞退你，通知上写试用期不合格。\n\n**发布标题**\n推荐：试用期辞退只写不合格可能赔双倍\n备选一：试用期辞了人公司反而赔钱"
        XCTAssertEqual(
            ChatQuickReplies.suggestions(for: modelScript, assistantRoleKey: "content"),
            ["直接进成片", "自定义片头片尾", "再改一版"]
        )
    }

    func testAwaitingFollowUpHidesOldQuickReplies() {
        let messages = [
            user("u1", "做一条视频"),
            assistant(
                "a1",
                "标题：测试\n这是足够长的口播文案。\n片头片尾用默认，还是你给一句？",
                taskId: "u1",
                quickReplies: ChatQuickReplies.videoScript
            ),
            user("u2", "默认", taskId: "u1")
        ]
        let active = ChatTaskResolver.activeTask(in: messages)
        XCTAssertEqual(active?.taskId, "u1")
        XCTAssertEqual(active?.isAwaitingReply, true)
    }

    func testHistoryExcludesOtherPendingTask() {
        let messages = [
            user("u1", "做一条视频"),
            assistant("a1", "好的，文案如下……", taskId: "u1"),
            user("u2", "另一个还没回复的需求"),
            user("u3", "新需求")
        ]
        let history = ChatTaskResolver.history(for: "u3", in: messages, excludingMessageId: "u3")
        XCTAssertFalse(history.contains { $0.id == "u2" })
        XCTAssertTrue(history.contains { $0.id == "u1" })
        XCTAssertTrue(history.contains { $0.id == "a1" })
    }

    func testFollowUpHistoryExcludesLaterUnrelatedTask() {
        let messages = [
            user("u1", "做一条视频"),
            assistant("a1", "标题：测试\n口播文案如下……", taskId: "u1"),
            user("u2", "新增客户测试错行"),
            ChatMessage(id: "a2", role: "assistant", assistantId: "client", text: "已新建客户", threadId: "group", taskId: "u2"),
            user("u3", "默认", taskId: "u1")
        ]
        let history = ChatTaskResolver.history(for: "u1", in: messages, excludingMessageId: "u3")
        XCTAssertTrue(history.contains { $0.id == "u1" })
        XCTAssertTrue(history.contains { $0.id == "a1" })
        XCTAssertFalse(history.contains { $0.id == "u2" })
        XCTAssertFalse(history.contains { $0.id == "a2" })
    }

    func testStorePersistsAttachmentContextSeparatelyFromVisibleText() throws {
        let store = try Store.inMemory()
        let full = "请阅读以下律师上传的文档内容，并据此完成律师要求。\n\n【律师上传文档：文案总表.xlsx】\n第一条示例文案\n\n律师要求：学习风格后写一条短视频文案"
        let message = ChatMessage(
            id: "u-attach",
            role: "user",
            text: "📎 上传文档：文案总表.xlsx\n律师要求：学习风格后写一条短视频文案",
            contextText: full,
            threadId: "content",
            taskId: "u-attach"
        )
        try store.appendMessage(message)
        let stored = try XCTUnwrap(try store.messages().first { $0.id == "u-attach" })
        XCTAssertEqual(stored.text, message.text)
        XCTAssertEqual(stored.contextText, full)
        let history = ChatTaskResolver.history(for: "u-attach", in: [stored, ChatMessage(id: "u-next", role: "user", text: "再改一版", threadId: "content", taskId: "u-attach")], excludingMessageId: "u-next")
        XCTAssertEqual(history.first?.contextText, full, "后续追问的历史上下文应保留上传文档完整内容")
    }

    func testStorePersistsTaskBindingAndQuickReplies() throws {
        let store = try Store.inMemory()
        let message = assistant(
            "a1",
            "审片已通过。请选择要发布的平台",
            taskId: "u1",
            quickReplies: ChatQuickReplies.platformSelection
        )
        try store.appendMessage(message)
        let stored = try XCTUnwrap(try store.messages().first { $0.id == message.id })
        XCTAssertEqual(stored.taskId, "u1")
        XCTAssertEqual(stored.quickReplies, ChatQuickReplies.platformSelection)
    }

    func testStoreMessagesReturnsNewestWindowInChronologicalOrder() throws {
        let store = try Store.inMemory()
        for index in 0..<205 {
            try store.appendMessage(ChatMessage(
                id: "m\(index)",
                role: "user",
                text: "消息 \(index)",
                createdAt: Date(timeIntervalSince1970: Double(index)),
                threadId: "group",
                taskId: "task-\(index)"
            ))
        }
        let loaded = try store.messages()
        XCTAssertEqual(loaded.count, 200)
        XCTAssertEqual(loaded.first?.id, "m5")
        XCTAssertEqual(loaded.last?.id, "m204")
    }

    func testCaseSearchFollowUpContinuesSameTaskAndKeepsPreviousAnswer() {
        let caseItem = CaseSearchItem(id: "1", title: "某判决书", court: "青岛市中级人民法院", caseNo: "（2020）鲁02民终1号")
        let previous = ChatMessage(id: "u1", role: "user", text: "帮我查一下青岛泰基置业有限公司的诉讼案件", threadId: "group", taskId: "u1")
        let answer = ChatMessage(id: "a1", role: "assistant", assistantId: "document", text: "已检索到相关案件", threadId: "group", taskId: "u1", caseItems: [caseItem])
        let followUp = "我想再让你查一下，山东天颐临律师事务所的郑振律师，他代理青岛泰基置业有限公司案件的情况。"
        let messages = [previous, answer]
        XCTAssertEqual(ChatTaskResolver.resolveTaskId(for: followUp, in: messages, assistants: []), "u1")
        let next = ChatMessage(id: "u2", role: "user", text: followUp, threadId: "group", taskId: "u1")
        let snapshot = ChatTaskResolver.task(taskId: "u1", in: messages + [next])
        XCTAssertEqual(snapshot?.messages.count, 3, "追问应与上一轮问答显示在同一任务里")
        XCTAssertEqual(snapshot?.replies.first?.caseItems?.count, 1)
        XCTAssertTrue(snapshot?.isAwaitingReply == true)
    }

    func testEntityFollowUpWithoutSearchWordStillContinuesCaseTask() {
        let caseItem = CaseSearchItem(id: "1", title: "某判决书")
        let previous = ChatMessage(id: "u1", role: "user", text: "查青岛泰基置业有限公司案件", threadId: "group", taskId: "u1")
        let answer = ChatMessage(id: "a1", role: "assistant", assistantId: "document", text: "已检索", threadId: "group", taskId: "u1", caseItems: [caseItem])
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "郑振律师代理这家公司的案件呢", in: [previous, answer], assistants: []),
            "u1"
        )
    }

}
