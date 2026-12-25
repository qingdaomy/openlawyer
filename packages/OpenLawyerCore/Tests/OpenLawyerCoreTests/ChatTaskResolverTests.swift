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

    func testDeleteRootMessageKeepsTaskAndSequence() {
        let root = ChatMessage(id: "u1", role: "user", text: "写一条视频文案", threadId: "content", taskId: "u1")
        let reply = ChatMessage(id: "a1", role: "assistant", assistantId: "content", text: "标题：测试\n口播稿：……", threadId: "content", taskId: "u1")
        let follow = ChatMessage(id: "u2", role: "user", text: "再改一版", threadId: "content", taskId: "u1")
        let afterDeleteRoot = [reply, follow]
        let snapshot = ChatTaskResolver.task(taskId: "u1", in: afterDeleteRoot)
        XCTAssertNotNil(snapshot, "删除根用户消息不应让整个任务消失")
        XCTAssertEqual(snapshot?.messages.map(\.id), ["a1", "u2"])
        XCTAssertEqual(snapshot?.request.id, "u2")
        XCTAssertTrue(snapshot?.isAwaitingReply == true)
        let assistantOnly = ChatTaskResolver.task(taskId: "u1", in: [reply])
        XCTAssertNotNil(assistantOnly)
        XCTAssertEqual(assistantOnly?.request.id, "a1")
        XCTAssertEqual(assistantOnly?.isAwaitingReply, false)
        // 删除中间一条仍保留同一任务的其余消息与上下文顺序
        let full = [root, reply, follow,
                    ChatMessage(id: "a2", role: "assistant", assistantId: "content", text: "第二版文案", threadId: "content", taskId: "u1")]
        let afterDeleteMiddle = full.filter { $0.id != "a1" }
        XCTAssertEqual(ChatTaskResolver.task(taskId: "u1", in: afterDeleteMiddle)?.messages.map(\.id), ["u1", "u2", "a2"])
        XCTAssertEqual(ChatTaskResolver.history(for: "u1", in: [root, follow], excludingMessageId: "u2").map(\.id), ["u1"])
    }

    func testGroupToPrivateInheritsTaskAndContinuesSequence() {
        let u1 = ChatMessage(id: "u1", role: "user", text: "@小媒 写一条试用期辞退文案", threadId: "group", taskId: "g1")
        let a1 = ChatMessage(id: "a1", role: "assistant", assistantId: "content", text: "标题：试用期辞退\n口播稿：……", threadId: "group", taskId: "g1", quickReplies: ["直接进成片", "再改一版", "先不做"])
        let u2 = ChatMessage(id: "u2", role: "user", text: "@小文 起草律师函", threadId: "group", taskId: "g2")
        let a2 = ChatMessage(id: "a2", role: "assistant", assistantId: "document", text: "律师函：……", threadId: "group", taskId: "g2")
        let all = [u1, a1, u2, a2]

        XCTAssertEqual(ChatTaskResolver.activeTaskId(forThread: "content", selection: nil, in: all), "g1")
        XCTAssertEqual(ChatTaskResolver.activeTaskId(forThread: "document", selection: nil, in: all), "g2")
        XCTAssertEqual(ChatTaskResolver.resolveTaskId(for: "再改一版", in: all, preferredTaskId: "g1"), "g1")

        // 在私聊小媒中继续同一任务：消息新增在 content 线程，但任务快照与历史仍包含群聊前半段。
        let u3 = ChatMessage(id: "u3", role: "user", text: "把第二段改口语一点", threadId: "content", taskId: "g1")
        let a3 = ChatMessage(id: "a3", role: "assistant", assistantId: "content", text: "标题：试用期辞退\n口播稿：改好的版本……", threadId: "content", taskId: "g1")
        let continued = all + [u3, a3]
        let snapshot = ChatTaskResolver.task(taskId: "g1", in: continued)
        XCTAssertEqual(snapshot?.messages.map(\.id), ["u1", "a1", "u3", "a3"])
        XCTAssertEqual(ChatTaskResolver.activeTaskId(forThread: "content", selection: nil, in: continued), "g1")
        XCTAssertEqual(ChatTaskResolver.activeTaskId(forThread: "group", selection: "g1", in: continued), "g1")
        let history = ChatTaskResolver.history(for: "g1", in: all + [u3], excludingMessageId: "u3")
        XCTAssertEqual(history.map(\.id), ["u1", "a1"])
    }

    func testCarriedTaskIdOnThreadSwitch() {
        let g1 = [
            ChatMessage(id: "g1u", role: "user", text: "@小媒 做视频", threadId: "group", taskId: "g1"),
            ChatMessage(id: "g1a", role: "assistant", assistantId: "content", text: "文案", threadId: "group", taskId: "g1")
        ]
        XCTAssertEqual(ChatTaskResolver.carriedTaskId(fromThread: "group", toThread: "content", activeTaskId: "g1", in: g1), "g1")
        XCTAssertNil(ChatTaskResolver.carriedTaskId(fromThread: "group", toThread: "document", activeTaskId: "g1", in: g1))
        let p1 = [
            ChatMessage(id: "p1u", role: "user", text: "私聊内容", threadId: "content", taskId: "p1"),
            ChatMessage(id: "p1a", role: "assistant", assistantId: "content", text: "私聊回复", threadId: "content", taskId: "p1")
        ]
        XCTAssertNil(ChatTaskResolver.carriedTaskId(fromThread: "content", toThread: "group", activeTaskId: "p1", in: p1))
        XCTAssertNil(ChatTaskResolver.carriedTaskId(fromThread: "content", toThread: "document", activeTaskId: "p1", in: p1))
        let continued = g1 + [
            ChatMessage(id: "p1u2", role: "user", text: "私聊继续", threadId: "content", taskId: "g1"),
            ChatMessage(id: "p1a2", role: "assistant", assistantId: "content", text: "继续回复", threadId: "content", taskId: "g1")
        ]
        XCTAssertEqual(ChatTaskResolver.carriedTaskId(fromThread: "content", toThread: "group", activeTaskId: "g1", in: continued), "g1")
    }

    func testPrivateTaskDoesNotLeakToGroupOrOtherAssistant() {
        let p1 = ChatMessage(id: "p1", role: "user", text: "小媒私聊任务", threadId: "content", taskId: "p1")
        let p2 = ChatMessage(id: "p2", role: "assistant", assistantId: "content", text: "文案草稿", threadId: "content", taskId: "p1")
        let all = [p1, p2]
        XCTAssertEqual(ChatTaskResolver.activeTaskId(forThread: "content", selection: nil, in: all), "p1")
        XCTAssertNil(ChatTaskResolver.activeTaskId(forThread: "group", selection: nil, in: all))
        XCTAssertNil(ChatTaskResolver.activeTaskId(forThread: "document", selection: nil, in: all))
    }

    func testPreferredTaskWinsAmbiguousQuickReplyAcrossTasks() {
        let a1 = ChatMessage(id: "a1", role: "assistant", assistantId: "content", text: "成片已生成，请审片", threadId: "group", taskId: "g1", quickReplies: ChatQuickReplies.videoReview)
        let a2 = ChatMessage(id: "a2", role: "assistant", assistantId: "content", text: "成片已生成，请审片", threadId: "group", taskId: "g2", quickReplies: ChatQuickReplies.videoReview)
        let all = [
            ChatMessage(id: "u1", role: "user", text: "第一条视频", threadId: "group", taskId: "g1"), a1,
            ChatMessage(id: "u2", role: "user", text: "第二条视频", threadId: "group", taskId: "g2"), a2
        ]
        XCTAssertEqual(ChatTaskResolver.resolveTaskId(for: "审片通过", in: all, preferredTaskId: "g1"), "g1")
        XCTAssertEqual(ChatTaskResolver.resolveTaskId(for: "审片通过", in: all, preferredTaskId: "g2"), "g2")
        // 当前线程没有选中任务时回退到最新任务
        XCTAssertEqual(ChatTaskResolver.activeTaskId(forThread: "group", selection: nil, in: all), "g2")
    }

    func testGroupPrivateCrossTaskQuickReplyStillFindsOriginalTask() {
        let g1u = ChatMessage(id: "g1u", role: "user", text: "@小媒 做一条视频", threadId: "group", taskId: "g1")
        let g1a = ChatMessage(id: "g1a", role: "assistant", assistantId: "content", text: "标题：试用期\n口播稿：……", threadId: "group", taskId: "g1", quickReplies: ["直接进成片", "再改一版", "先不做"])
        let p1u = ChatMessage(id: "p1u", role: "user", text: "小媒私聊新任务", threadId: "content", taskId: "p1")
        let p1a = ChatMessage(id: "p1a", role: "assistant", assistantId: "content", text: "新的选题草稿", threadId: "content", taskId: "p1")
        let all = [g1u, g1a, p1u, p1a]
        XCTAssertEqual(ChatTaskResolver.activeTaskId(forThread: "content", selection: nil, in: all), "p1")
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "直接进成片", in: all, preferredTaskId: "p1"),
            "g1",
            "即使私聊有更新的任务，旧任务的快捷确认也应能定位回原任务而不是丢失上下文"
        )
        let finals = ChatTaskResolver.history(for: "g1", in: all + [
            ChatMessage(id: "g1u2", role: "user", text: "直接进成片", threadId: "content", taskId: "g1")
        ], excludingMessageId: "g1u2")
        XCTAssertEqual(finals.map(\.id), ["g1u", "g1a"])
    }

    func testInterleavedAssistantsWithinSharedTaskKeepContext() {
        let u1 = ChatMessage(id: "u1", role: "user", text: "@小媒 写文案；顺便帮我记一下明天开庭", threadId: "group", taskId: "g1")
        let a1 = ChatMessage(id: "a1", role: "assistant", assistantId: "content", text: "标题：测试\n口播稿：第一版……", threadId: "group", taskId: "g1")
        let a2 = ChatMessage(id: "a2", role: "assistant", assistantId: "schedule", text: "已记录明天开庭日程。", threadId: "group", taskId: "g1")
        let all = [u1, a1, a2]
        XCTAssertEqual(ChatTaskResolver.lastAssistantId(forTaskId: "g1", in: all), "schedule")
        XCTAssertEqual(ChatTaskResolver.activeTaskId(forThread: "schedule", selection: nil, in: all), "g1")
        XCTAssertEqual(ChatTaskResolver.resolveTaskId(for: "回到文案，再改一版", in: all, preferredTaskId: "g1"), "g1")
        let u2 = ChatMessage(id: "u2", role: "user", text: "回到文案，再改一版", threadId: "group", taskId: "g1")
        let a3 = ChatMessage(id: "a3", role: "assistant", assistantId: "content", text: "标题：测试\n口播稿：第二版……", threadId: "group", taskId: "g1")
        let snapshot = ChatTaskResolver.task(taskId: "g1", in: all + [u2, a3])
        XCTAssertEqual(snapshot?.messages.map(\.id), ["u1", "a1", "a2", "u2", "a3"])
        XCTAssertEqual(ChatTaskResolver.lastAssistantId(forTaskId: "g1", in: all + [u2, a3]), "content")
        let history = ChatTaskResolver.history(for: "g1", in: all + [u2, a3], excludingMessageId: "u2")
        XCTAssertTrue(history.contains { $0.id == "a1" })
        XCTAssertTrue(history.contains { $0.id == "a2" })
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
