import Foundation

public enum SeedData {
    public static func apply(to store: Store) throws {
        try seedAssistants(store)
        try seedContacts(store)
        try seedDocuments(store)
        try seedRecipes(store)
        try seedApprovals(store)
        try seedMessages(store)
        try seedEvents(store)
    }

    private static func seedAssistants(_ store: Store) throws {
        let assistants: [Assistant] = [
            Assistant(id: "chief", roleKey: "chief", name: "小律", symbol: "sparkles",
                      tagline: "接指令 · 分派 · 汇总", sortOrder: 0,
                      currentTask: "整理今日待办", nextTask: "等待你的下一步指令"),
            Assistant(id: "content", roleKey: "content", name: "小媒", symbol: "megaphone.fill",
                      tagline: "选题 · 文案 · 成片 · 发布", sortOrder: 1,
                      currentTask: "监控昨日视频数据", nextTask: "08:00 选题确认"),
            Assistant(id: "client", roleKey: "client", name: "小客", symbol: "person.2.fill",
                      tagline: "名片 · 线索 · 跟进 · 交付", sortOrder: 2,
                      currentTask: "跟进张伟的仲裁材料", nextTask: "10:00 提醒李娜"),
            Assistant(id: "document", roleKey: "document", name: "小文", symbol: "doc.text.fill",
                      tagline: "风格 · 配方 · 出稿 · 校验", sortOrder: 3,
                      currentTask: "为张伟准备律师函", nextTask: "等待你确认发送"),
            Assistant(id: "schedule", roleKey: "schedule", name: "小程", symbol: "calendar",
                      tagline: "预约 · 提醒 · 晨报", sortOrder: 4,
                      currentTask: "检查今日日程冲突", nextTask: "16:30 提醒选题会"),
            Assistant(id: "intel", roleKey: "intel", name: "小讯", symbol: "antenna.radiowaves.left.and.right",
                      tagline: "新规 · 案例 · 行业热度", sortOrder: 5,
                      currentTask: "抓取今日法规动态", nextTask: "12:30 推送快讯")
        ]
        for assistant in assistants {
            try store.db.run("""
            INSERT INTO assistants (
                id, role_key, name, symbol, tagline, trust_level, enabled, sort_order,
                current_task, next_task, auto_days, auto_start, auto_end, auto_cadence
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [
                assistant.id, assistant.roleKey, assistant.name, assistant.symbol,
                assistant.tagline, assistant.trustLevel.rawValue, assistant.enabled, assistant.sortOrder,
                assistant.currentTask, assistant.nextTask,
                assistant.autoDays, assistant.autoStart, assistant.autoEnd, assistant.autoCadence
            ])
        }
    }

    private static func seedContacts(_ store: Store) throws {
        let contacts: [Contact] = [
            Contact(name: "张伟", company: "杭州某科技有限公司", phone: "138-0000-1234",
                    wechat: "zhangwei_law", email: "zhangwei@example.com",
                    type: "企业客户", tags: "劳动纠纷,仲裁,重点客户",
                    source: "电子名片扫码", note: "员工调岗降薪争议，已收材料。"),
            Contact(name: "李娜", company: "", phone: "139-0000-5678",
                    wechat: "lina_2024", email: "",
                    type: "个人客户", tags: "婚姻家事,咨询",
                    source: "抖音内容", note: "咨询离婚财产分割，待预约面谈。"),
            Contact(name: "陈建国", company: "陈氏餐饮管理有限公司", phone: "137-0000-9012",
                    wechat: "", email: "chen@example.com",
                    type: "企业客户", tags: "合同纠纷,餐饮,年度顾问",
                    source: "转介绍", note: "门店租赁合同审查，年度顾问客户。")
        ]
        for contact in contacts {
            try store.addContact(contact)
        }
    }

    private static func seedDocuments(_ store: Store) throws {
        let documents: [KnowledgeDocument] = [
            KnowledgeDocument(
                title: "律师函（催收）范本",
                type: "律师函",
                body: """
                律师函

                致：某某公司

                本所接受委托人的委托，就贵司拖欠货款事宜，现郑重函告如下：

                一、基本事实
                二、法律意见
                三、函告要求

                请贵司于收到本函之日起十五日内履行付款义务。
                """,
                tags: "催收,合同,律师函"
            ),
            KnowledgeDocument(
                title: "劳动合同审查意见（示例）",
                type: "合同审查",
                body: """
                一、合同主体
                二、试用期与劳动合同期限
                三、工作时间与加班
                四、解除与终止
                五、风险提示
                """,
                tags: "劳动,合同审查,企业"
            )
        ]
        for document in documents {
            try store.addDocument(document)
        }
    }

    private static func seedRecipes(_ store: Store) throws {
        let letter = Recipe(
            name: "律师函 · 催收",
            scenario: "催收",
            prompt: """
            你是一名执业十年以上的中国律师。请以委托人代理律师的身份起草一封催收律师函。
            要求：结论先行；称谓规范；事实与法律意见分层；引用法律时使用全称并注明条款；
            结尾提出明确履行期限与后续措施；保留必要风险提示。不得虚构法条，不得承诺办案结果。
            """,
            variables: [
                RecipeVariable(key: "client", label: "委托人", placeholder: "杭州某科技有限公司"),
                RecipeVariable(key: "counterparty", label: "相对方", placeholder: "某某贸易有限公司"),
                RecipeVariable(key: "facts", label: "基本事实", placeholder: "2026 年 3 月起供货，尚欠货款……", multiline: true),
                RecipeVariable(key: "amount", label: "金额（元）", placeholder: "120000"),
                RecipeVariable(key: "deadline", label: "履行期限", placeholder: "15 日")
            ],
            checklist: ["当事人信息完整", "金额与事实一致", "法条引用格式正确", "含履行期限", "含风险提示"]
        )

        let review = Recipe(
            name: "合同审查意见",
            scenario: "合同审查",
            prompt: """
            你是一名中国商事律师。请对给定合同出具审查意见。
            结构：一、合同主体与效力；二、核心条款风险；三、修改建议；四、谈判要点。
            每条风险须给出条款位置、风险等级（高/中/低）与具体改法。不得虚构法律依据。
            """,
            variables: [
                RecipeVariable(key: "contract", label: "合同名称", placeholder: "房屋租赁合同"),
                RecipeVariable(key: "party", label: "委托方", placeholder: "陈氏餐饮管理有限公司"),
                RecipeVariable(key: "focus", label: "重点关注", placeholder: "租金调整、提前解约、押金退还", multiline: true)
            ],
            checklist: ["风险分级", "逐条给出改法", "标注条款位置", "无虚构法条"]
        )

        let opinion = Recipe(
            name: "法律意见书 · 劳动用工",
            scenario: "法律意见",
            prompt: """
            你是一名劳动法方向的中国律师。请就给定问题出具法律意见书。
            结构：一、问题；二、事实；三、法律分析；四、结论与建议。
            结论必须区分「确定」「存在争议」「需进一步核实」三种情形。
            """,
            variables: [
                RecipeVariable(key: "question", label: "咨询问题", placeholder: "公司单方调岗降薪是否合法", multiline: true),
                RecipeVariable(key: "facts", label: "事实背景", placeholder: "员工入职两年，合同约定岗位为……", multiline: true)
            ],
            checklist: ["区分确定性结论", "引用劳动合同法", "给出操作建议", "含风险提示"]
        )

        for recipe in [letter, review, opinion] {
            try store.addRecipe(recipe)
        }
    }

    private static func seedApprovals(_ store: Store) throws {
        let approvals: [Approval] = [
            Approval(title: "发送邮件：劳动仲裁材料",
                     detail: "收件人 张伟 · 附件 2 份 · 使用「律师函 · 催收」配方生成",
                     kind: "email"),
            Approval(title: "发布今日视频：调岗降薪，员工能拒绝吗",
                     detail: "图文 + TTS 成片 · 已通过合规检查 · 建议 12:30 发布",
                     kind: "publish"),
            Approval(title: "客户跟进：李娜 3 天未回复",
                     detail: "建议发送一条面谈邀约，附预约链接",
                     kind: "message")
        ]
        for approval in approvals {
            try store.addApproval(approval)
        }
    }

    public static func seedEvents(_ store: Store) throws {
        let existing = try store.db.scalar("SELECT COUNT(*) FROM events")
        guard existing == 0 else { return }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        func at(_ hour: Int, _ minute: Int, dayOffset: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: dayOffset, to: today) ?? today
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }

        let events: [WorkEvent] = [
            WorkEvent(title: "客户面谈 · 张伟", detail: "劳动仲裁材料与诉求确认", kind: "client",
                      assistantId: "client", start: at(9, 30), end: at(10, 30)),
            WorkEvent(title: "内容选题确认", detail: "3 个候选，选 1 个进入文案", kind: "content",
                      assistantId: "content", start: at(10, 0), end: at(10, 30)),
            WorkEvent(title: "律师函出稿 · 张伟", detail: "按「律师函 · 催收」配方生成", kind: "document",
                      assistantId: "document", start: at(11, 0), end: at(12, 0)),
            WorkEvent(title: "合同审查 · 陈氏餐饮", detail: "租赁合同，重点关注解约与押金", kind: "document",
                      assistantId: "document", start: at(14, 0), end: at(16, 0)),
            WorkEvent(title: "视频审片", detail: "调岗降薪主题，确认后 12:30 发布", kind: "content",
                      assistantId: "content", start: at(16, 30), end: at(17, 0)),
            WorkEvent(title: "日终总结", detail: "未完成事项顺延与明日预排", kind: "schedule",
                      assistantId: "schedule", start: at(18, 30), end: at(19, 0)),
            WorkEvent(title: "李娜面谈", detail: "离婚财产分割咨询", kind: "client",
                      assistantId: "client", start: at(10, 0, dayOffset: 1), end: at(11, 0, dayOffset: 1)),
            WorkEvent(title: "仲裁开庭准备", detail: "证据清单与代理意见复核", kind: "client",
                      assistantId: "client", start: at(14, 0, dayOffset: 2), end: at(16, 0, dayOffset: 2)),
            WorkEvent(title: "法规更新检索", detail: "劳动争议司法解释跟踪", kind: "intel",
                      assistantId: "intel", start: at(8, 0, dayOffset: 3), end: at(8, 30, dayOffset: 3))
        ]

        for event in events {
            try store.addEvent(event)
        }
    }

    private static func seedMessages(_ store: Store) throws {
        let welcome = ChatMessage(
            role: "assistant",
            assistantId: "chief",
            text: """
            早上好。我是小律，你的总控助理。

            今天有 3 件事等你确认：劳动仲裁材料发送、今日视频发布、李娜的跟进消息。
            你可以直接告诉我：「把张总的材料发过去」「今天讲调岗降薪」「约李娜周四面谈」。

            涉及发送、发布、交付的动作，我都会先给你预览，确认后才执行。
            """
        )
        try store.appendMessage(welcome)
    }
}
