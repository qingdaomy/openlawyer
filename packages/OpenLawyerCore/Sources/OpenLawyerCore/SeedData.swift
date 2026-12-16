import Foundation

public enum SeedData {
    public static func apply(to store: Store) throws {
        // 首次安装只写入助理角色和内置交付配方；客户、日程、事项、消息全部由律师真实使用产生。
        try seedAssistants(store)
        try seedRecipes(store)
    }

    private static func seedAssistants(_ store: Store) throws {
        let assistants: [Assistant] = [
            Assistant(id: "chief", roleKey: "chief", name: "小律", symbol: "sparkles",
                      tagline: "接指令 · 分派 · 汇总", sortOrder: 0,
                      currentTask: "", nextTask: ""),
            Assistant(id: "content", roleKey: "content", name: "小媒", symbol: "megaphone.fill",
                      tagline: "选题 · 文案 · 成片 · 发布", sortOrder: 1,
                      currentTask: "", nextTask: ""),
            Assistant(id: "client", roleKey: "client", name: "小客", symbol: "person.2.fill",
                      tagline: "名片 · 线索 · 跟进 · 交付", sortOrder: 2,
                      currentTask: "", nextTask: ""),
            Assistant(id: "document", roleKey: "document", name: "小文", symbol: "doc.text.fill",
                      tagline: "风格 · 配方 · 出稿 · 校验", sortOrder: 3,
                      currentTask: "", nextTask: ""),
            Assistant(id: "schedule", roleKey: "schedule", name: "小程", symbol: "calendar",
                      tagline: "预约 · 排期 · 期限", sortOrder: 4,
                      currentTask: "", nextTask: ""),
            Assistant(id: "intel", roleKey: "intel", name: "小讯", symbol: "antenna.radiowaves.left.and.right",
                      tagline: "新规 · 案例 · 行业热度", sortOrder: 5,
                      currentTask: "", nextTask: "")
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
                RecipeVariable(key: "party", label: "委托方", placeholder: "某某餐饮管理有限公司"),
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


}
