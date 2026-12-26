import XCTest
@testable import OpenLawyerCore

final class LargeCaseAndDeliveryTests: XCTestCase {
    func testVolumeDistillationPlanRespectsPageAndCharLimits() {
        let page = String(repeating: "证据内容与事实经过。", count: 30)
        let pages = (1...120).map { "第\($0)页\n\(page)" }.joined(separator: "\n\u{000C}\n")
        let files = [EvidenceLedgerSourceFile(name: "刑事卷1.pdf", text: pages)]
        let tasks = VolumeDistillationPlanner.plan(files: files)
        XCTAssertGreaterThan(tasks.count, 1)
        XCTAssertTrue(tasks.allSatisfy { $0.charCount <= VolumeDistillationPlanner.maxCharsPerTask + 200 })
        XCTAssertTrue(tasks.allSatisfy { $0.id.hasPrefix("T") })
        XCTAssertTrue(tasks.contains { $0.pageRanges.joined().contains("第") })
        // 拆分不能丢失任何页：1...120 每一页都必须出现在某个任务的原文里
        let allTaskText = tasks.map(\.text).joined(separator: "\n")
        for pageNo in 1...120 {
            XCTAssertTrue(allTaskText.contains("第\(pageNo)页"), "拆分丢失第\(pageNo)页原文")
        }
        // 硬门禁：缺一项不能通过
        let unit = L2DistilledUnit(id: "L2D-T001", taskID: tasks[0].id, volumeIndex: tasks[0].volumeIndex, volumeTitle: tasks[0].volumeTitle, fileNames: tasks[0].fileNames, pageRanges: tasks[0].pageRanges, distilledText: "蒸馏结果", charCount: 4)
        let barrier = VolumeDistillationPlanner.barrier(plannedTaskIDs: tasks.map(\.id), completed: [unit])
        XCTAssertFalse(barrier.passed)
        XCTAssertEqual(barrier.missing.count, tasks.count - 1)
    }

    func testL2ValidationRejectsTruncatedOrMissingCoordinate() {
        let task = EvidenceVolumeTask(
            id: "T001", volumeIndex: 1, volumeTitle: "证据卷四.pdf",
            fileNames: ["证据卷四.pdf"], pageRanges: ["证据卷四.pdf 第33-35页"],
            charCount: 1000, text: "第一页内容"
        )
        let good = String(repeating: "时间线：2024年1月1日签订合同，证据卷四.pdf 第33页；存在矛盾与待核实事项。", count: 8)
        XCTAssertTrue(EvidenceVolumeCompletenessProbe.isValid(task: task, text: good))
        let short = "只有一句话，没有页码。"
        XCTAssertFalse(VolumeDistillationPlanner.l2ValidationIssues(task: task, text: short).isEmpty)
        let truncated = good + "第35页内容写到一半，2024年2月"
        XCTAssertTrue(VolumeDistillationPlanner.l2ValidationIssues(task: task, text: truncated).contains { $0.contains("截断") })
        let noPage = String(repeating: "时间线：2024年1月1日签订合同，证据卷四.pdf；存在待核实。", count: 8)
        XCTAssertTrue(VolumeDistillationPlanner.l2ValidationIssues(task: task, text: noPage).contains { $0.contains("页码") })
    }

    private enum EvidenceVolumeCompletenessProbe {
        static func isValid(task: EvidenceVolumeTask, text: String) -> Bool {
            VolumeDistillationPlanner.l2ValidationIssues(task: task, text: text).isEmpty
        }
    }

    func testDisputeMapReduceBatchPlanning() {
        let short = ["第一类事实摘要", "第二类事实摘要"]
        XCTAssertEqual(VolumeDistillationPlanner.disputeBatches(texts: short).count, 1)
        let longTexts = (1...4).map { _ in String(repeating: "事实与证据坐标", count: 3000) }
        let batches = VolumeDistillationPlanner.disputeBatches(texts: longTexts)
        XCTAssertGreaterThan(batches.count, 1)
        XCTAssertEqual(Set(batches.flatMap { $0 }), Set(0..<longTexts.count))
    }

    func testLearnedSkillFromLargeCaseDistillation() {
        let files = [EvidenceLedgerSourceFile(name: "刑事卷1.pdf", text: "借款合同。2024年1月1日转账100000元。")]
        let ledger = EvidenceLedgerBuilder.build(caseTypeRaw: "civil", facts: "借款纠纷", files: files, report: "## 证据清单\n| 序号 | 证据名称 | 来源 | 证明目的 | 摘录 | 风险 |\n|---|---|---|---|---|---|\n| 1 | 借款合同 | 原件 | 借贷 | 10万元 | 待核实 |")
        let unit = L2DistilledUnit(id: "L2D-T001", taskID: "T001", volumeIndex: 1, volumeTitle: files[0].name, fileNames: [files[0].name], pageRanges: ["第1页"], distilledText: "蒸馏", charCount: 2)
        let result = VolumeDistillationResult(planTaskCount: 1, completedTaskCount: 1, barrierPassed: true, missingTaskIDs: [], units: [unit], l1Summaries: [L1DisputeSummary(id: "L1-01", category: "合同协议", summary: "摘要", batchCount: 1, charCount: 2)], l0MasterLedger: "L0", totalSourceChars: 100, totalDistilledChars: 20)
        let skill = LargeCaseSkillExtractor.extract(caseTypeRaw: "civil", caseTypeTitle: "民商事案件", ledger: ledger, distillation: result, report: "报告")
        XCTAssertTrue(skill.name.contains("大卷宗蒸馏"))
        XCTAssertTrue(skill.body.contains("L2 完整性硬门禁"))
        XCTAssertTrue(skill.body.contains("Map-Reduce"))
        XCTAssertTrue(skill.body.contains("lawmap") || skill.body.contains(".lawmap"))
    }

    func testElectronicDataGovernanceRedactsStoresAndFilters() throws {
        let csv = """
        time,speaker,message
        2024-01-01,张三,借款100000元什么时候还
        2024-01-02,李四,今天天气不错
        2024-01-03,张三,我把银行卡号6222000011112222发你，转账还款
        2024-01-04,王五,晚上吃什么
        """
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ol-et-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("electronic_records.sqlite")
        let result = ElectronicDataGovernor.ingest(
            fileName: "chat.csv",
            text: csv,
            facts: "借款合同纠纷，原告催告还款",
            caseTypeRaw: "civil",
            caseDbURL: dbURL,
            mapping: [:],
            privacyRedacted: true
        )
        XCTAssertEqual(result.rows.count, 4)
        XCTAssertGreaterThan(result.summary.matchedRows, 0)
        XCTAssertLessThan(result.summary.matchedRows, 4)
        XCTAssertFalse(result.matchedText.contains("晚上吃什么"))
        XCTAssertFalse(result.rows[2].redactedText.contains("6222000011112222"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: dbURL.path))
        let db = try Database(path: dbURL.path)
        let total = try db.scalar("SELECT COUNT(*) FROM electronic_records")
        XCTAssertEqual(total, 4)
        let redactedRows = try db.query("SELECT redacted_text FROM electronic_records") { $0.string(0) }
        XCTAssertTrue(redactedRows.allSatisfy { !$0.contains("6222000011112222") })
        // JSON / HTML 行解析
        let jsonRows = ElectronicDataGovernor.parseRows(fileName: "chat.json", text: #"{"records":[{"who":"张三","text":"借款"},{"who":"李四","text":"天气"}]}"#)
        XCTAssertEqual(jsonRows.count, 2)
        let htmlRows = ElectronicDataGovernor.parseRows(fileName: "page.html", text: "<table><tr><td>借款</td><td>10万元</td></tr><tr><td>无关</td><td>天气</td></tr></table>")
        XCTAssertEqual(htmlRows.count, 2)
    }

    func testLawMapVaultSealOpenAndTamper() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ol-lawmap-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let key = try LawMapVault.loadOrCreateKey(at: dir.appendingPathComponent("lawmap.key"))
        let mapping = ["主体A": "张三", "主体B": "某某有限公司"]
        let url = dir.appendingPathComponent("case.lawmap")
        try LawMapVault.write(mapping, to: url, key: key)
        XCTAssertEqual(try LawMapVault.read(from: url, key: key), mapping)
        XCTAssertNil(try Data(contentsOf: url).range(of: Data("张三".utf8)))
        var tampered = try Data(contentsOf: url)
        tampered[tampered.count - 1] ^= 0xFF
        XCTAssertThrowsError(try LawMapVault.open(tampered, key: key))
        let wrongKey = LawMapVault.generateKey()
        XCTAssertThrowsError(try LawMapVault.read(from: url, key: wrongKey))
    }

    func testCaseBriefDOCXContainsYellowHighlightAndLedgerContent() {
        let files = [EvidenceLedgerSourceFile(name: "借款合同.txt", text: "借款合同\n甲方张三\n2024年1月1日签订借款合同，金额100000元。")]
        let report = "## 证据清单\n| 序号 | 证据名称 | 来源 | 证明目的 | 摘录 | 风险 |\n|---|---|---|---|---|---|\n| 1 | 借款合同 | 原件 | 证明借贷 | 100000元 | 待核实原件 |"
        let ledger = EvidenceLedgerBuilder.build(caseTypeRaw: "civil", facts: "借款合同纠纷", files: files, report: report)
        let data = CaseBriefDOCXBuilder.build(title: "案件提纲", caseTypeTitle: "民商事案件", ledger: ledger)
        XCTAssertNotNil(data)
        if let data {
            XCTAssertTrue(data.starts(with: Data("PK".utf8)))
            let text = String(decoding: data, as: UTF8.self)
            XCTAssertTrue(text.contains("word/document.xml"))
            XCTAssertTrue(text.contains("FFF3B0"))
            XCTAssertTrue(text.contains("案件提纲") || text.contains("案件提纲".data(using: .utf8)?.base64EncodedString() ?? ""))
            XCTAssertTrue(text.contains("七、法源与案例来源核验") || text.contains("法源与案例来源核验"))
        }
    }

    func testLegalSourceWaterfallFields() {
        let snapshot = LegalSourceSnapshot.extract(from: "依据《中华人民共和国民法典》第五百六十三条及（2021）最高法民申123号。")
        let verified = LegalSourceSnapshot.verify(snapshot) { _, _ in
            .init(lawName: "中华人民共和国民法典", articleNo: "第五百六十三条", text: "条文", status: "现行有效", sourceLevel: "L1 离线法规库", versionDate: "2020-05-28", validity: "现行有效", sourceURL: "local://laws.db")
        }
        XCTAssertEqual(verified.laws.first?.sourceLevel, "L1 离线法规库")
        XCTAssertEqual(verified.laws.first?.versionDate, "2020-05-28")
        XCTAssertEqual(verified.laws.first?.validity, "现行有效")
        XCTAssertEqual(verified.cases.first?.sourceLevel, "L4 待裁判文书原文核验")
    }
}
