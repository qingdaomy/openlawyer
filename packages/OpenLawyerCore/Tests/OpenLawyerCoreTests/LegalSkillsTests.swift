import XCTest
@testable import OpenLawyerCore

final class LegalSkillsTests: XCTestCase {
    func testCatalogLoadsAllSkillsAndExperts() {
        XCTAssertEqual(LegalSkillLibrary.skills.count, 117)
        XCTAssertEqual(LegalSkillLibrary.experts.count, 34)
        XCTAssertEqual(LegalSkillLibrary.supplementalSkillCount, 47)
        XCTAssertEqual(LegalSkillLibrary.source.license, "MIT")
        XCTAssertEqual(LegalSkillLibrary.skills(category: "core").count, 7)
        XCTAssertEqual(LegalSkillLibrary.skills(category: "litigation").count, 35)
        XCTAssertEqual(LegalSkillLibrary.skills(category: "nonlitigation").count, 59)
        XCTAssertEqual(LegalSkillLibrary.skills(category: "utility").count, 16)
    }

    func testSupplementalSkillsCarryPerSkillAttribution() {
        let divorce = LegalSkillLibrary.skill(id: "legal-divorce-agreement")
        XCTAssertEqual(divorce?.name, "离婚协议起草")
        XCTAssertEqual(LegalSkillLibrary.source(for: divorce!).name, "feely0208/legal-skills")
        XCTAssertEqual(LegalSkillLibrary.source(for: divorce!).license, "MIT")
        XCTAssertFalse(LegalSkillLibrary.source(for: divorce!).commit.isEmpty)

        let openlawkit = LegalSkillLibrary.skill(id: "contract-comment-review")
        XCTAssertEqual(LegalSkillLibrary.source(for: openlawkit!).name, "qwertyzhu/openlawkit")
        XCTAssertEqual(LegalSkillLibrary.source(for: openlawkit!).license, "Apache-2.0")

        let primary = LegalSkillLibrary.skill(id: "nonlit-review-contract")!
        XCTAssertNil(primary.source)
        XCTAssertEqual(LegalSkillLibrary.source(for: primary).name, "Decikingship/legal-agent-skills")

        XCTAssertTrue(LegalSkillLibrary.searchSkills("数据出境").contains { $0.id == "legal-data-export" })
        XCTAssertTrue(LegalSkillLibrary.searchSkills("专利").contains { $0.id == "china-patent-writer" })
        XCTAssertTrue(LegalSkillLibrary.searchSkills("并购").contains { $0.id == "nonlit-ma-fullcycle" })
    }

    func testCatalogSkillIDsAreUniqueAndPopulated() {
        let ids = LegalSkillLibrary.skills.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        for skill in LegalSkillLibrary.skills {
            XCTAssertFalse(skill.id.isEmpty)
            XCTAssertFalse(skill.name.isEmpty)
            XCTAssertFalse(skill.summary.isEmpty)
            XCTAssertFalse(skill.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(LegalSkillLibrary.source(for: skill).commit.isEmpty)
        }
    }

    func testSkillAndExpertLookup() {
        let skill = LegalSkillLibrary.skill(id: "nonlit-review-contract")
        XCTAssertEqual(skill?.name, "合同审查")
        XCTAssertTrue(skill?.body.contains("立场决定一切") ?? false)

        let expert = LegalSkillLibrary.expert(id: "expert-contract-review")
        XCTAssertEqual(expert?.name, "合同审查专家")
        XCTAssertEqual(expert?.skillIds.count, 7)
        XCTAssertTrue(LegalSkillLibrary.linkedSkills(for: expert!).contains { $0.id == "nonlit-review-contract" })
    }

    func testSearchUsesSummaryAndBody() {
        XCTAssertTrue(LegalSkillLibrary.searchSkills("合同审查").contains { $0.id == "nonlit-review-contract" })
        XCTAssertTrue(LegalSkillLibrary.searchSkills("脱敏").contains { $0.id == "util-anonymize" })
        XCTAssertTrue(LegalSkillLibrary.searchExperts("劳动").contains { $0.id == "expert-labor" })
        XCTAssertTrue(LegalSkillLibrary.searchSkills("不存在的关键词xyz").isEmpty)
    }

    func testPromptContextIncludesSkillBodyAndGuardrail() {
        let context = LegalSkillLibrary.promptContext(kind: "skill", id: "nonlit-review-contract")
        XCTAssertNotNil(context)
        XCTAssertTrue(context?.contains("合同审查") ?? false)
        XCTAssertTrue(context?.contains("立场决定一切") ?? false)
        XCTAssertTrue(context?.contains("不得虚构") ?? false)
        XCTAssertTrue(context?.contains("严禁在回复中出现") ?? false)
        XCTAssertNil(LegalSkillLibrary.promptContext(kind: "skill", id: "missing"))
    }

    func testExpertPromptContextListsLinkedSkills() {
        let context = LegalSkillLibrary.promptContext(kind: "expert", id: "expert-contract-review")
        XCTAssertNotNil(context)
        XCTAssertTrue(context?.contains("合同审查专家") ?? false)
        XCTAssertTrue(context?.contains("条款范本与修改建议") ?? false)
    }

    func testCodecRoundTrip() {
        let encoded = LegalSkillCodec.encode(
            kind: "skill",
            id: "nonlit-review-contract",
            name: "合同审查",
            task: "看看这份租赁合同，我是乙方"
        )
        let decoded = LegalSkillCodec.decode(encoded)
        XCTAssertEqual(decoded?.kind, "skill")
        XCTAssertEqual(decoded?.id, "nonlit-review-contract")
        XCTAssertEqual(decoded?.name, "合同审查")
        XCTAssertEqual(decoded?.task, "看看这份租赁合同，我是乙方")
        XCTAssertEqual(decoded?.displayText, "用技能「合同审查」：看看这份租赁合同，我是乙方")

        let empty = LegalSkillCodec.decode(LegalSkillCodec.encode(
            kind: "expert", id: "expert-labor", name: "劳动法专家"
        ))
        XCTAssertEqual(empty?.task, "")
        XCTAssertEqual(empty?.displayText, "用专家「劳动法专家」处理")
        XCTAssertNil(LegalSkillCodec.decode("普通聊天消息"))
    }

    func testMarkdownParserHandlesLegalDocumentBlocks() {
        let markdown = """
        # 合同审查

        ## 工作流程

        - 确认立场
        - 核对条款

        > 先看立场，再看风险。

        | 条款 | 风险 |
        | --- | --- |
        | 第 3 条 | 单方解除 |

        ```swift
        let value = 1
        ```
        """
        let blocks = LegalMarkdownParser.parse(markdown)
        guard case .heading(let firstLevel, let firstText) = blocks.first else {
            return XCTFail("missing first heading")
        }
        XCTAssertEqual(firstLevel, 1)
        XCTAssertEqual(firstText, "合同审查")
        XCTAssertTrue(blocks.contains {
            if case .list(let items) = $0 { return items.map(\.text) == ["确认立场", "核对条款"] }
            return false
        })
        XCTAssertTrue(blocks.contains {
            if case .table(let rows) = $0 { return rows.count == 2 && rows[1][0] == "第 3 条" }
            return false
        })
        XCTAssertTrue(blocks.contains {
            if case .quote(let text) = $0 { return text.contains("先看立场") }
            return false
        })
        XCTAssertTrue(blocks.contains {
            if case .code(let text) = $0 { return text.contains("let value = 1") }
            return false
        })
    }

    func testAppearanceDefaultsToDarkAndPersistsRoundTrip() {
        let suite = "OpenLawyerAppearanceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(AppearanceStore.load(defaults: defaults), .dark)
        XCTAssertEqual(AppAppearance.allCases, [.light, .dark, .system])

        AppearanceStore.save(.light, defaults: defaults)
        XCTAssertEqual(AppearanceStore.load(defaults: defaults), .light)

        AppearanceStore.save(.system, defaults: defaults)
        XCTAssertEqual(AppearanceStore.load(defaults: defaults), .system)
    }
}
