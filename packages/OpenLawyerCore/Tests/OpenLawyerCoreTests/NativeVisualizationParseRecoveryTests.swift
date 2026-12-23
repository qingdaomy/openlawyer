import XCTest
@testable import OpenLawyerCore

final class NativeVisualizationParseRecoveryTests: XCTestCase {
    func testExtractsFirstBalancedObjectFromModelWithTrailingExplanation() {
        let raw = """
        下面是案件底稿：
        {"caseName":"测试案","cause":"承揽合同纠纷","summary":"ok","events":[{"date":"2026-01-01","title":"签约","detail":"签订合同"}],"parties":[],"relations":[],"claims":[],"facts":[],"stats":{"title":"","unit":"","items":[]}}
        另外补充说明：以上内容依据材料整理，其中 {不是JSON}。
        """
        let parsed = VizCaseDataParser.parse(raw)
        XCTAssertEqual(parsed?.caseName, "测试案")
        XCTAssertEqual(parsed?.events.first?.title, "签约")
    }

    func testRepairsUnescapedQuotesTrailingCommaAndRawNewlines() {
        let raw = """
        ```json
        {
          "caseName": "李天凤诉某贸易行承揽合同纠纷",
          "cause": "承揽合同纠纷",
          "summary": "原告称合同约定"全屋定制"总价112800元，
        被告至今未完工。",
          "events": [
            {"date":"2026-03-07","title":"进场安装","detail":"未完工",}
          ],
          "parties": [],
          "relations": [],
          "claims": [],
          "facts": [],
          "stats": {"title":"","unit":"","items":[]},
        }
        ```
        """
        let parsed = VizCaseDataParser.parse(raw)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.caseName, "李天凤诉某贸易行承揽合同纠纷")
        XCTAssertTrue(parsed?.summary.contains("全屋定制") == true)
        XCTAssertEqual(parsed?.events.count, 1)
    }

    func testStillRejectsNonJSON() {
        XCTAssertNil(VizCaseDataParser.parse("模型不愿意返回 JSON"))
        XCTAssertNil(VizCaseDataParser.parse("{ broken"))
    }
}
