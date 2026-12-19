import XCTest
@testable import OpenLawyerCore

final class CaseSearchTests: XCTestCase {
    func testExtractsAdvancedRequestFromNaturalLanguage() {
        let request = CaseSearchIntent.extractRequest(from: "帮我查一下山东省近两年招摇撞骗罪的案例")
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.cause, "招摇撞骗罪")
        XCTAssertNotNil(request?.dateFrom)
        XCTAssertNotNil(request?.dateTo)
    }

    func testParsesSearchBoxNaturalLanguageConditions() {
        let parsed = CaseSearchIntent.parseConditions(from: "2019年1月1日至2026年12月18日 山东省 诈骗罪")
        XCTAssertEqual(parsed?.dateFrom, "2019-01-01")
        XCTAssertEqual(parsed?.dateTo, "2026-12-18")
        XCTAssertEqual(parsed?.province, "山东省")
        XCTAssertEqual(parsed?.cause, "诈骗罪")
        XCTAssertEqual(parsed?.caseType, "02")
        XCTAssertEqual(parsed?.query, "")
    }

    func testParsesCityAndCivilCause() {
        let parsed = CaseSearchIntent.parseConditions(from: "青岛市 民间借贷纠纷 近两年")
        XCTAssertEqual(parsed?.city, "青岛市")
        XCTAssertEqual(parsed?.cause, "民间借贷纠纷")
        XCTAssertEqual(parsed?.caseType, "03")
        XCTAssertNotNil(parsed?.dateFrom)
        XCTAssertNotNil(parsed?.dateTo)
    }

    func testExtractsRequestFromStructuredLegalResearchSentence() {
        let text = "给我从2019年1月1日到2026年1月1日山东省内的的诈骗类犯罪给我整理出10篇司法判例，各地的法院都是怎么判的，给我分析总结他们的要点。"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertNil(request?.cause)
        XCTAssertEqual(request?.dateFrom, "2019-01-01")
        XCTAssertEqual(request?.dateTo, "2026-01-01")
        XCTAssertEqual(request?.caseType, "02")
        XCTAssertEqual(request?.documentType, "01")
        XCTAssertEqual(request?.query, "诈骗")
        XCTAssertNil(WorkbenchActions.handle(text: text, store: try! Store.inMemory()))
    }

    func testFormattedReplyHasTitleListWithoutLongURLs() {
        let item = CaseSearchItem(
            id: "1",
            title: "某刑事判决书",
            court: "山东省青岛市中级人民法院",
            caseNo: "（2020）鲁02刑终1号",
            judgmentDate: "2020-01-01",
            procedure: "刑事二审",
            reason: "理由",
            url: "https://wenshu.court.gov.cn/very/long/url"
        )
        let response = CaseSearchResponse(ok: true, count: 1, items: [item], message: "ok")
        let full = response.formattedReply()
        XCTAssertTrue(full.contains("某刑事判决书"))
        XCTAssertFalse(full.contains("https://"))
        let compact = response.formattedReply(includeItems: false)
        XCTAssertFalse(compact.contains("某刑事判决书"))
        XCTAssertTrue(compact.contains("1 篇"))
    }

    func testParsesMultipleToolDirectives() {
        let raw = """
        CASE_SEARCH: {"query":"冒充 国企 高管 骗取 女性","cause":"招摇撞骗罪","province":"山东省","dateFrom":"2024-12-18","dateTo":"2026-12-18","caseType":"02","documentType":"01","limit":10}
        CASE_SEARCH: {"cause":"诈骗罪","province":"山东省","dateFrom":"2024-12-18","dateTo":"2026-12-18","caseType":"02","limit":5}
        """
        let parsed = CaseSearchTool.parseAll(from: raw)
        XCTAssertEqual(parsed?.requests.count, 2)
        XCTAssertEqual(parsed?.requests.first?.cause, "招摇撞骗罪")
        XCTAssertEqual(parsed?.requests.first?.province, "山东省")
        XCTAssertEqual(parsed?.remainder, "")
    }

    func testOrdinalFollowupStaysInSameTask() {
        let taskId = UUID().uuidString
        let topicUser = ChatMessage(
            id: taskId,
            role: "user",
            text: "基于我刚生成的今日选题继续帮我：\n**选题一** 酒店试剂\n**选题二** 尊界召回\n**选题三** 行情数据",
            threadId: "content",
            taskId: taskId
        )
        let reply = ChatMessage(
            role: "assistant",
            assistantId: "content",
            text: "三个选题放在一起比，选第一个。选题二留到厂家公告明确后再做，选题三合规压力最大。",
            threadId: "content",
            taskId: taskId
        )
        let messages = [topicUser, reply]
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "二", in: messages, assistants: []),
            taskId
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "第二个", in: messages, assistants: []),
            taskId
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "选2", in: messages, assistants: []),
            taskId
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "确认选题二", in: messages, assistants: []),
            taskId
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "确认第二个选题", in: messages, assistants: []),
            taskId
        )
        XCTAssertNil(ChatTaskResolver.resolveTaskId(for: "帮我写起诉状", in: messages, assistants: []))
    }

    func testArticleFormatterClassifiesLegalDocumentBlocks() {
        let text = """
        山东省青岛市中级人民法院
        刑 事 判 决 书
        （2025）鲁02刑初12号
        公诉机关山东省青岛市人民检察院。
        本院认为，被告人行为构成招摇撞骗罪。
        审 判 长　张三
        二〇二五年三月十日
        """
        let blocks = CaseArticleFormatter.blocks(from: text)
        XCTAssertEqual(blocks.map(\.kind), [.court, .title, .caseNo, .paragraph, .paragraph, .signature, .date])
    }
}
