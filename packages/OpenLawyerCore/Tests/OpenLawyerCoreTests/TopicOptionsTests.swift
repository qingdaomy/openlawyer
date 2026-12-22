import XCTest
@testable import OpenLawyerCore

final class TopicOptionsTests: XCTestCase {
    func testParsesThreeBoldTopicsWithTitles() {
        let content = """
        **选题一**
        - 标题：小鸟吵醒就索赔？中介责任有边界
        - 切入角度：租赁合同与中介义务
        **选题二**
        - 标题：养老金上调预期，退休待遇三笔账
        - 切入角度：个人权益账
        **选题三**
        - 标题：高校辟谣博士伤人，造谣者担何责
        - 切入角度：名誉权与治安责任
        """
        let topics = ContentTopicParser.parse(content)
        XCTAssertEqual(topics.count, 3)
        XCTAssertEqual(topics[0].indexLabel, "选题一")
        XCTAssertEqual(topics[0].title, "小鸟吵醒就索赔？中介责任有边界")
        XCTAssertEqual(topics[1].indexLabel, "选题二")
        XCTAssertEqual(topics[1].title, "养老金上调预期，退休待遇三笔账")
        XCTAssertEqual(topics[2].indexLabel, "选题三")
        XCTAssertTrue(topics[2].text.contains("名誉权"))
        XCTAssertEqual(topics[1].shortLabel, "选题二：养老金上调预期，退休待遇三笔账")
    }

    func testParsesNumberedHeadingsAndFallbackTitle() {
        let content = """
        ### 选题 1
        **标题:** 标题A
        正文A
        2. 选题二
        - 标题：标题B
        正文B
        """
        let topics = ContentTopicParser.parse(content)
        XCTAssertEqual(topics.count, 2)
        XCTAssertEqual(topics[0].indexLabel, "选题一")
        XCTAssertEqual(topics[0].title, "标题A")
        XCTAssertEqual(topics[1].indexLabel, "选题二")
        XCTAssertEqual(topics[1].title, "标题B")
    }

    func testPlainTextWithoutHeadingsReturnsEmpty() {
        XCTAssertTrue(ContentTopicParser.parse("今天没有选题结果").isEmpty)
    }
}
