import XCTest
@testable import OpenLawyerCore

final class EvidenceLedgerTests: XCTestCase {
    private let fileA = """
    借款合同
    甲方（出借人）：张三，身份证号：110101199001011234，手机：13800138000。

    第一条 借款金额：人民币10万元。
    签订日期：2024年1月1日
    \u{000C}
    银行转账凭证
    2024年1月2日 张三向李四转账100000元。
    """

    private let fileB = """
    微信聊天记录
    2024年8月15日 张三：借款到期请归还本金。
    李四：再宽限一个月。
    """

    private let report = """
    ## 一、证据清单
    | 序号 | 证据名称 | 证据来源/形式 | 证明目的 | 关键内容摘录 | 质证要点/风险 |
    | --- | --- | --- | --- | --- | --- |
    | 1 | 借款合同 | 原件 | 证明借贷合意及金额 | 借款金额人民币10万元 | 原件待核实 |
    | 2 | 不存在的证据 | 复印件 | 证明虚构事实 | 虚构内容 | 无 |

    ## 二、事实时间线
    2024年1月1日签订合同，2024年1月2日转账。
    """

    func testBuildLedgerCoordinatesIndexTimelineAndAudit() {
        let ledger = EvidenceLedgerBuilder.build(
            caseTypeRaw: "civil",
            facts: "借款合同纠纷",
            files: [
                EvidenceLedgerSourceFile(name: "借款合同.txt", text: fileA),
                EvidenceLedgerSourceFile(name: "微信聊天记录.txt", text: fileB)
            ],
            report: report
        )
        XCTAssertEqual(ledger.chunks.first?.id, "L2-00001")
        XCTAssertTrue(ledger.chunks.contains { $0.fileName == "借款合同.txt" && $0.pageNumber == 2 })
        XCTAssertTrue(ledger.chunks.allSatisfy { !$0.locationLabel.isEmpty })
        XCTAssertEqual(ledger.files.count, 2)
        XCTAssertFalse(ledger.indexItems.isEmpty)
        XCTAssertTrue(ledger.indexItems.contains { $0.category == "合同协议" || $0.category == "资金往来" || $0.category == "沟通记录" })
        XCTAssertTrue(ledger.timeline.contains { $0.dateText.contains("2024年1月1日") })
        XCTAssertTrue(ledger.l0Markdown.contains("L0"))
        XCTAssertTrue(ledger.l0Markdown.contains("L1"))

        XCTAssertEqual(ledger.audit.totalReportItems, 2)
        XCTAssertEqual(ledger.audit.items.first?.name, "借款合同")
        XCTAssertTrue(ledger.audit.items.first?.verifiedInSource ?? false)
        XCTAssertTrue(ledger.audit.items.first?.highlight ?? false)
        XCTAssertFalse(ledger.audit.items.last?.verifiedInSource ?? true)
        XCTAssertTrue(ledger.audit.warnings.contains { $0.contains("待核实") })
        XCTAssertFalse(ledger.audit.unverifiedReportItems.isEmpty)
    }

    func testIncrementalDiffBetweenBuilds() {
        let first = EvidenceLedgerBuilder.build(
            caseTypeRaw: "civil",
            facts: "借款合同纠纷",
            files: [EvidenceLedgerSourceFile(name: "借款合同.txt", text: fileA)],
            report: report
        )
        let second = EvidenceLedgerBuilder.build(
            caseTypeRaw: "civil",
            facts: "借款合同纠纷",
            files: [
                EvidenceLedgerSourceFile(name: "借款合同.txt", text: fileA + "\n补充：已催告。"),
                EvidenceLedgerSourceFile(name: "微信聊天记录.txt", text: fileB)
            ],
            report: report,
            previous: first
        )
        let diff = second.audit.incremental
        XCTAssertEqual(diff?.changedFiles, ["借款合同.txt"])
        XCTAssertEqual(diff?.addedFiles, ["微信聊天记录.txt"])
        XCTAssertEqual(diff?.removedFiles, [])
        XCTAssertFalse(diff?.summary.isEmpty ?? true)
    }

    func testPrivacyBatchMaskRestoreAndLedgerRedaction() {
        let texts = [
            "甲方张三，身份证号110101199001011234，手机13800138000。",
            "案情：张三向李四借款，联系电话13800138000。"
        ]
        let batch = PrivacyGate.redactBatch(texts, extraSensitive: ["张三"])
        XCTAssertEqual(batch.texts.count, 2)
        XCTAssertFalse(batch.mapping.isEmpty)
        XCTAssertFalse(batch.texts[0].contains("110101199001011234"))
        XCTAssertFalse(batch.texts[0].contains("13800138000"))
        XCTAssertEqual(PrivacyGate.restore(batch.texts[0], mapping: batch.mapping), texts[0])
        XCTAssertEqual(PrivacyGate.restore(batch.texts[1], mapping: batch.mapping), texts[1])

        let maskedReport = PrivacyGate.mask("张三借款100000元", mapping: batch.mapping)
        XCTAssertFalse(maskedReport.contains("张三"))
        XCTAssertTrue(PrivacyGate.restore(maskedReport, mapping: batch.mapping).contains("张三"))

        let ledger = EvidenceLedgerBuilder.build(
            caseTypeRaw: "civil",
            facts: texts[1],
            files: [
                EvidenceLedgerSourceFile(name: "证据.txt", text: texts[0]),
                EvidenceLedgerSourceFile(name: "案情.txt", text: texts[1])
            ],
            report: report,
            privacyMapping: batch.mapping,
            privacyRedacted: true
        )
        XCTAssertTrue(ledger.privacyRedacted)
        XCTAssertEqual(ledger.redactionCount, batch.mapping.count)
        XCTAssertTrue(ledger.chunks.contains { $0.text.contains("110101199001011234") })
        XCTAssertTrue(ledger.chunks.allSatisfy { !$0.modelText.contains("110101199001011234") })
        XCTAssertTrue(ledger.chunks.allSatisfy { !$0.modelText.contains("13800138000") })
    }

    func testLegalSourceVerification() {
        let snapshot = LegalSourceSnapshot.extract(from: "依据《中华人民共和国民法典》第五百六十三条及（2021）最高法民申123号。")
        let verified = LegalSourceSnapshot.verify(snapshot) { name, article in
            if name.contains("民法典"), article.contains("第五百六十三条") {
                return .init(lawName: "中华人民共和国民法典", articleNo: "第五百六十三条", text: "有下列情形之一的，当事人可以解除合同。", status: "现行有效")
            }
            return nil
        }
        XCTAssertEqual(verified.laws.count, 1)
        XCTAssertTrue(verified.laws[0].verificationStatus.contains("已核验"))
        XCTAssertFalse(verified.laws[0].note.isEmpty)
        XCTAssertEqual(verified.cases.count, 1)
        XCTAssertTrue(verified.cases[0].verificationStatus.contains("待"))
        XCTAssertTrue(verified.declaration.contains("已核验"))
    }

    func testXLSXBuilderProducesWorkbook() {
        let sheet = XLSXSheet(
            name: "证据总台账",
            columns: ["序号", "证据名称", "状态"],
            rows: [
                [XLSXCell("1"), XLSXCell("借款合同", style: .warn), XLSXCell("待核实<原件>")],
                [XLSXCell("2"), XLSXCell("转账凭证", style: .ok), XLSXCell("已定位")] 
            ],
            columnWidths: [6, 24, 30]
        )
        let data = XLSXBuilder.build(sheets: [sheet])
        XCTAssertNotNil(data)
        guard let data else {
            XCTFail("XLSX 数据为空")
            return
        }
        XCTAssertTrue(data.starts(with: Data("PK".utf8)))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("xl/workbook.xml"))
        XCTAssertTrue(text.contains("证据总台账"))
        XCTAssertTrue(text.contains("待核实&lt;原件&gt;"))
    }
}
