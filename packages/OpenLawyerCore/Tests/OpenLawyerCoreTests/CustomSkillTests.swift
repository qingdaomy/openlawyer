import XCTest
@testable import OpenLawyerCore

final class CustomSkillTests: XCTestCase {
    func testCustomSkillCRUDAndDomainConversion() throws {
        let store = try Store.inMemory()
        XCTAssertTrue(try store.customSkills().isEmpty)

        let created = CustomSkill(
            name: "交通事故人伤索赔清单",
            summary: "按项目整理人伤索赔材料与金额",
            body: "# 工作步骤\n1. 核对事故认定书与病历\n2. 列明赔偿项目与依据"
        )
        try store.saveCustomSkill(created)
        let loaded = try XCTUnwrap(try store.customSkill(id: created.id))
        XCTAssertEqual(loaded.name, created.name)
        XCTAssertEqual(loaded.body, created.body)
        let domain = loaded.domain
        XCTAssertEqual(domain.category, "custom")
        XCTAssertEqual(domain.categoryName, "我的技能")
        XCTAssertEqual(domain.name, created.name)
        XCTAssertTrue(domain.searchText.contains("交通事故人伤索赔清单"))

        var updated = loaded
        updated.name = "交通事故人伤索赔清单（2026版）"
        updated.updatedAt = Date()
        try store.saveCustomSkill(updated)
        XCTAssertEqual(try store.customSkills().count, 1)
        XCTAssertEqual(try store.customSkill(id: created.id)?.name, "交通事故人伤索赔清单（2026版）")

        try store.deleteCustomSkill(id: created.id)
        XCTAssertNil(try store.customSkill(id: created.id))
    }

    func testCustomSkillPromptAndCodecRoundTrip() {
        let skill = CustomSkill(
            name: "民间借贷利息复核",
            summary: "复核约定利率与逾期利息",
            body: "先核对本金、借款期间与已还金额，再按合同成立时一年期 LPR 四倍判断。"
        )
        let context = LegalSkillLibrary.promptContext(customSkill: skill)
        XCTAssertTrue(context.contains("当前启用律师自定义技能「民间借贷利息复核」"))
        XCTAssertTrue(context.contains(skill.body))
        XCTAssertTrue(context.contains("一律不写占位链接"))
        XCTAssertTrue(context.contains("不得编造"))

        let task = "请复核这张借条：本金 10 万元，月息 2 分。"
        let encoded = LegalSkillCodec.encode(kind: "custom", id: skill.id, name: skill.name, task: task)
        let decoded = LegalSkillCodec.decode(encoded)
        XCTAssertEqual(decoded?.kind, "custom")
        XCTAssertEqual(decoded?.id, skill.id)
        XCTAssertEqual(decoded?.name, skill.name)
        XCTAssertEqual(decoded?.task, task)
        XCTAssertEqual(decoded?.kindLabel, "技能")
        XCTAssertTrue(decoded?.displayText.hasPrefix("用技能「民间借贷利息复核」") == true)
    }

    func testBuiltInCompatibilityAppendicesAreInjected() {
        let deadline = LegalSkillLibrary.promptContext(kind: "skill", id: "legal-deadline-extractor") ?? ""
        XCTAssertTrue(deadline.contains("OpenLawyer 内置期限规则包与日历"))
        XCTAssertTrue(deadline.contains("CN-CIVIL-ENFORCEMENT-APPLICATION-2Y"), "期限规则包未注入")
        XCTAssertTrue(deadline.contains("2026-10-01"), "2026 节假日日历未注入")
        XCTAssertTrue(deadline.contains("暂定/待核验"))

        let calc = LegalSkillLibrary.promptContext(kind: "skill", id: "util-legal-calculator") ?? ""
        XCTAssertTrue(calc.contains("逐步展示"))

        let damages = LegalSkillLibrary.promptContext(kind: "skill", id: "legal-damages-calc") ?? ""
        XCTAssertTrue(damages.contains("项目 → 公式 → 代入值"))

        let comment = LegalSkillLibrary.promptContext(kind: "skill", id: "contract-comment-review") ?? ""
        XCTAssertTrue(comment.contains("逐条批注清单"))

        let zhihe = LegalSkillLibrary.promptContext(kind: "skill", id: "zhihe-case-search") ?? ""
        XCTAssertTrue(zhihe.contains("CASE_SEARCH"))
    }
}
