import XCTest
@testable import OpenLawyerCore

final class EvidenceReviewCompletenessTests: XCTestCase {
    func testCompleteCivilReportPasses() {
        let text = """
        # 阅卷分析报告
        ## 一、证据清单与概览
        买卖合同、转账凭证、催款记录，证明合同关系及欠款事实。
        ## 二、事实时间线
        | 时间 | 事件 | 证据依据 | 备注 |
        | 2024-01-01 | 签订合同 | 买卖合同 | 原件待核对 |
        ## 三、争议焦点
        被告是否应当支付货款及违约金。
        ## 四、证据三性与质证
        对合同真实性、合法性、关联性及证明力逐项分析。
        ## 五、法律适用与责任承担
        依据民法典合同编关于违约责任的规定承担付款责任。
        ## 六、下一步建议
        建议补充交付凭证原件、对账单及催款记录原始载体，并向法院申请调取被告银行流水；如对方提出质量抗辩，应补充验收记录与沟通记录，必要时申请质量鉴定。以上事实与证据均需与原件核对，不能确认的内容标注待核实。
        """
        let result = EvidenceReviewCompleteness.assessAggregate(text, caseType: "civil")
        XCTAssertTrue(result.isComplete, result.summary)
        XCTAssertTrue(result.missingSections.isEmpty)
        XCTAssertFalse(result.endsAbruptly)
    }

    func testTruncatedReportFailsAndShowsMissingSections() {
        let text = "## 一、证据清单\n证据为买卖合同和转账凭证。## 二、事实时间线\n2024年1月1日签订合同，2024年2月"
        let result = EvidenceReviewCompleteness.assessAggregate(text, caseType: "civil")
        XCTAssertFalse(result.isComplete)
        XCTAssertTrue(result.endsAbruptly)
        XCTAssertFalse(result.missingSections.isEmpty)
        XCTAssertTrue(result.summary.contains("字"))
    }

    func testPreservationDetectsRewrittenReport() {
        let old = """
        ## 一、证据清单
        原告提交借款合同、转账凭证与微信催款记录，证明被告借款十万元到期未还。
        ## 二、争议焦点
        被告是否应当偿还借款本金及利息，诉讼时效是否届满。
        ## 三、法律适用
        依据民法典第六百七十五条、第六百七十六条，借款人应按期返还借款并支付利息。
        """
        let good = old + "\n## 四、时间轴\n| 时间 | 事件 | 依据 |\n| 2024-01-01 | 转账十万元 | 转账凭证 |"
        XCTAssertTrue(EvidenceReviewCompleteness.preservation(of: old, in: good).isPreserved)

        let bad = "## 案件概述\n原告起诉被告要求还款，案件正在审理中。"
        let report = EvidenceReviewCompleteness.preservation(of: old, in: bad)
        XCTAssertFalse(report.isPreserved)
        XCTAssertFalse(report.missingHeadings.isEmpty)
    }

    func testPreservationOfMarkdownTablesAndLists() {
        let old = """
        ## 一、证据清单
        | 序号 | 证据名称 | 证明目的 |
        | --- | --- | --- |
        | 1 | 借款合同 | 证明借贷合意及利率期限约定 |
        | 2 | 银行转账凭证 | 证明原告交付借款十万元 |
        ## 二、事实梳理
        - 2024年1月1日双方签订借款合同，约定借款本金十万元。
        - 2024年1月2日原告通过银行转账交付十万元。
        """
        let good = old + "\n\n## 时间轴\n| 时间 | 事件 | 依据 |\n| --- | --- | --- |\n| 2024-01-01 | 签订合同 | 借款合同 |"
        let report = EvidenceReviewCompleteness.preservation(of: old, in: good)
        XCTAssertTrue(report.isPreserved, "表格/列表报告追加内容后应判定为完整保留：\(report)")
        XCTAssertEqual(report.lineRatio, 1.0, accuracy: 0.001)
        XCTAssertTrue(report.missingHeadings.isEmpty)
    }

    func testDestructiveIntentDetection() {
        XCTAssertFalse(EvidenceReviewCompleteness.allowsDestructiveRewrite(question: "添加一个时间轴"))
        XCTAssertTrue(EvidenceReviewCompleteness.allowsDestructiveRewrite(question: "删除第三部分，只保留争议焦点"))
    }

    func testCompleteLongHelpers() {
        let json = #"{"choices":[{"finish_reason":"length","message":{"content":"这是一段被截断的内容"}}]}"#
        let completion = try? LLMClient.extractCompletion(from: Data(json.utf8), allowReasoningFallback: false)
        XCTAssertEqual(completion?.finishReason, "length")
        XCTAssertTrue(completion?.isTruncated ?? false)
        XCTAssertEqual(LLMClient.dropRepeatedOverlap(previous: "第一段内容结束。", continuation: "结束。第二段继续。"), "第二段继续。")
    }
}
