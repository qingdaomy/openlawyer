import XCTest
@testable import OpenLawyerCore

final class RetrievalReconciliationTests: XCTestCase {
    private func makeLedger() -> EvidenceLedger {
        let text = """
        卷内文件目录
        | 序号 | 文件名称 | 页码 |
        | --- | --- | --- |
        | 1 | 借款合同 | 1-2 |
        | 2 | 银行转账凭证 | 3 |
        | 3 | 不存在材料 | 4 |

        借款合同
        甲方（出借人）：张三
        乙方（借款人）：李四
        2024年1月1日签订借款合同，借款金额100000元。

        \u{000C}
        2024年1月2日张三通过银行转账向李四支付100000元。
        """
        let file2 = """
        询问笔录
        被告人：王五
        2024年2月1日 王五确认收到还款20000元。
        """
        let report = """
        ## 证据清单
        | 序号 | 证据名称 | 来源 | 证明目的 | 摘录 | 风险 |
        |---|---|---|---|---|---|
        | 1 | 借款合同 | 原件 | 借贷合意 | 100000元 | 待核实 |
        | 2 | 银行转账凭证 | 流水 | 交付 | 100000元 | 无 |
        张三、李四、王五均出现在报告中。
        """
        return EvidenceLedgerBuilder.build(
            caseTypeRaw: "civil",
            facts: "借款纠纷",
            files: [
                EvidenceLedgerSourceFile(name: "卷1（上）借款合同.pdf", text: text),
                EvidenceLedgerSourceFile(name: "卷1（中）询问笔录.pdf", text: file2)
            ],
            report: report
        )
    }

    func testEntityGraphBM25AndMultiHopRetrieval() {
        let ledger = makeLedger()
        let graph = ledger.entityGraph ?? EvidenceEntityGraph.build(from: ledger.chunks)
        XCTAssertTrue(graph.nodes.contains { $0.name == "张三" })
        XCTAssertTrue(graph.nodes.contains { $0.kind == "amount" || $0.kind == "person" })
        let bm25 = EvidenceRetriever.searchBM25(chunks: ledger.chunks, query: "借款合同", limit: 5)
        XCTAssertFalse(bm25.isEmpty)
        XCTAssertTrue(bm25.contains { $0.route == "BM25" })
        let hits = EvidenceRetriever.search(ledger: ledger, query: "张三借款转账", limit: 8)
        XCTAssertFalse(hits.hits.isEmpty)
        let noHit = EvidenceRetriever.search(ledger: ledger, query: "xyzqqq", limit: 8)
        XCTAssertTrue(noHit.hits.isEmpty)
        XCTAssertFalse(noHit.openClues.isEmpty)
        let trace = EvidenceRetriever.multiHopTrace(graph: graph, chunks: ledger.chunks, query: "张三", maxHops: 3)
        XCTAssertFalse(trace.isEmpty)
    }

    func testVolumeGroupingTOCReconciliationAndRoster() {
        let ledger = makeLedger()
        let groups = EvidenceVolumeGrouper.group(files: ledger.files)
        XCTAssertFalse(groups.isEmpty)
        let toc = CaseFileTOCParser.parse(chunks: ledger.chunks)
        XCTAssertEqual(toc.count, 3)
        XCTAssertEqual(toc.first?.name, "借款合同")
        XCTAssertEqual(toc.first?.pageStart, 1)
        XCTAssertEqual(toc.first?.pageEnd, 2)
        let report = CaseFileReconciler.reconcile(ledger: ledger, report: ledger.facts + "证据清单 借款合同 银行转账凭证 张三 李四 王五 不存在材料")
        XCTAssertTrue(report.tocMissingInSource.contains("不存在材料"))
        XCTAssertTrue(report.roster.contains { $0.name == "张三" })
        XCTAssertTrue(report.roster.contains { $0.name == "王五" })
        XCTAssertFalse(report.l2Manifest.isEmpty)
        XCTAssertTrue(report.summaryText.contains("分卷"))
    }

    func testAppendFreezesOldIDsAndContinuesNewIDs() {
        let firstLedger = makeLedger()
        let maxOld = firstLedger.chunks.compactMap { Int($0.id.replacingOccurrences(of: "L2-", with: "")) }.max() ?? 0
        let appended = EvidenceLedgerBuilder.append(
            previous: firstLedger,
            newFiles: [EvidenceLedgerSourceFile(name: "补1-转账凭证.txt", text: "补充材料\n2024年3月1日 追加转账5000元。")],
            facts: firstLedger.facts + "\n补充材料",
            report: "补充 转账凭证 5000元"
        )
        XCTAssertEqual(appended.chunks.count, firstLedger.chunks.count + 1)
        XCTAssertEqual(appended.chunks.prefix(firstLedger.chunks.count).map(\.id), firstLedger.chunks.map(\.id))
        XCTAssertEqual(appended.chunks.last?.id, String(format: "L2-%05d", maxOld + 1))
        XCTAssertTrue(appended.audit.incremental?.addedFiles.contains("补1-转账凭证.txt") ?? false)
    }

    func testCaseSourceVerification() {
        let snapshot = LegalSourceSnapshot.extract(from: "参见（2021）最高法民申123号。")
        let verified = LegalSourceSnapshot.verifyCases(snapshot) { citation in
            .init(citation: citation, caseName: "某合同纠纷案", court: "最高人民法院", decisionDate: "2021-12-01", summary: "裁判要点", sourceURL: "https://wenshu.court.gov.cn/", status: "现行有效", sourceLevel: "L2 本地案例快照")
        }
        XCTAssertEqual(verified.cases.first?.sourceLevel, "L2 本地案例快照")
        XCTAssertTrue(verified.cases.first?.verificationStatus.contains("已核验") ?? false)
    }
}
