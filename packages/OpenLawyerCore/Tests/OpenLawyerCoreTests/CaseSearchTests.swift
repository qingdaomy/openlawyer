import XCTest
@testable import OpenLawyerCore

final class CaseSearchTests: XCTestCase {
    func testExtractsAdvancedRequestFromNaturalLanguage() {
        let request = CaseSearchIntent.extractRequest(from: "帮我查一下山东省近两年招摇撞骗罪的案例")
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.cause, "招摇撞骗罪")
        XCTAssertNotNil(request?.dateFrom)
        XCTAssertNotNil(request?.dateTo)
    }

    func testParsesSearchBoxNaturalLanguageConditions() {
        let parsed = CaseSearchIntent.parseConditions(from: "2019年1月1日至2026年12月18日 山东省 诈骗罪")
        XCTAssertEqual(parsed?.dateFrom, "2019-01-01")
        XCTAssertEqual(parsed?.dateTo, "2026-12-18")
        XCTAssertEqual(parsed?.province, "山东省")
        XCTAssertEqual(parsed?.cause, "诈骗罪")
        XCTAssertEqual(parsed?.caseType, "02")
        XCTAssertEqual(parsed?.query, "")
    }

    func testParsesCityAndCivilCause() {
        let parsed = CaseSearchIntent.parseConditions(from: "青岛市 民间借贷纠纷 近两年")
        XCTAssertEqual(parsed?.city, "青岛市")
        XCTAssertEqual(parsed?.cause, "民间借贷纠纷")
        XCTAssertEqual(parsed?.caseType, "03")
        XCTAssertNotNil(parsed?.dateFrom)
        XCTAssertNotNil(parsed?.dateTo)
    }

    func testExtractsRequestFromStructuredLegalResearchSentence() {
        let text = "给我从2019年1月1日到2026年1月1日山东省内的的诈骗类犯罪给我整理出10篇司法判例，各地的法院都是怎么判的，给我分析总结他们的要点。"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertNil(request?.cause)
        XCTAssertEqual(request?.dateFrom, "2019-01-01")
        XCTAssertEqual(request?.dateTo, "2026-01-01")
        XCTAssertEqual(request?.caseType, "02")
        XCTAssertEqual(request?.documentType, "01")
        XCTAssertEqual(request?.query, "诈骗")
        XCTAssertNil(WorkbenchActions.handle(text: text, store: try! Store.inMemory()))
    }

    func testFormattedReplyHasTitleListWithoutLongURLs() {
        let item = CaseSearchItem(
            id: "1",
            title: "某刑事判决书",
            court: "山东省青岛市中级人民法院",
            caseNo: "（2020）鲁02刑终1号",
            judgmentDate: "2020-01-01",
            procedure: "刑事二审",
            reason: "理由",
            url: "https://wenshu.court.gov.cn/very/long/url"
        )
        let response = CaseSearchResponse(ok: true, count: 1, items: [item], message: "ok")
        let full = response.formattedReply()
        XCTAssertTrue(full.contains("某刑事判决书"))
        XCTAssertFalse(full.contains("https://"))
        let compact = response.formattedReply(includeItems: false)
        XCTAssertFalse(compact.contains("某刑事判决书"))
        XCTAssertTrue(compact.contains("1 篇"))
    }

    func testParsesMultipleToolDirectives() {
        let raw = """
        CASE_SEARCH: {"query":"冒充 国企 高管 骗取 女性","cause":"招摇撞骗罪","province":"山东省","dateFrom":"2024-12-18","dateTo":"2026-12-18","caseType":"02","documentType":"01","limit":10}
        CASE_SEARCH: {"cause":"诈骗罪","province":"山东省","dateFrom":"2024-12-18","dateTo":"2026-12-18","caseType":"02","limit":5}
        """
        let parsed = CaseSearchTool.parseAll(from: raw)
        XCTAssertEqual(parsed?.requests.count, 2)
        XCTAssertEqual(parsed?.requests.first?.cause, "招摇撞骗罪")
        XCTAssertEqual(parsed?.requests.first?.province, "山东省")
        XCTAssertEqual(parsed?.remainder, "")
    }

    func testOrdinalFollowupStaysInSameTask() {
        let taskId = UUID().uuidString
        let topicUser = ChatMessage(
            id: taskId,
            role: "user",
            text: "基于我刚生成的今日选题继续帮我：\n**选题一** 酒店试剂\n**选题二** 尊界召回\n**选题三** 行情数据",
            threadId: "content",
            taskId: taskId
        )
        let reply = ChatMessage(
            role: "assistant",
            assistantId: "content",
            text: "三个选题放在一起比，选第一个。选题二留到厂家公告明确后再做，选题三合规压力最大。",
            threadId: "content",
            taskId: taskId
        )
        let messages = [topicUser, reply]
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "二", in: messages, assistants: []),
            taskId
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "第二个", in: messages, assistants: []),
            taskId
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "选2", in: messages, assistants: []),
            taskId
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "确认选题二", in: messages, assistants: []),
            taskId
        )
        XCTAssertEqual(
            ChatTaskResolver.resolveTaskId(for: "确认第二个选题", in: messages, assistants: []),
            taskId
        )
        XCTAssertNil(ChatTaskResolver.resolveTaskId(for: "帮我写起诉状", in: messages, assistants: []))
    }

    func testArticleFormatterClassifiesLegalDocumentBlocks() {
        let text = """
        山东省青岛市中级人民法院
        刑 事 判 决 书
        （2025）鲁02刑初12号
        公诉机关山东省青岛市人民检察院。
        本院认为，被告人行为构成招摇撞骗罪。
        审 判 长　张三
        二〇二五年三月十日
        """
        let blocks = CaseArticleFormatter.blocks(from: text)
        XCTAssertEqual(blocks.map(\.kind), [.court, .title, .caseNo, .paragraph, .paragraph, .signature, .date])
    }

    // MARK: - 自然话术多轮适配测试

    private func fixedNow() -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12)) ?? Date()
    }

    private let chatNoiseTokens = [
        "帮我", "查一下", "请问", "我想", "咨询", "麻烦", "谢谢", "当事人", "客户", "律师", "律所",
        "我们", "我这边", "类似", "相关", "有关", "案例", "判例", "纠纷的", "有没有", "怎么判",
        "如何判", "法院", "法官", "标的额", "金额", "女方", "去年", "最近", "参考", "跳槽到"
    ]

    private func assertNoChatNoise(_ query: String, file: StaticString = #filePath, line: UInt = #line) {
        for token in chatNoiseTokens {
            XCTAssertFalse(query.contains(token), "检索关键词不应包含口语/对话词「\(token)」，实际：\(query)", file: file, line: line)
        }
        XCTAssertLessThanOrEqual(query.split(separator: " ").count, 2, "对话提炼关键词最多 2 个：\(query)", file: file, line: line)
    }

    func testLongNarrativeClientStoryExtractsStructuredConditionsAndTwoKeywords() {
        let text = "我是山东的律师，手上有个案子，当事人冒充国企高管骗了女方几十万，想看看山东法院最近两年有没有类似的判例"
        let parsed = CaseSearchNaturalLanguage.parse(text, now: fixedNow(), maxKeywords: 2)
        XCTAssertTrue(parsed.isCaseSearchIntent)
        XCTAssertEqual(parsed.province, "山东省")
        XCTAssertEqual(parsed.query, "冒充 国企")
        XCTAssertNotNil(parsed.dateFrom)
        XCTAssertNotNil(parsed.dateTo)
        assertNoChatNoise(parsed.query)
    }

    func testClientStoryWithAbbreviationCauseAndNarrativeTime() {
        let text = "我有个客户，去年在青岛因为帮人转账被定为帮信罪，想找几个类似案例看看法院怎么判的"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "帮助信息网络犯罪活动罪")
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.city, "青岛市")
        XCTAssertEqual(request?.caseType, "02")
        XCTAssertNil(request?.dateFrom, "叙述中的“去年”不能误当裁判日期过滤")
        XCTAssertEqual(request?.query, "转账")
        assertNoChatNoise(request?.query ?? "")
    }

    func testOccupationalEmbezzlementProbationQuestion() {
        let text = "当事人被控职务侵占，公司在北京，金额大概两百万，有没有判缓刑的案例"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "职务侵占罪")
        XCTAssertEqual(request?.province, "北京市")
        XCTAssertEqual(request?.query, "缓刑")
        XCTAssertEqual(request?.caseType, "02")
        assertNoChatNoise(request?.query ?? "")
    }

    func testLawFirmConversationWithAmountAndCompanyDoesNotBecomeKeywords() {
        let text = "我想查一下我们律所王律师代理的买卖合同纠纷，标的额五百多万，被告是山东一家公司"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "买卖合同纠纷")
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.caseType, "03")
        XCTAssertEqual(request?.query, "")
        assertNoChatNoise(request?.query ?? "")
    }

    func testJaywalkingDrunkDrivingVerbalQuestion() {
        let text = "济南那边法院对酒后挪车怎么判的？有类似判例吗"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "危险驾驶罪")
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.city, "济南市")
        XCTAssertEqual(request?.query, "挪车")
        assertNoChatNoise(request?.query ?? "")
    }

    func testYantaiHelpLetterCrimeProbationYear() {
        let text = "我想知道烟台法院2023年处理帮信罪的时候，一般给缓刑吗"
        let parsed = CaseSearchNaturalLanguage.parse(text, now: fixedNow(), maxKeywords: 2)
        XCTAssertTrue(parsed.isCaseSearchIntent)
        XCTAssertEqual(parsed.cause, "帮助信息网络犯罪活动罪")
        XCTAssertEqual(parsed.province, "山东省")
        XCTAssertEqual(parsed.city, "烟台市")
        XCTAssertEqual(parsed.dateFrom, "2023-01-01")
        XCTAssertEqual(parsed.dateTo, "2023-12-31")
        XCTAssertEqual(parsed.query, "缓刑")
        assertNoChatNoise(parsed.query)
    }

    func testCaseNumberWithConversationalFraming() {
        let text = "帮我搜一下类似（2022）鲁02民终1234号这样的合同纠纷判决"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.caseNo, "（2022）鲁02民终1234号")
        XCTAssertEqual(request?.cause, "合同纠纷")
        XCTAssertEqual(request?.query, "")
    }

    func testShareholderTransferNarrative() {
        let text = "2020年到2023年，广东深圳，公司股东擅自把钱转走，有没有类似判例？"
        let parsed = CaseSearchNaturalLanguage.parse(text, now: fixedNow(), maxKeywords: 2)
        XCTAssertTrue(parsed.isCaseSearchIntent)
        XCTAssertEqual(parsed.province, "广东省")
        XCTAssertEqual(parsed.city, "深圳市")
        XCTAssertEqual(parsed.dateFrom, "2020-01-01")
        XCTAssertEqual(parsed.dateTo, "2023-12-31")
        XCTAssertTrue(parsed.query.contains("股东"))
        assertNoChatNoise(parsed.query)
    }

    func testDrunkDrivingClientStorySkipsNarrativeTimeAndKeepsFacts() {
        let text = "律师，我想咨询个事，我当事人去年因为醉驾被查了，检察院说可以缓刑，山东临沂这边有没有类似的案例可以参考？"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "危险驾驶罪")
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.city, "临沂市")
        XCTAssertNil(request?.dateFrom)
        XCTAssertTrue((request?.query ?? "").contains("缓刑"))
        assertNoChatNoise(request?.query ?? "")
    }

    func testSuzhouLaborDisputeWithCourtAndRelativeYears() {
        let text = "我有个劳动争议的案子，员工主张加班费和经济补偿，公司在苏州，想找找苏州中院近三年的判例"
        let parsed = CaseSearchNaturalLanguage.parse(text, now: fixedNow(), maxKeywords: 2)
        XCTAssertTrue(parsed.isCaseSearchIntent)
        XCTAssertEqual(parsed.cause, "劳动争议")
        XCTAssertEqual(parsed.province, "江苏省")
        XCTAssertEqual(parsed.city, "苏州市")
        XCTAssertEqual(parsed.courtName, "苏州市中级人民法院")
        XCTAssertEqual(parsed.courtLevel, "3")
        XCTAssertNotNil(parsed.dateFrom)
        XCTAssertEqual(parsed.query, "加班费 经济补偿")
        assertNoChatNoise(parsed.query)
    }

    func testShandongHighCourtShareholderInformationRight() {
        let text = "麻烦查查山东高院有没有关于股东知情权的判决书"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.courtName, "山东省高级人民法院")
        XCTAssertEqual(request?.courtLevel, "2")
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.cause, "股东知情权纠纷")
        XCTAssertEqual(request?.documentType, "01")
        XCTAssertEqual(request?.query, "")
        assertNoChatNoise(request?.query ?? "")
    }

    func testQingdaoPrivateLendingWithFactKeyword() {
        let text = "帮我找一下2021年青岛地区的民间借贷纠纷案件，最好是有砍头息的"
        let parsed = CaseSearchNaturalLanguage.parse(text, now: fixedNow(), maxKeywords: 2)
        XCTAssertTrue(parsed.isCaseSearchIntent)
        XCTAssertEqual(parsed.cause, "民间借贷纠纷")
        XCTAssertEqual(parsed.province, "山东省")
        XCTAssertEqual(parsed.city, "青岛市")
        XCTAssertEqual(parsed.dateFrom, "2021-01-01")
        XCTAssertEqual(parsed.dateTo, "2021-12-31")
        XCTAssertEqual(parsed.query, "砍头息")
        assertNoChatNoise(parsed.query)
    }

    func testCivilCodeArticlePlusCaseSearchStillWorks() {
        let text = "请问一下，民法典第680条关于民间借贷利息的规定，有没有案例？"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "民间借贷纠纷")
        XCTAssertEqual(request?.query, "利息")
        assertNoChatNoise(request?.query ?? "")
    }

    func testPureStatuteLookupIsNotHijackedAsCaseSearch() {
        XCTAssertNil(CaseSearchIntent.extractRequest(from: "帮我查一下刑法第266条诈骗罪的量刑标准"))
        XCTAssertNil(CaseSearchIntent.extractRequest(from: "帮我看下这个合同的违约金条款是不是太高了，能不能调整？"))
        let parsed = CaseSearchNaturalLanguage.parse("帮我查一下刑法第266条诈骗罪的量刑标准", now: fixedNow())
        XCTAssertFalse(parsed.isCaseSearchIntent)
    }

    func testNonCompeteCaseWithJobHoppingFact() {
        let text = "有没有关于竞业限制的案例，最好是员工跳槽到竞争对手的"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "竞业限制纠纷")
        XCTAssertTrue((request?.query ?? "").contains("跳槽"))
        assertNoChatNoise(request?.query ?? "")
    }

    func testLaborNarrativeWithArrears() {
        let text = "去年在杭州有个当事人问我，公司没签劳动合同还拖欠工资，这种案子法院一般怎么判？有类似判例吗"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "劳动合同纠纷")
        XCTAssertEqual(request?.province, "浙江省")
        XCTAssertEqual(request?.city, "杭州市")
        XCTAssertNil(request?.dateFrom)
        XCTAssertTrue((request?.query ?? "").contains("拖欠工资"))
        assertNoChatNoise(request?.query ?? "")
    }

    func testAnchorStreamerDisputeWithYearRange() {
        let text = "2022年1月1日到2024年6月30日，浙江杭州，网络主播跳槽被原公司起诉要求违约金，这类案子法院怎么判"
        let parsed = CaseSearchNaturalLanguage.parse(text, now: fixedNow(), maxKeywords: 2)
        XCTAssertTrue(parsed.isCaseSearchIntent)
        XCTAssertEqual(parsed.province, "浙江省")
        XCTAssertEqual(parsed.city, "杭州市")
        XCTAssertEqual(parsed.dateFrom, "2022-01-01")
        XCTAssertEqual(parsed.dateTo, "2024-06-30")
        XCTAssertTrue(parsed.query.contains("主播"))
        XCTAssertTrue(parsed.query.contains("跳槽"))
        assertNoChatNoise(parsed.query)
    }

    func testManualKeywordBoxIsNotRewritten() {
        XCTAssertNil(CaseSearchIntent.parseConditions(from: "竞业限制 劳动合同"))
        let refined = CaseSearchNaturalLanguage.refine(
            CaseSearchRequest(query: "竞业限制 劳动合同", limit: 50, keywordScope: "全文"),
            now: fixedNow()
        )
        XCTAssertEqual(refined?.query, "竞业限制 劳动合同")
        XCTAssertNil(refined?.cause)
    }

    func testSearchBoxConversationalInputGetsStructuredConditions() {
        let raw = "帮我查一下山东近两年招摇撞骗罪的案例"
        let conditions = CaseSearchIntent.parseConditions(from: raw)
        XCTAssertNotNil(conditions)
        XCTAssertEqual(conditions?.province, "山东省")
        XCTAssertEqual(conditions?.cause, "招摇撞骗罪")
        XCTAssertEqual(conditions?.query, "")
        XCTAssertNotNil(conditions?.dateFrom)
    }

    func testRefineLegacyMobileAndHubRequests() {
        let legacy = CaseSearchRequest(query: "帮我查一下山东近两年招摇撞骗罪的案例", limit: 50)
        let refined = CaseSearchNaturalLanguage.refine(legacy, now: fixedNow())
        XCTAssertEqual(refined?.cause, "招摇撞骗罪")
        XCTAssertEqual(refined?.province, "山东省")
        XCTAssertEqual(refined?.query, "")
        XCTAssertNotNil(refined?.dateFrom)
        XCTAssertNotNil(refined?.dateTo)

        let polluted = CaseSearchRequest(
            query: "帮我查一下",
            limit: 50,
            cause: "诈骗罪",
            province: "山东省",
            dateFrom: "2024年1月1日"
        )
        let cleaned = CaseSearchNaturalLanguage.refine(polluted, now: fixedNow())
        XCTAssertEqual(cleaned?.query, "")
        XCTAssertEqual(cleaned?.cause, "诈骗罪")
        XCTAssertEqual(cleaned?.province, "山东省")
        XCTAssertEqual(cleaned?.dateFrom, "2024-01-01")

        let pureNoise = CaseSearchRequest(query: "帮我查一下", limit: 50)
        XCTAssertNil(CaseSearchNaturalLanguage.refine(pureNoise, now: fixedNow()))
    }

    func testModelToolOutputSanitizesConversationAndCauseFields() {
        let raw = """
        CASE_SEARCH: {"query":"帮我查一下山东省近两年招摇撞骗罪的案例","cause":"招摇撞骗罪（冒充国企高管骗色）","province":"山东","dateFrom":"近两年","caseType":"刑事案件","documentType":"判决书","limit":10}
        CASE_SEARCH: {"query":"我是山东的律师，当事人冒充国企高管骗了女方几十万，想看看最近两年有没有类似的判例","cause":"招摇撞骗罪","province":"山东省","dateFrom":"2024-12-20","dateTo":"2026-12-20","caseType":"02","limit":10}
        CASE_SEARCH: {"query":"帮信罪 转账 跑分 银行卡","cause":"帮信罪","city":"青岛","caseType":"刑事案件","limit":10}
        """
        let parsed = CaseSearchTool.parseAll(from: raw)
        XCTAssertEqual(parsed?.requests.count, 3)
        let first = parsed?.requests[0]
        XCTAssertEqual(first?.cause, "招摇撞骗罪")
        XCTAssertEqual(first?.province, "山东省")
        XCTAssertEqual(first?.caseType, "02")
        XCTAssertEqual(first?.documentType, "01")
        XCTAssertEqual(first?.query, "冒充 国企")
        XCTAssertNotNil(first?.dateFrom)

        let second = parsed?.requests[1]
        XCTAssertEqual(second?.cause, "招摇撞骗罪")
        XCTAssertEqual(second?.query, "冒充 国企")
        XCTAssertEqual(second?.province, "山东省")
        assertNoChatNoise(second?.query ?? "")

        let third = parsed?.requests[2]
        XCTAssertEqual(third?.cause, "帮助信息网络犯罪活动罪")
        XCTAssertEqual(third?.city, "青岛市")
        XCTAssertEqual(third?.province, "山东省")
        XCTAssertEqual(third?.caseType, "02")
        XCTAssertEqual(third?.query, "转账 跑分")
        assertNoChatNoise(third?.query ?? "")
    }

    func testQuerySanitizerDropsChatAndKeepsLegalKeywords() {
        XCTAssertEqual(CaseSearchQuerySanitizer.sanitize("帮我查一下山东省近两年招摇撞骗罪的案例", cause: "招摇撞骗罪"), "")
        XCTAssertEqual(CaseSearchNaturalLanguage.sanitizeKeywordQuery("我是山东的律师，当事人冒充国企高管骗了女方几十万，想看看最近两年有没有类似的判例", maxKeywords: 2), "冒充 国企")
        XCTAssertEqual(CaseSearchQuerySanitizer.sanitize("竞业限制 劳动合同"), "竞业限制 劳动合同")
    }


    func testMoreNaturalPhrasingsRoundTwo() {
        struct Expect {
            let text: String
            let cause: String?
            let province: String?
            let city: String?
            let queryIncludes: [String]
            let queryExcludes: [String]
        }
        let cases: [Expect] = [
            Expect(
                text: "我当事人涉嫌掩饰隐瞒犯罪所得，流水有三十万，在潍坊有没有判缓刑的案例",
                cause: "掩饰、隐瞒犯罪所得、犯罪所得收益罪",
                province: "山东省",
                city: "潍坊市",
                queryIncludes: ["缓刑"],
                queryExcludes: ["流水", "三十万", "当事人"]
            ),
            Expect(
                text: "朋友被指控诈骗罪，涉案金额四十多万，人在浙江义乌，想找类似判决",
                cause: "诈骗罪",
                province: "浙江省",
                city: nil,
                queryIncludes: [],
                queryExcludes: ["朋友", "四十多万", "义乌", "金额", "判决"]
            ),
            Expect(
                text: "律师你好，我代理的一个劳动争议案件，劳动者要求违法解除劳动合同赔偿金，公司在南京，有类似案例吗",
                cause: "劳动争议",
                province: "江苏省",
                city: "南京市",
                queryIncludes: ["违法解除", "赔偿金"],
                queryExcludes: ["律师", "代理", "劳动者", "公司", "案例"]
            ),
            Expect(
                text: "被执行人转移财产，拒不执行判决，山东潍坊，有没有判拒执罪的案例",
                cause: "拒不执行判决、裁定罪",
                province: "山东省",
                city: "潍坊市",
                queryIncludes: ["转移财产"],
                queryExcludes: ["被执行人", "拒执罪", "拒执", "案例"]
            ),
            Expect(
                text: "帮我找一些关于股东知情权的案例",
                cause: "股东知情权纠纷",
                province: nil,
                city: nil,
                queryIncludes: [],
                queryExcludes: ["帮我", "一些", "案例"]
            ),
            Expect(
                text: "上海浦东新区人民法院 股权转让纠纷 2022年 判决书",
                cause: "股权转让纠纷",
                province: "上海市",
                city: nil,
                queryIncludes: [],
                queryExcludes: ["2022", "判决书", "上海"]
            ),
            Expect(
                text: "找几篇虚开增值税专用发票的判决，最好是山东的，2020年以后",
                cause: "虚开增值税专用发票罪",
                province: "山东省",
                city: nil,
                queryIncludes: [],
                queryExcludes: ["找几篇", "判决", "2020"]
            ),
            Expect(
                text: "公司欠我货款不还，有转账记录和微信聊天记录，在苏州有没有起诉公司的案例",
                cause: nil,
                province: "江苏省",
                city: "苏州市",
                queryIncludes: ["转账"],
                queryExcludes: ["货款", "聊天记录", "起诉", "公司", "案例"]
            )
        ]
        for item in cases {
            let parsed = CaseSearchNaturalLanguage.parse(item.text, now: fixedNow(), maxKeywords: 2)
            XCTAssertTrue(parsed.isCaseSearchIntent, "应识别为案例检索：\(item.text)")
            XCTAssertEqual(parsed.cause, item.cause, "案由不匹配：\(item.text) -> \(String(describing: parsed.cause))")
            if let province = item.province { XCTAssertEqual(parsed.province, province, "省份不匹配：\(item.text)") }
            else { XCTAssertNil(parsed.province, "不应猜测省份：\(item.text)") }
            if let city = item.city { XCTAssertEqual(parsed.city, city, "城市不匹配：\(item.text)") }
            else { XCTAssertNil(parsed.city, "不应猜测城市：\(item.text)") }
            for token in item.queryIncludes {
                XCTAssertTrue(parsed.query.contains(token), "关键词应包含「\(token)」：\(item.text) -> \(parsed.query)")
            }
            for token in item.queryExcludes {
                XCTAssertFalse(parsed.query.contains(token), "关键词不应包含「\(token)」：\(item.text) -> \(parsed.query)")
            }
            assertNoChatNoise(parsed.query)
        }
    }

    func testLegalQuestionWithMultipleCrimesIsNotHijacked() {
        XCTAssertNil(CaseSearchIntent.extractRequest(from: "帮信罪和掩饰隐瞒犯罪所得罪的区别是什么"))
        let parsed = CaseSearchNaturalLanguage.parse("帮信罪和掩饰隐瞒犯罪所得罪的区别是什么", now: fixedNow())
        XCTAssertFalse(parsed.isCaseSearchIntent)
    }

    func testCourtFullNameAndYearRangeForSpecialInvoiceCase() {
        let request = CaseSearchIntent.extractRequest(from: "找几篇虚开增值税专用发票的判决，最好是山东的，2020年以后")
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.cause, "虚开增值税专用发票罪")
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.dateFrom, "2020-01-01")
        XCTAssertNotNil(request?.dateTo)
    }


    func testRelaxHelpersActuallyClearFields() {
        let request = CaseSearchRequest(
            query: "冒充 国企", limit: 5, cause: "招摇撞骗罪", province: "山东省",
            caseType: "02", dateFrom: "2024-01-01", dateTo: "2026-12-20"
        )
        let noQuery = request.removingQuery()
        XCTAssertEqual(noQuery?.query, "")
        XCTAssertEqual(noQuery?.cause, "招摇撞骗罪")
        let noDate = request.removingDates()
        XCTAssertNil(noDate?.dateFrom)
        XCTAssertNil(noDate?.dateTo)
        XCTAssertEqual(noDate?.query, "冒充 国企")
        let noRegion = request.removingRegion()
        XCTAssertNil(noRegion?.province)
        XCTAssertNil(noRegion?.city)
        XCTAssertNil(noRegion?.courtName)
        XCTAssertEqual(noRegion?.cause, "招摇撞骗罪")
        XCTAssertEqual(noRegion?.dateFrom, "2024-01-01")
    }


    // MARK: - 律师代理/公司主体检索与地域误判

    func testCompanyAndLawFirmNamesDoNotBecomeRegionFilters() {
        let first = "我想让你给我查一下青岛泰基置业有限公司历年涉及到的诉讼，在裁判文书网上记录的情况。"
        let firstParsed = CaseSearchNaturalLanguage.parse(first, now: fixedNow(), maxKeywords: 2)
        XCTAssertTrue(firstParsed.isCaseSearchIntent)
        XCTAssertEqual(firstParsed.party, "青岛泰基置业有限公司")
        XCTAssertNil(firstParsed.city, "公司名中的“青岛”不能变成城市限制")
        XCTAssertNil(firstParsed.province)
        XCTAssertEqual(firstParsed.query, "泰基置业")

        let second = "我想再让你查一下，山东天颐临律师事务所的郑振律师，他代理青岛泰基置业有限公司案件的情况。"
        let secondParsed = CaseSearchNaturalLanguage.parse(second, now: fixedNow(), maxKeywords: 2)
        XCTAssertTrue(secondParsed.isCaseSearchIntent)
        XCTAssertEqual(secondParsed.lawFirm, "山东天颐临律师事务所")
        XCTAssertEqual(secondParsed.lawyer, "郑振")
        XCTAssertEqual(secondParsed.party, "青岛泰基置业有限公司")
        XCTAssertNil(secondParsed.city)
        XCTAssertNil(secondParsed.province)
        XCTAssertEqual(secondParsed.query, "泰基置业")
    }

    func testEntityFieldsFromDirectAndRefinedRequests() {
        let second = "我想再让你查一下，山东天颐临律师事务所的郑振律师，他代理青岛泰基置业有限公司案件的情况。"
        let direct = CaseSearchIntent.extractRequest(from: second)
        XCTAssertEqual(direct?.lawFirm, "山东天颐临律师事务所")
        XCTAssertEqual(direct?.lawyer, "郑振")
        XCTAssertEqual(direct?.party, "青岛泰基置业有限公司")
        XCTAssertNil(direct?.city)
        XCTAssertNil(direct?.province)

        let legacy = CaseSearchRequest(query: second, limit: 50)
        let refined = CaseSearchNaturalLanguage.refine(legacy, now: fixedNow())
        XCTAssertEqual(refined?.lawFirm, "山东天颐临律师事务所")
        XCTAssertEqual(refined?.lawyer, "郑振")
        XCTAssertEqual(refined?.party, "青岛泰基置业有限公司")
        XCTAssertNil(refined?.city)
        XCTAssertNil(refined?.province)
        XCTAssertEqual(refined?.query, "泰基置业")
    }

    func testModelToolEntitySearchDropsStaleContextCity() {
        let raw = """
        CASE_SEARCH: {"query":"郑振律师 青岛泰基置业有限公司 案件情况","province":"山东省","city":"青岛市","limit":10}
        """
        let parsed = CaseSearchTool.parseAll(from: raw)
        let req = parsed?.requests.first
        XCTAssertNotNil(req)
        XCTAssertEqual(req?.party, "青岛泰基置业有限公司")
        XCTAssertEqual(req?.lawyer, "郑振")
        XCTAssertNil(req?.city, "模型沿用上一轮或机构名里的青岛市必须清掉")
        XCTAssertNil(req?.province)
        XCTAssertEqual(req?.party, "青岛泰基置业有限公司")
        XCTAssertEqual(req?.query, "泰基置业")
    }

    func testExplicitCourtWithEntityIsPreserved() {
        let text = "查一下郑振律师在青岛中院代理青岛泰基置业有限公司的案件"
        let request = CaseSearchIntent.extractRequest(from: text)
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.lawyer, "郑振")
        XCTAssertEqual(request?.party, "青岛泰基置业有限公司")
        XCTAssertEqual(request?.courtName, "青岛市中级人民法院")
        XCTAssertEqual(request?.city, "青岛市")
        XCTAssertEqual(request?.province, "山东省")
    }

    func testLawyerConsultWithLawyerWordDoesNotEraseRegion() {
        let request = CaseSearchIntent.extractRequest(from: "山东的律师帮我查一下买卖合同纠纷")
        XCTAssertNotNil(request)
        XCTAssertEqual(request?.province, "山东省")
        XCTAssertEqual(request?.cause, "买卖合同纠纷")
        XCTAssertNil(request?.lawyer)
    }

}
