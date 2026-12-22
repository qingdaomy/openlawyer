import XCTest
@testable import OpenLawyerCore

/// 端到端真实模型测试：只有显式设置 OPENLAWYER_LIVE_VIZ=1 时才运行，避免常规测试消耗 API。
final class NativeVisualizationLiveTests: XCTestCase {
    private let material = """
    原告：某某商业保理有限公司（简称某某保理公司）
    被告一：某某重工有限公司（简称某某重工公司）
    被告二：某某供应链有限公司（简称某某供应链公司）

    2019年3月1日，某某保理公司与某某重工公司签订《有追索权保理合同》，约定某某重工公司将其对某某供应链公司的应收账款转让给某某保理公司，保理融资额度500万元，融资期限12个月，年利率8%。某某供应链公司于同日向某某保理公司出具《应收账款确认书》，确认应付某某重工公司货款480万元，付款日为2019年9月30日。
    2019年3月5日，某某保理公司向某某重工公司发放保理融资款480万元。
    2019年9月30日，某某供应链公司未向某某保理公司付款。
    2019年10月15日，某某保理公司发函催收，某某重工公司回函称：其与某某供应链公司之间的货物存在质量争议，某某供应链公司已于2019年8月1日书面主张质量索赔120万元，故拒绝承担回购责任。某某保理公司主张某某重工公司应依约承担有追索权保理回购义务，支付本金480万元及利息、罚息；某某供应链公司应承担应收账款付款责任。某某重工公司抗辩：基础交易存在质量争议，且应收账款确认书未取得其书面同意，某某保理公司未在约定期限内通知债务人。某某供应链公司抗辩：质量索赔成立，应抵销120万元。
    案件统计：某某保理公司已回款0元，未回款480万元；某某供应链公司主张可抵销120万元，剩余应付360万元。
    法院审理认为：有追索权保理中保理人可向应收账款债权人主张回购或向债务人主张应收账款债权；应收账款确认书真实有效，债务人未在确认时提出异议；质量争议属基础合同另一法律关系，不影响保理人向债务人主张已确认的应收账款，但债务人可依基础合同抗辩的部分应审查。裁判结果：某某重工公司于判决生效之日起十日内支付某某保理公司回购款480万元及利息；某某供应链公司在360万元范围内承担付款责任。
    """

    func testAllModulesWithLiveModel() async throws {
        guard ProcessInfo.processInfo.environment["OPENLAWYER_LIVE_VIZ"] == "1" else {
            throw XCTSkip("未设置 OPENLAWYER_LIVE_VIZ=1，跳过真实模型测试")
        }
        let keyURL = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support/OpenLawyer/llm.key")
        let key = try String(contentsOf: keyURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let settings = AppSettings(baseURL: "https://opencode.ai/zen/go/v1", model: "deepseek-v4.1-flash", apiKey: key)
        let modules = LitigationVisualizationCatalog.modules
        let outRoot = URL(fileURLWithPath: "/tmp/viz_live")
        try? FileManager.default.removeItem(at: outRoot)
        try FileManager.default.createDirectory(at: outRoot, withIntermediateDirectories: true)

        actor Results {
            var lines: [String] = []
            func add(_ line: String) { lines.append(line) }
            func all() -> [String] { lines.sorted() }
        }
        let results = Results()

        await withTaskGroup(of: Void.self) { group in
            for module in modules {
                group.addTask {
                    let start = Date()
                    let system = NativeVisualizationPrompt.system(moduleID: module.id)
                    let user = NativeVisualizationPrompt.user(materials: self.material, instruction: "这是测试案件，请完整提取结构化底稿。")
                    do {
                        let raw = try await LLMClient().complete(settings: settings, system: system, user: user, temperature: 0.2)
                        guard let data = VizCaseDataParser.parse(raw) else {
                            let snippet = String(raw.prefix(160)).replacingOccurrences(of: "\n", with: " ")
                            await results.add("FAIL \(module.id) \(module.title) parse-failed raw=\(snippet)")
                            return
                        }
                        let outputs = NativeVisualizationRenderer.render(moduleID: module.id, data: data)
                        let dir = outRoot.appendingPathComponent(module.id, isDirectory: true)
                        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                        for item in outputs {
                            try item.content.write(to: dir.appendingPathComponent(item.fileName), atomically: true, encoding: .utf8)
                        }
                        // verify non-empty and expected key content
                        let nonEmpty = outputs.allSatisfy { !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                        let svgValid = outputs.filter { $0.fileName.hasSuffix(".svg") }.allSatisfy { $0.content.hasPrefix("<svg") && $0.content.hasSuffix("</svg>") }
                        let htmlValid = outputs.filter { $0.fileName.hasSuffix(".html") }.allSatisfy { $0.content.contains("<!doctype html>") && $0.content.contains("</html>") }
                        let elapsed = Int(Date().timeIntervalSince(start))
                        let status = (nonEmpty && svgValid && htmlValid) ? "PASS" : "FAIL"
                        let detail = "\(status) \(module.id) \(module.title) \(elapsed)s events=\(data.events.count) parties=\(data.parties.count) relations=\(data.relations.count) claims=\(data.claims.count) facts=\(data.facts.count) stats=\(data.stats.items.count) files=\(outputs.map(\.fileName).joined(separator: ","))"
                        await results.add(detail)
                    } catch {
                        await results.add("FAIL \(module.id) \(module.title) error=\(error.localizedDescription)")
                    }
                }
            }
        }
        let lines = await results.all()
        print("=== LIVE VIZ RESULTS ===")
        for line in lines { print(line) }
        print("=== END ===")
        let failures = lines.filter { $0.hasPrefix("FAIL") }
        XCTAssertTrue(failures.isEmpty, "真实可视化测试失败：\n" + failures.joined(separator: "\n"))
    }
}
