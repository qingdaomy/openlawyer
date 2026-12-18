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
