import XCTest
@testable import OpenLawyerCore

/// 抽查 10 个跨类别技能：底座 / 诉讼 / 非诉 / 工具 / 补充仓库来源。
final class LegalSkillSampleTests: XCTestCase {
    private let sampledIDs = [
        "core-claim-evidence-audit",
        "core-audit-case-citation",
        "util-legal-calculator",
        "zhihe-case-search",
        "lit-analyze-claim-basis",
        "nonlit-review-contract",
        "legal-divorce-agreement",
        "legal-damages-calc",
        "contract-comment-review",
        "legal-deadline-extractor"
    ]

    func testCatalogIntegrity() {
        let skills = LegalSkillLibrary.skills
        let experts = LegalSkillLibrary.experts
        XCTAssertGreaterThan(skills.count, 100)
        XCTAssertEqual(Set(skills.map(\.id)).count, skills.count, "技能 id 必须唯一")
        let ids = Set(skills.map(\.id))
        for skill in skills {
            XCTAssertFalse(skill.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, skill.id)
            XCTAssertFalse(skill.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, skill.id)
            XCTAssertFalse(skill.id.contains(":"), skill.id)
        }
        for expert in experts {
            XCTAssertEqual(expert.skillIds.count, expert.skillNames.count, expert.id)
            for id in expert.skillIds {
                XCTAssertTrue(ids.contains(id), "专家 \(expert.id) 引用了不存在的技能 \(id)")
            }
        }
    }

    func testSampledTenSkillsPromptAndCodecCompatibility() {
        for id in sampledIDs {
            guard let skill = LegalSkillLibrary.skill(id: id) else {
                XCTFail("缺少抽查技能 \(id)")
                continue
            }
            XCTAssertFalse(skill.body.isEmpty, id)
            XCTAssertGreaterThanOrEqual(skill.body.count, 500, id)

            let context = LegalSkillLibrary.promptContext(kind: "skill", id: id)
            XCTAssertNotNil(context, id)
            guard let context else { continue }
            XCTAssertTrue(context.contains("当前启用法律工作技能「\(skill.name)」"), id)
            XCTAssertTrue(context.contains(skill.body), "\(id) 技能正文未完整注入")
            XCTAssertTrue(context.contains("不得虚构执行结果"), "\(id) 缺少防幻觉护栏")
            XCTAssertTrue(context.contains("待补充材料/待核验"), "\(id) 缺少材料缺失处理")
            XCTAssertTrue(context.contains("一律不写占位链接"), "\(id) 缺少占位链接/内部标识清理要求")
            XCTAssertTrue(context.contains("CASE_SEARCH"), "\(id) 未说明内置检索能力可用")
            if !skill.scripts.isEmpty || !skill.references.isEmpty {
                XCTAssertTrue(context.contains("未随应用打包"), "\(id) 缺少脚本/参考文件降级说明")
            }
            XCTAssertLessThan(context.count, 30_000, "\(id) 提示词过长，需检查上下文占用")

            // 对话编码 → 解码 → 展示/提示词往返
            let task = "请按规范处理：合同第 3 条逾期付款 12,500.5 元；联系人 A: B。"
            let encoded = LegalSkillCodec.encode(kind: "skill", id: skill.id, name: skill.name, task: task)
            let decoded = LegalSkillCodec.decode(encoded)
            XCTAssertEqual(decoded?.kind, "skill", id)
            XCTAssertEqual(decoded?.id, id, id)
            XCTAssertEqual(decoded?.name, skill.name, id)
            XCTAssertEqual(decoded?.task, task, id)
            XCTAssertEqual(decoded?.promptText, task, id)
            XCTAssertTrue(decoded?.displayText.hasPrefix("用技能「\(skill.name)」") == true, id)

            // 通过技能名可被检索到
            let found = LegalSkillLibrary.searchSkills(skill.name)
            XCTAssertTrue(found.contains { $0.id == skill.id }, "\(id) 无法按名称检索到")
        }
    }

    func testSampledSkillsExpertLinksResolve() {
        for id in sampledIDs {
            guard let skill = LegalSkillLibrary.skill(id: id) else { continue }
            let experts = LegalSkillLibrary.experts.filter { $0.skillIds.contains(id) }
            for expert in experts {
                XCTAssertTrue(LegalSkillLibrary.linkedSkills(for: expert).contains { $0.id == skill.id })
                let context = LegalSkillLibrary.promptContext(kind: "expert", id: expert.id)
                XCTAssertNotNil(context)
                XCTAssertTrue(context?.contains(expert.body) == true)
                XCTAssertTrue(context?.contains(skill.name) == true, "专家 \(expert.id) 未展示所引用的 \(skill.name)")
            }
        }
    }

    /// 记录抽查技能的依赖现状，避免以后误以为脚本/参考文件已经随包发布。
    func testSampledSkillsDependencyReport() {
        let reportIDs = [
            "util-legal-calculator",
            "zhihe-case-search",
            "legal-damages-calc",
            "contract-comment-review",
            "legal-deadline-extractor",
            "core-claim-evidence-audit",
            "core-audit-case-citation",
            "nonlit-review-contract"
        ]
        for id in reportIDs {
            guard let skill = LegalSkillLibrary.skill(id: id) else { continue }
            let hasScripts = !skill.scripts.isEmpty
            let hasRefs = !skill.references.isEmpty
            XCTAssertTrue(hasScripts || hasRefs || id == "legal-divorce-agreement", id)
            // 当前应用只打包目录与正文，脚本/参考文件未随包分发；技能提示词必须带护栏兜底。
            let context = LegalSkillLibrary.promptContext(kind: "skill", id: id) ?? ""
            XCTAssertTrue(context.contains("脚本、参考文件和第三方检索接口未随 OpenLawyer 对话提供"))
            if hasScripts || hasRefs {
                XCTAssertTrue(context.contains("未随应用打包"), id)
            }
        }
    }
}
