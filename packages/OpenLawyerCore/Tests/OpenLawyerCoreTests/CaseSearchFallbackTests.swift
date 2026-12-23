import XCTest
@testable import OpenLawyerCore

final class CaseSearchFallbackTests: XCTestCase {
    func testLawFirmVariantsCoverMunicipalityParensAndBranchSuffix() {
        let variants = CaseSearchFallbackPlanner.lawFirmVariants("北京市盈科（青岛）律师事务所")
        XCTAssertEqual(variants.first, "北京市盈科（青岛）律师事务所")
        XCTAssertTrue(variants.contains("北京市盈科(青岛)律师事务所"))
        XCTAssertTrue(variants.contains("北京盈科（青岛）律师事务所"))
        XCTAssertTrue(variants.contains("北京盈科(青岛)律师事务所"))
        XCTAssertTrue(variants.contains("北京盈科(青岛)律师事务所"))
        XCTAssertTrue(CaseSearchFallbackPlanner.lawFirmVariants("北京市盈科（青岛市）律师事务所").contains("北京市盈科(青岛)律师事务所"))
        XCTAssertEqual(CaseSearchFallbackPlanner.lawFirmVariants("山东天颐临律师事务所"), ["山东天颐临律师事务所"])
    }

    func testLawFirmFullTextKeywordsAndEntityAttempts() {
        XCTAssertEqual(CaseSearchFallbackPlanner.lawFirmFullTextKeywords("北京市盈科（青岛）律师事务所"), "盈科 青岛")
        XCTAssertEqual(CaseSearchFallbackPlanner.lawFirmFullTextKeywords("北京市盈科律师事务所"), "盈科")
        XCTAssertEqual(CaseSearchFallbackPlanner.lawFirmFullTextKeywords("山东天颐临律师事务所"), "山东天颐临")

        let request = CaseSearchRequest(limit: 10, lawFirm: "北京市盈科（青岛）律师事务所", lawyer: "王璇")
        let attempts = CaseSearchFallbackPlanner.entityAttempts(for: request)
        XCTAssertGreaterThanOrEqual(attempts.count, 4)
        // 前面必须是律所写法变体，不能直接把律所丢掉只查律师
        XCTAssertTrue(attempts.prefix(3).allSatisfy { ($0.request.lawFirm ?? "").isEmpty == false && $0.request.lawyer == "王璇" })
        let last = attempts.last
        XCTAssertNotNil(last)
        XCTAssertNil(last?.request.lawFirm)
        XCTAssertEqual(last?.request.lawyer, "王璇")
        XCTAssertEqual(last?.request.query, "盈科 青岛")
        XCTAssertEqual(last?.request.keywordScope, "全文")
    }
}
