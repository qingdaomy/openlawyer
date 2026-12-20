import XCTest
@testable import OpenLawyerCore

final class NativeLegalToolsTests: XCTestCase {
    func testSeveranceEngineMatchesWorkedExample() {
        let output = NativeLegalTools.run("""
        {"tool":"severance","startDate":"2019-03-01","endDate":"2025-06-30","monthlyWage":12000,"avgWage":9000,"illegal":true}
        """)
        XCTAssertTrue(output.contains("6 年 3 个月 29 天"))
        XCTAssertTrue(output.contains("6.5 个月"))
        XCTAssertTrue(output.contains("78,000.00"))
        XCTAssertTrue(output.contains("156,000.00"))
    }

    func testSeveranceCapWhenWageAboveThreeTimesAverage() {
        let output = NativeLegalTools.run("""
        {"tool":"severance","startDate":"2010-01-01","endDate":"2026-01-01","monthlyWage":40000,"avgWage":10000,"illegal":false}
        """)
        XCTAssertTrue(output.contains("三倍"))
        XCTAssertTrue(output.contains("30,000.00"))
        XCTAssertTrue(output.contains("12"))
    }

    func testDeadlineEngineWithinCoveredYear() {
        let output = NativeLegalTools.run("""
        {"tool":"deadline","triggerDate":"2026-09-30","days":15,"unit":"calendar_days"}
        """)
        // 2026-10-01 起算第1日 -> 2026-10-15 第15日；10/15 为周四，无顺延
        XCTAssertTrue(output.contains("2026-10-01"))
        XCTAssertTrue(output.contains("2026-10-15"))
        XCTAssertTrue(output.contains("已按内置 2025/2026 节假日日历核验"))
    }

    func testDeadlineEngineWeekendRollForwardAndUncoveredYear() {
        let output = NativeLegalTools.run("""
        {"tool":"deadline","triggerDate":"2026-12-18","days":15,"unit":"calendar_days"}
        """)
        XCTAssertTrue(output.contains("2026-12-19"))
        XCTAssertTrue(output.contains("2027-01-02"))
        XCTAssertTrue(output.contains("2027-01-04"))
        XCTAssertTrue(output.contains("暂定"))
    }

    func testInjuryDamagesAndInterestAndLitigationFee() {
        let injury = NativeLegalTools.run("""
        {"tool":"injury_damages","medical":86000,"age":60,"urbanIncome":52000,"disabilityCoefficient":0.1,"sickDays":148,"dailyIncome":200,"responsibilityRatio":1}
        """)
        XCTAssertTrue(injury.contains("86,000.00"))
        XCTAssertTrue(injury.contains("104,000.00"))
        XCTAssertTrue(injury.contains("29,600.00"))
        XCTAssertTrue(injury.contains("待填") || injury.contains("待补"))

        let interest = NativeLegalTools.run("""
        {"tool":"interest","principal":100000,"annualRate":0.05,"startDate":"2026-01-01","endDate":"2026-01-31"}
        """)
        XCTAssertTrue(interest.contains("30 天"))
        XCTAssertTrue(interest.contains("411.0") || interest.contains("410.96"))

        XCTAssertEqual(NativeLegalTools.propertyCaseFee(amount: 8_000), 50)
        XCTAssertEqual(NativeLegalTools.propertyCaseFee(amount: 100_000), 2_300)
        XCTAssertEqual(NativeLegalTools.propertyCaseFee(amount: 200_000), 4_300)
        let fee = NativeLegalTools.run("""
        {"tool":"litigation_fee","amount":150000}
        """)
        XCTAssertTrue(fee.contains("3,300.00"))
    }

    func testParseAllDirectivesAndRemainder() {
        let raw = """
        先说明一下思路。
        LEGAL_TOOL: {"tool":"deadline","triggerDate":"2026-01-01","days":10}
        LEGAL_TOOL: {"tool":"litigation_fee","amount":100000}
        """
        let parsed = NativeLegalTools.parseAll(from: raw)
        XCTAssertEqual(parsed.requests.count, 2)
        XCTAssertTrue(parsed.remainder.contains("先说明一下思路"))
        XCTAssertTrue(NativeLegalTools.instruction.contains("LEGAL_TOOL:"))
    }

    func testSkillPromptsInjectNativeEngineMarker() {
        for id in ["util-legal-calculator", "legal-damages-calc", "legal-deadline-extractor"] {
            let prompt = LegalSkillLibrary.promptContext(kind: "skill", id: id) ?? ""
            XCTAssertTrue(prompt.contains(NativeLegalTools.marker), id)
            XCTAssertTrue(prompt.contains("LEGAL_TOOL"), id)
        }
    }

    func testFavoriteSkillsStoreToggleAndCustomSkillDeletion() throws {
        let store = try Store.inMemory()
        XCTAssertTrue(try store.favoriteSkillIDs().isEmpty)
        XCTAssertTrue(try store.toggleFavoriteSkill(id: "core-claim-evidence-audit"))
        XCTAssertTrue(try store.toggleFavoriteSkill(id: "core-audit-case-citation"))
        XCTAssertEqual(try store.favoriteSkillIDs().count, 2)
        XCTAssertFalse(try store.toggleFavoriteSkill(id: "core-claim-evidence-audit"))
        XCTAssertEqual(try store.favoriteSkillIDs(), ["core-audit-case-citation"])
        try store.setFavoriteSkill(id: "custom-x", favorite: true)
        XCTAssertTrue(try store.favoriteSkillIDs().contains("custom-x"))

        let skill = CustomSkill(id: "custom-x", name: "测试", summary: "", body: "规范")
        try store.saveCustomSkill(skill)
        try store.deleteCustomSkill(id: "custom-x")
        XCTAssertFalse(try store.favoriteSkillIDs().contains("custom-x"))
    }

    func testParseCustomSkillDraft() {
        let raw = """
        ```json
        {"name":"民间借贷利息复核","summary":"复核借条利率与费用","body":"# 适用场景\\n- 民间借贷\\n# 工作步骤\\n1. 核对本金与利率"}
        ```
        """
        let draft = CustomSkillDraftGenerator.parseDraft(from: raw)
        XCTAssertEqual(draft?.name, "民间借贷利息复核")
        XCTAssertEqual(draft?.summary, "复核借条利率与费用")
        XCTAssertTrue(draft?.body.contains("# 工作步骤") == true)
        XCTAssertNil(CustomSkillDraftGenerator.parseDraft(from: "not json"))
    }
}
