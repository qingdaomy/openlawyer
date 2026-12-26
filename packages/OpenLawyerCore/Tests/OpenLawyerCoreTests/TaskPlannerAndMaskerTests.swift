import XCTest
@testable import OpenLawyerCore

final class TaskPlannerAndMaskerTests: XCTestCase {
    func testTaskPlannerRecognizesExplicitOpinion() {
        let facts = "请梳理办案思路和时间轴、人物关系图、起诉状补充要素及材料清单，并起草律师代理意见。"
        let plan = EvidenceTaskPlan.build(caseTypeRaw: "civil", includeChecklist: true, facts: facts)
        XCTAssertTrue(plan.explicitOpinion)
        XCTAssertEqual(plan.opinionItem?.isAppendedAfterReview, false)
        let kinds = plan.items.map(\.kind)
        XCTAssertTrue(kinds.contains(.checklist))
        XCTAssertTrue(kinds.contains(.timeline))
        XCTAssertTrue(kinds.contains(.strategy))
        XCTAssertTrue(kinds.contains(.relationships))
        XCTAssertTrue(kinds.contains(.complaintSupplement))
        XCTAssertTrue(kinds.contains(.agencyOpinion))
        XCTAssertEqual(plan.totalCount, plan.reportItems.count + 1)
    }

    func testTaskPlannerDoesNotAddOpinionWhenPromptOnlyAsksAnalysis() {
        let facts = "请整理证据清单、时间轴、办案思路和人物关系图，先不要起草文书，也不要写代理意见。"
        let plan = EvidenceTaskPlan.build(caseTypeRaw: "civil", includeChecklist: true, facts: facts)
        XCTAssertFalse(plan.explicitOpinion)
        XCTAssertNil(plan.opinionItem)
        XCTAssertEqual(plan.totalCount, plan.reportItems.count)
        XCTAssertFalse(plan.items.contains { $0.kind == .agencyOpinion })
    }

    func testTaskPlannerRecognizesGenericDraftingInstruction() {
        let facts = "请分析本案证据后，帮我起草一份文书。"
        let plan = EvidenceTaskPlan.build(caseTypeRaw: "civil", includeChecklist: true, facts: facts)
        XCTAssertTrue(plan.explicitOpinion)
        XCTAssertEqual(plan.opinionItem?.kind, .agencyOpinion)
        XCTAssertEqual(plan.totalCount, plan.reportItems.count + 1)
    }

    func testPrivacyMaskerReplacesAllOccurrencesInOnePass() {
        let mapping = ["主体A": "王新宇", "主体B": "潍坊某某有限公司"]
        let text = "王新宇与潍坊某某有限公司签订合同，王新宇支付款项；潍坊某某有限公司收款。"
        let masker = PrivacyMasker(mapping: mapping)
        let masked = masker.mask(text)
        XCTAssertFalse(masked.contains("王新宇"))
        XCTAssertFalse(masked.contains("潍坊某某有限公司"))
        XCTAssertEqual(masked.components(separatedBy: "主体A").count - 1, 2)
        XCTAssertEqual(masked.components(separatedBy: "主体B").count - 1, 2)
        XCTAssertEqual(PrivacyGate.restore(masked, mapping: mapping), text)
    }
}
