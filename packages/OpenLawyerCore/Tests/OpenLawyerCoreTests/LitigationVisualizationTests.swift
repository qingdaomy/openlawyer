import XCTest
@testable import OpenLawyerCore

final class LitigationVisualizationTests: XCTestCase {
    func testModulesCoverNineKnownSkillsAndGroups() {
        XCTAssertEqual(LitigationVisualizationCatalog.modules.count, 9)
        XCTAssertEqual(Set(LitigationVisualizationCatalog.modules.map(\.id)).count, 9)
        for id in ["V0", "V1", "V2", "V3", "V4", "V5", "V6", "V7", "V8"] {
            let m = LitigationVisualizationCatalog.module(id: id)
            XCTAssertNotNil(m, id)
            XCTAssertFalse(m?.skillFolder.isEmpty ?? true)
            XCTAssertFalse(m?.subtitle.isEmpty ?? true)
        }
        XCTAssertEqual(LitigationVisualizationCatalog.module(id: "v8")?.skillFolder, "mqc-fact-chronology-master")
        XCTAssertTrue(LitigationVisualizationCatalog.modules(in: "先理清材料").contains { $0.id == "V8" })
        XCTAssertEqual(LitigationVisualizationCatalog.upstreamLicense, "AGPL-3.0-only")
    }

    func testParseCaseDataFromModelJSONAndRendersModuleOutputs() {
        let raw = """
        ```json
        {
          "caseName": "华岳保理诉远航重工保理合同纠纷",
          "cause": "保理合同纠纷",
          "summary": "2019年签订保理合同，2020年发生回款争议。",
          "events": [
            {"date":"2019-03-01","title":"签订保理合同","detail":"双方签订有追索权保理合同","source":"合同第1页","disputed":false},
            {"date":"2020-05-10","title":"应收账款到期","detail":"买方未付款","source":"对账单","disputed":true}
          ],
          "parties": [
            {"name":"华岳保理","role":"原告"},
            {"name":"远航重工","role":"被告"}
          ],
          "relations": [{"from":"华岳保理","to":"远航重工","label":"保理合同关系","source":"合同"}],
          "claims": [{"issue":"是否构成根本违约","claimant":"原告","claim":"主张解除合同","defense":"被告认为不构成","courtView":"需审查合同目的","basis":"民法典","source":"起诉状"}],
          "facts": [{"date":"2019-03-01","fact":"双方签订保理合同","source":"合同第1页","dispute":"被告主张未签署","disputed":true}],
          "stats": {"title":"回款情况","unit":"元","items":[{"label":"已回款","value":120},{"label":"未回款","value":80}]}
        }
        ```
        """
        guard let data = VizCaseDataParser.parse(raw) else { return XCTFail("底稿解析失败") }
        XCTAssertEqual(data.caseName, "华岳保理诉远航重工保理合同纠纷")
        XCTAssertEqual(data.events.count, 2)
        XCTAssertEqual(data.events[0].id, "E1")
        XCTAssertEqual(data.events[1].id, "E2")
        XCTAssertEqual(data.parties.count, 2)
        XCTAssertEqual(data.claims.first?.issue, "是否构成根本违约")

        for id in ["V2", "V4", "V3", "V5", "V6", "V8", "V7", "V0"] {
            let outputs = NativeVisualizationRenderer.render(moduleID: id, data: data)
            XCTAssertGreaterThanOrEqual(outputs.count, 2, id)
            XCTAssertTrue(outputs.contains { $0.fileName == "案件底稿.json" }, id)
            XCTAssertTrue(outputs.contains { $0.fileName == "案件底稿.md" }, id)
        }
        let timeline = NativeVisualizationRenderer.render(moduleID: "V2", data: data).first { $0.fileName == "时间轴.svg" }?.content ?? ""
        XCTAssertTrue(timeline.hasPrefix("<svg"))
        XCTAssertTrue(timeline.contains("签订保理合同"))
        XCTAssertTrue(timeline.contains("合同第1页"))
        let board = NativeVisualizationRenderer.render(moduleID: "V8", data: data).first { $0.fileName == "案件看板.html" }?.content ?? ""
        XCTAssertTrue(board.contains("<!doctype html>"))
        XCTAssertTrue(board.contains("待律师裁决"))
        XCTAssertTrue(board.contains("focusEvent"))
        let relations = NativeVisualizationRenderer.render(moduleID: "V3", data: data).first { $0.fileName == "法律关系图.svg" }?.content ?? ""
        XCTAssertTrue(relations.contains("保理合同关系"))
        let confrontation = NativeVisualizationRenderer.render(moduleID: "V5", data: data).first { $0.fileName == "庭审对抗图.svg" }?.content ?? ""
        XCTAssertTrue(confrontation.contains("是否构成根本违约"))
        let chart = NativeVisualizationRenderer.render(moduleID: "V6", data: data).first { $0.fileName == "法律图表.svg" }?.content ?? ""
        XCTAssertTrue(chart.contains("回款情况"))
        XCTAssertTrue(chart.contains("120"))
    }

    func testParserRejectsNonJSONAndToleratesEmptyFields() {
        XCTAssertNil(VizCaseDataParser.parse("模型没有返回 JSON"))
        let data = VizCaseDataParser.parse("{\"caseName\":\"测试案\",\"events\":[],\"parties\":[]}")
        XCTAssertEqual(data?.caseName, "测试案")
        XCTAssertTrue(data?.events.isEmpty ?? false)
        let timeline = NativeVisualizationRenderer.timelineSVG(data ?? VizCaseData())
        XCTAssertTrue(timeline.contains("案件时间轴"))
        XCTAssertTrue(timeline.contains("暂无可提取"))
    }
}
