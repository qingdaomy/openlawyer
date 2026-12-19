import XCTest
@testable import OpenLawyerCore

final class ContentTextTests: XCTestCase {
    private let lawyer = "王闪电"

    func testSanitizeRemovesLawyerAddressAndTitleLockedMeta() {
        let raw = "王闪电律师，标题已锁定：**欠款等1095天，法院也帮不了你**。\n\n现在走「生成成片」这一步。"
        let clean = ContentText.sanitizeAssistantReply(raw, lawyerName: lawyer)
        XCTAssertFalse(clean.hasPrefix("王闪电律师"))
        XCTAssertFalse(clean.contains("标题已锁定"))
        XCTAssertTrue(clean.hasPrefix("**欠款等1095天，法院也帮不了你**。"))
    }

    func testNormalizeTitleOnlyReturnsTitle() {
        let raw = "王闪电律师，标题已锁定：**欠款等1095天，法院也帮不了你**。"
        XCTAssertEqual(
            ContentText.normalizeTitle(raw, lawyerName: lawyer),
            "欠款等1095天，法院也帮不了你"
        )
        XCTAssertEqual(
            ContentText.normalizeTitle("推荐：欠款等1095天，法院也帮不了你", lawyerName: lawyer),
            "欠款等1095天，法院也帮不了你"
        )
    }

    func testExtractTitleFromLockedTitleMessage() {
        let raw = "王闪电律师，标题已锁定：**欠款等1095天，法院也帮不了你**。\n\n现在走「生成成片」这一步，按分镜 8 镜出片，规格如下："
        XCTAssertEqual(
            ContentText.extractTitle(from: raw, lawyerName: lawyer),
            "欠款等1095天，法院也帮不了你"
        )
    }

    func testExtractTitleFromScriptPublishingBlock() {
        let script = """
        **《试用期辞退，只写“不合格”是赔钱的》口播稿**

        公司辞退你，通知上写试用期不合格——这五个字，可能就是二倍赔偿金。

        **发布标题**
        推荐：试用期辞退只写“不合格”，句子可能赔双倍
        备选一：试用期辞了人，公司为什么反而赔了钱
        """
        XCTAssertEqual(
            ContentText.extractTitle(from: script, lawyerName: lawyer),
            "试用期辞退只写“不合格”，句子可能赔双倍"
        )
    }

    func testProductionMetaIsNotScript() {
        let meta = "王闪电律师，标题已锁定：**欠款等1095天，法院也帮不了你**。\n\n现在走「生成成片」这一步，按分镜 8 镜出片，规格如下：\n- 画幅 9:16 竖屏"
        XCTAssertTrue(ContentText.looksLikeProductionMeta(meta))
        let script = "标题：测试\n这是口播文案正文。\n发布标题\n推荐：测试标题"
        XCTAssertFalse(ContentText.looksLikeProductionMeta(script))
    }

    func testCleanSpokenScriptDropsLabelsAndProcessMeta() {
        let raw = """
        AI 分析过程：先梳理事实再写文案。
        口播标题：两万五千辆尊界被召回，车主先把这三样东西留好
        正文：两万五千多辆尊界，被厂家召回。江淮发布召回部分尊界汽车，涉及25321辆。
        （AI 生成）
        发布标题：
        1. 两万五千辆尊界召回，车主的三项权利
        2. 召回进店别空手回，这三样凭证要留
        """
        let clean = ContentText.cleanSpokenScript(raw)
        XCTAssertFalse(clean.contains("口播标题"))
        XCTAssertFalse(clean.contains("正文："))
        XCTAssertFalse(clean.contains("AI 分析过程"))
        XCTAssertFalse(clean.contains("发布标题"))
        XCTAssertFalse(clean.contains("两项权利"))
        XCTAssertFalse(clean.contains("三项权利"))
        XCTAssertTrue(clean.contains("两万五千多辆尊界，被厂家召回"))
        XCTAssertEqual(
            ContentText.extractTitle(from: raw),
            "两万五千辆尊界被召回，车主先把这三样东西留好"
        )
    }

    func testTitleSelectionFollowUpStaysOnTask() {
        let assistant = ChatMessage(
            id: "a1",
            role: "assistant",
            assistantId: "content",
            text: """
            好，改成数据+图文的图文驱动型视频。

            **发布标题**
            推荐：欠款等1095天，法院也帮不了你
            备选一：48小时冻账户，比打赢官司更关键

            确认这版分镜，我就走下一步生成成片。
            """,
            threadId: "group",
            taskId: "u1"
        )
        let messages = [
            ChatMessage(id: "u1", role: "user", text: "做成图文视频", threadId: "group", taskId: "u1"),
            assistant
        ]
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "用推荐标题", in: messages),
            "u1"
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "确认这版", in: messages),
            "u1"
        )
    }
}
