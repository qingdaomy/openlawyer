import XCTest
@testable import OpenLawyerCore

final class OrchestratorRoutingTests: XCTestCase {
    private let fallback = Assistant(
        id: "chief", roleKey: "chief", name: "小律",
        symbol: "sparkles", tagline: "接指令 · 分派 · 汇总"
    )

    func testParsesActionHeaderWithReply() throws {
        let store = try Store.inMemory()
        let orchestrator = Orchestrator(store: store)
        let parsed = orchestrator.parseRoute(
            """
            ROLE:schedule
            ACTION:add_schedule
            COMMAND:明天下午三点和张总面谈

            已记入日历。
            """,
            fallback: fallback
        )
        XCTAssertEqual(parsed.roleKey, "schedule")
        XCTAssertEqual(parsed.action, "add_schedule")
        XCTAssertEqual(parsed.command, "明天下午三点和张总面谈")
        XCTAssertEqual(parsed.reply, "已记入日历。")
    }

    func testParsesLegacyRoleReplyWithoutAction() throws {
        let store = try Store.inMemory()
        let orchestrator = Orchestrator(store: store)
        let parsed = orchestrator.parseRoute(
            "ROLE:content\n先给三个选题。",
            fallback: fallback
        )
        XCTAssertEqual(parsed.roleKey, "content")
        XCTAssertNil(parsed.action)
        XCTAssertNil(parsed.command)
        XCTAssertEqual(parsed.reply, "先给三个选题。")
    }

    func testTaskAssistantContinuity() {
        let u1 = ChatMessage(id: "u1", role: "user", text: "帮我写一条劳动法视频文案", threadId: "group", taskId: "task-1")
        let a1 = ChatMessage(id: "a1", role: "assistant", assistantId: "content", text: "第一版文案", threadId: "group", taskId: "task-1")
        let u2 = ChatMessage(id: "u2", role: "user", text: "再改一版", threadId: "group", taskId: "task-1")
        XCTAssertEqual(ChatTaskResolver.lastAssistantId(forTaskId: "task-1", in: [u1, a1, u2]), "content")
        XCTAssertNil(ChatTaskResolver.lastAssistantId(forTaskId: "task-2", in: [u1, a1, u2]))
    }
}
