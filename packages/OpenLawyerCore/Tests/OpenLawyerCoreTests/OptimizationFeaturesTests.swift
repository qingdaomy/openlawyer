import XCTest
@testable import OpenLawyerCore

final class OptimizationFeaturesTests: XCTestCase {
    func testDisputePlannerParseSelectAndFallback() {
        let json = #"[{"title":"500万元借款是否实际交付","keywords":["500万元","转账","交付"]},{"title":"利息及逾期利息如何计算","keywords":["利息","逾期"]}]"#
        let disputes = EvidenceDisputePlanner.parse(json)
        XCTAssertEqual(disputes.count, 2)
        XCTAssertEqual(disputes[0].title, "500万元借款是否实际交付")
        let units = [
            L2DistilledUnit(id: "d1", taskID: "T001", volumeIndex: 1, volumeTitle: "卷1", fileNames: ["卷1"], pageRanges: ["第1页"], distilledText: "2024年1月1日转账交付500万元，借款合同。", charCount: 20),
            L2DistilledUnit(id: "d2", taskID: "T002", volumeIndex: 1, volumeTitle: "卷1", fileNames: ["卷1"], pageRanges: ["第2页"], distilledText: "年利率6%，利息自逾期之日起计算。", charCount: 18)
        ]
        let selected = EvidenceDisputePlanner.selectUnits(for: disputes[0], from: units)
        XCTAssertEqual(selected.map(\.taskID), ["T001"])
        let fallback = EvidenceDisputePlanner.fallbackDisputes(units: units)
        XCTAssertFalse(fallback.isEmpty)
    }

    func testChecklistAuditDetectsCauseAndUncoveredElements() {
        let report = "## 证据清单\n借条、银行转账流水、年利率6%、微信催告、诉讼时效中断。"
        let ledger = EvidenceLedgerBuilder.build(
            caseTypeRaw: "civil",
            facts: "民间借贷纠纷，赵甲起诉钱乙返还借款本金500万元",
            files: [EvidenceLedgerSourceFile(name: "借条.txt", text: "借条：赵甲出借500万元，年利率6%，2023年9月到期。微信催告还款。")],
            report: report
        )
        let audit = EvidenceChecklistAuditor.audit(caseTypeRaw: "civil", facts: ledger.facts, report: report, chunks: ledger.chunks)
        XCTAssertEqual(audit.causeName, "民间借贷纠纷")
        XCTAssertGreaterThan(audit.coverageRate, 0.4)
        XCTAssertTrue(audit.elements.contains { $0.element.contains("借贷合意") && $0.covered })
        XCTAssertFalse(audit.summary.isEmpty)
    }

    func testElectronicSQLiteSearchAndOpenClueResolvedOnAppend() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ol-e-search-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("electronic_records.sqlite")
        let csv = "time,who,message\n2024-01-01,赵甲,借款500万元转账凭证\n2024-02-01,钱乙,今天天气不错\n"
        let ingested = ElectronicDataGovernor.ingest(fileName: "chat.csv", text: csv, facts: "借款纠纷", caseTypeRaw: "civil", caseDbURL: dbURL, mapping: [:], privacyRedacted: true)
        XCTAssertNotNil(ingested.summary.storedPath)
        let etHits = EvidenceRetriever.searchElectronicDatabase(path: dbURL.path, query: "借款", limit: 5)
        XCTAssertFalse(etHits.isEmpty)
        XCTAssertEqual(etHits.first?.route, "电子数据 SQLite")
        XCTAssertTrue(etHits.first?.coordinate.contains("第") ?? false)

        let baseFiles = [EvidenceLedgerSourceFile(name: "卷1.txt", text: "借款合同\n赵甲与钱乙签订借款合同，金额500万元。")]
        var first = EvidenceLedgerBuilder.build(caseTypeRaw: "civil", facts: "借款纠纷", files: baseFiles, report: "证据清单 借款合同")
        first.openClues = [EvidenceOpenClue(query: "补充转账凭证", reason: "蒸馏库未命中")]
        let appended = EvidenceLedgerBuilder.append(
            previous: first,
            newFiles: [EvidenceLedgerSourceFile(name: "补1-转账凭证.txt", text: "补充转账凭证\n2024年1月2日赵甲向钱乙转账500万元，摘要借款。")],
            facts: first.facts,
            report: first.audit.items.map(\.name).joined(separator: " ") + " 补充转账凭证"
        )
        XCTAssertEqual(appended.openClues?.first?.resolved, true)
        XCTAssertFalse(appended.openClues?.first?.relatedChunkIDs.isEmpty ?? true)
        let merged = EvidenceRetriever.search(ledger: appended, query: "借款转账", limit: 10, electronicDBPath: dbURL.path)
        XCTAssertTrue(merged.hits.contains { $0.route.contains("电子数据") || $0.route.contains("BM25") || $0.route.contains("实体图") })
    }

    func testDeliveryValidatorGuidesRedTeamAndV2DiffTop() {
        let files1 = [EvidenceLedgerSourceFile(name: "借款合同.txt", text: "借款合同\n2024年1月1日签订借款合同，金额100000元，甲方张三。")]
        let report = "## 证据清单\n| 序号 | 证据名称 | 来源 | 证明目的 | 摘录 | 风险 |\n|---|---|---|---|---|---|\n| 1 | 借款合同 | 原件 | 证明借贷 | 100000元 | 待核实 |"
        let ledger1 = EvidenceLedgerBuilder.build(caseTypeRaw: "civil", facts: "民间借贷纠纷", files: files1, report: report)
        let quality = EvidenceDeliveryValidator.validate(ledger: ledger1, legalSnapshot: LegalSourceSnapshot.extract(from: "依据《中华人民共和国民法典》第五百六十三条"))
        XCTAssertGreaterThan(quality.transcriptColumnsChecked, 0)
        XCTAssertTrue(quality.summary.contains("16 列"))
        XCTAssertTrue(quality.errors.allSatisfy { $0.severity == "error" })

        let guide = EvidenceAuxiliaryGuidesBuilder.supplementGuide(caseTypeTitle: "民商事案件", ledger: ledger1)
        XCTAssertTrue(guide.contains("证据补正实操指引"))
        XCTAssertTrue(guide.contains("补正操作指引"))
        let handbook = EvidenceAuxiliaryGuidesBuilder.plainHandbook(caseTypeTitle: "民商事案件", ledger: ledger1)
        XCTAssertTrue(handbook.contains("大白话"))
        let red = EvidenceRedTeamReviewBuilder.build(caseTypeTitle: "民商事案件", ledger: ledger1, report: report, legalSnapshot: nil)
        XCTAssertTrue(red.contains("红军挑刺复核报告"))
        XCTAssertTrue(red.contains("优先补强清单"))

        let ledger2 = EvidenceLedgerBuilder.build(
            caseTypeRaw: "civil", facts: "民间借贷纠纷",
            files: files1 + [EvidenceLedgerSourceFile(name: "补1-转账凭证.txt", text: "转账凭证\n2024年1月2日转账100000元。")],
            report: report + "\n转账凭证 2024年1月2日 100000元",
            previous: ledger1
        )
        XCTAssertNotNil(ledger2.audit.incremental)
        if let data = CaseBriefDOCXBuilder.build(title: "案件提纲", caseTypeTitle: "民商事案件", ledger: ledger2) {
            let text = String(decoding: data, as: UTF8.self)
            let diffRange = text.range(of: "本次更新与前版差异说明")
            let overviewRange = text.range(of: "案件概览与材料目录")
            XCTAssertNotNil(diffRange)
            XCTAssertNotNil(overviewRange)
            if let diffRange, let overviewRange {
                XCTAssertLessThan(diffRange.lowerBound, overviewRange.lowerBound, "V2 差异说明必须在最前面")
            }
        } else {
            XCTFail("案件提纲生成失败")
        }
    }
}
