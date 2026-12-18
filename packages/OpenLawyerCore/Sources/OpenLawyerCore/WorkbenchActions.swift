import Foundation

public struct WorkbenchOutcome: Sendable {
    public let assistantId: String
    public let reply: String

    public init(assistantId: String, reply: String) {
        self.assistantId = assistantId
        self.reply = reply
    }
}

/// 把对话里的高频结构化指令直接落到 SQLite，Mac 本地对话与 Hub 远程消息共用同一套执行逻辑。
public enum WorkbenchActions {
    public static func handle(
        text: String,
        store: Store,
        defaultContactId: String? = nil
    ) -> WorkbenchOutcome? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }

        if let outcome = handleAddClient(raw, store: store) { return outcome }
        if let outcome = handleUpdateContact(raw, store: store) { return outcome }
        if let outcome = handleFollowupCycle(raw, store: store) { return outcome }
        if let outcome = handleRecordContact(raw, store: store, defaultContactId: defaultContactId) { return outcome }
        if let outcome = handleAddMatter(raw, store: store, defaultContactId: defaultContactId) { return outcome }
        if let outcome = handleSchedule(raw, store: store, defaultContactId: defaultContactId) { return outcome }
        return nil
    }

    // MARK: - Client

    private static func handleAddClient(_ text: String, store: Store) -> WorkbenchOutcome? {
        let triggers = ["新增客户", "添加客户", "新建客户", "录入客户", "加客户", "加个客户", "加一个客户", "新建一个客户", "添加一个客户"]
        guard let trigger = triggers.first(where: { text.contains($0) }) else { return nil }
        guard let range = text.range(of: trigger) else { return nil }
        let rest = String(text[range.upperBound...])
            .trimmingCharacters(in: CharacterSet(charactersIn: " ：:，,。；;\n"))
        guard !rest.isEmpty else { return nil }

        let parts = rest
            .split(whereSeparator: { "，,。；;、\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard var name = parts.first else { return nil }
        name = name.replacingOccurrences(of: "^客户", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= 24 else { return nil }
        // “新增客户，姓名张伟…”这类没有直接写名字的情况交给模型追问。
        if ["一个", "一位", "一下", "信息"].contains(name) { return nil }

        var company = ""
        var tags = ""
        for part in parts.dropFirst() {
            if part.contains("维护") || part.contains("每") && part.contains("天") { continue }
            if company.isEmpty,
               part.contains("公司") || part.contains("企业") || part.contains("工作室")
                || part.contains("中心") || part.contains("律所") || part.contains("银行") {
                company = part
            } else if tags.isEmpty, !part.contains("客户"), !part.contains("录入") {
                tags = part
            }
        }

        let cycle = extractDays(from: text) ?? defaultCycle(for: text)
        let stage: String
        if text.contains("在办") || text.contains("案件") || text.contains("委托") {
            stage = "在办"
        } else if text.contains("长期维护") || text.contains("顾问") {
            stage = "长期维护"
        } else if text.contains("在谈") || text.contains("意向") {
            stage = "在谈"
        } else {
            stage = "潜在客户"
        }
        let type = (text.contains("企业") || text.contains("公司") || text.contains("顾问")) ? "企业客户" : "个人客户"
        let now = Date()
        let contact = Contact(
            name: name,
            company: company,
            type: type,
            tags: tags,
            source: "对话录入",
            note: "",
            createdAt: now,
            stage: stage,
            followupCycleDays: cycle,
            lastContactAt: nil,
            nextFollowupAt: Calendar.current.date(byAdding: .day, value: cycle, to: now),
            updatedAt: now
        )
        do {
            try store.addContact(contact)
            let next = contact.nextFollowupAt.map(shortDate) ?? "—"
            return WorkbenchOutcome(
                assistantId: "client",
                reply: "已新建客户「\(name)」\(company.isEmpty ? "" : " · \(company)")。客户阶段：\(stage)；维护周期每 \(cycle) 天，下次维护 \(next)。"
            )
        } catch {
            return nil
        }
    }


    private static func handleUpdateContact(_ text: String, store: Store) -> WorkbenchOutcome? {
        let contacts = (try? store.contacts()) ?? []
        guard let contact = matchContact(in: text, contacts: contacts) else { return nil }
        var updated = contact
        var changes: [String] = []

        if text.contains("电话") || text.contains("手机") {
            if let phone = firstMatch(in: text, pattern: "1[3-9]\\d{9}") {
                updated.phone = phone
                changes.append("电话")
            }
        }
        if text.contains("邮箱") || text.contains("邮件") {
            if let email = firstMatch(in: text, pattern: "[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}") {
                updated.email = email
                changes.append("邮箱")
            }
        }
        if text.contains("微信") {
            if let wechat = firstMatch(
                in: text,
                pattern: "(?:微信号?|wechat)\\s*(?:是|为|改成|改为|更新为|记一下|记成)?\\s*([A-Za-z][A-Za-z0-9_-]{3,29})",
                group: 1
            ) {
                updated.wechat = wechat
                changes.append("微信")
            }
        }
        guard !changes.isEmpty else { return nil }
        updated.updatedAt = Date()
        do {
            try store.updateContact(updated)
            try? store.addActivity(ClientActivity(
                contactId: updated.id,
                kind: "note",
                title: "更新客户资料",
                detail: "更新了\(changes.joined(separator: "、"))"
            ))
            return WorkbenchOutcome(
                assistantId: "client",
                reply: "已更新「\(updated.name)」的\(changes.joined(separator: "、"))。"
            )
        } catch {
            return nil
        }
    }

    private static func firstMatch(in text: String, pattern: String, group: Int = 0) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > group else { return nil }
        let range = match.range(at: group)
        guard range.location != NSNotFound else { return nil }
        let value = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func defaultCycle(for text: String) -> Int {
        if text.contains("顾问") || text.contains("长期") { return 30 }
        if text.contains("在办") || text.contains("案件") { return 7 }
        if text.contains("潜在") || text.contains("线索") { return 3 }
        return 30
    }

    private static func extractDays(from text: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: "(?:每\\s*)?(\\d{1,3})\\s*天") else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        let value = Int(ns.substring(with: match.range(at: 1))) ?? 0
        return value > 0 ? value : nil
    }

    private static func handleFollowupCycle(_ text: String, store: Store) -> WorkbenchOutcome? {
        let asksCycle = text.contains("维护周期") || text.contains("联系周期")
            || text.contains("回访周期")
            || (text.contains("维护") && text.contains("每") && text.contains("天"))
        guard asksCycle, let days = extractDays(from: text) else { return nil }

        let contacts = (try? store.contacts()) ?? []
        if text.contains("所有客户") || text.contains("全部客户") {
            guard !contacts.isEmpty else { return nil }
            var count = 0
            for var contact in contacts {
                contact.followupCycleDays = days
                let base = contact.lastContactAt ?? contact.createdAt
                contact.nextFollowupAt = Calendar.current.date(byAdding: .day, value: days, to: base)
                try? store.updateContact(contact)
                count += 1
            }
            return WorkbenchOutcome(
                assistantId: "client",
                reply: "已将 \(count) 位客户的维护周期统一设为每 \(days) 天，并重新计算下次维护日期。"
            )
        }

        guard let contact = matchContact(in: text, contacts: contacts) else { return nil }
        var updated = contact
        updated.followupCycleDays = days
        let base = updated.lastContactAt ?? updated.createdAt
        updated.nextFollowupAt = Calendar.current.date(byAdding: .day, value: days, to: base)
        do {
            try store.updateContact(updated)
            try? store.addActivity(ClientActivity(
                contactId: contact.id,
                kind: "note",
                title: "调整维护周期",
                detail: "每 \(days) 天维护一次"
            ))
            let next = updated.nextFollowupAt.map(shortDate) ?? "—"
            return WorkbenchOutcome(
                assistantId: "client",
                reply: "已把「\(contact.name)」的维护周期设为每 \(days) 天，下次维护 \(next)。"
            )
        } catch {
            return nil
        }
    }

    private static func handleRecordContact(
        _ text: String,
        store: Store,
        defaultContactId: String?
    ) -> WorkbenchOutcome? {
        let triggers = ["记录联系", "记录一次联系", "已联系", "联系了", "回访了", "跟进完成", "记录回访"]
        guard triggers.contains(where: { text.contains($0) }) else { return nil }
        let contacts = (try? store.contacts()) ?? []
        var contact = matchContact(in: text, contacts: contacts)
        if contact == nil, let defaultContactId {
            contact = contacts.first { $0.id == defaultContactId }
        }
        guard let contact else { return nil }
        var note = ""
        if let colon = text.firstIndex(where: { $0 == "：" || $0 == ":" }) {
            note = String(text[text.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        do {
            guard let updated = try store.recordContact(contactId: contact.id, note: note) else { return nil }
            let next = updated.nextFollowupAt.map(shortDate) ?? "—"
            return WorkbenchOutcome(
                assistantId: "client",
                reply: "已记录与「\(contact.name)」的联系\(note.isEmpty ? "" : "：\(note)")。下次维护 \(next)，周期每 \(updated.followupCycleDays) 天。"
            )
        } catch {
            return nil
        }
    }

    // MARK: - Matter

    private static func handleAddMatter(
        _ text: String,
        store: Store,
        defaultContactId: String?
    ) -> WorkbenchOutcome? {
        let triggers = ["新增事项", "新建事项", "添加事项", "新建案件", "新增案件", "建立事项", "立一个案件", "新建一个事项"]
        guard let trigger = triggers.first(where: { text.contains($0) }) else { return nil }
        guard let range = text.range(of: trigger) else { return nil }
        let contacts = (try? store.contacts()) ?? []
        var contact = matchContact(in: text, contacts: contacts)
        if contact == nil, let defaultContactId {
            contact = contacts.first { $0.id == defaultContactId }
        }
        guard let contact else { return nil }

        var title = String(text[range.upperBound...])
            .trimmingCharacters(in: CharacterSet(charactersIn: " ：:，,。；;\n"))
        // 去掉“给张伟”“为张伟”等前缀
        let cleaned = title
            .replacingOccurrences(of: "^(给|为|帮)?\(NSRegularExpression.escapedPattern(for: contact.name))[的]?", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        if !cleaned.isEmpty { title = cleaned }
        guard !title.isEmpty else { return nil }

        let category: String
        if text.contains("劳动") || title.contains("劳动") { category = "劳动争议" }
        else if text.contains("合同") || title.contains("合同") { category = "合同纠纷" }
        else if text.contains("婚姻") || text.contains("离婚") || title.contains("离婚") { category = "婚姻家事" }
        else if text.contains("刑事") || title.contains("辩护") { category = "刑事辩护" }
        else if text.contains("公司") || text.contains("股权") || title.contains("顾问") { category = "公司法务" }
        else if text.contains("侵权") || title.contains("赔偿") { category = "侵权" }
        else { category = "其他" }

        let now = Date()
        let matter = Matter(
            contactId: contact.id,
            title: title,
            category: category,
            stage: "在办",
            status: "active",
            createdAt: now,
            updatedAt: now
        )
        do {
            try store.addMatter(matter)
            return WorkbenchOutcome(
                assistantId: "client",
                reply: "已为「\(contact.name)」建立事项「\(title)」（\(category) · 在办）。可以在客户页查看并补充期限、案号。"
            )
        } catch {
            return nil
        }
    }

    // MARK: - Calendar

    private static func handleSchedule(
        _ text: String,
        store: Store,
        defaultContactId: String?
    ) -> WorkbenchOutcome? {
        // 判例/案例检索类请求即使提到“法院”“年份”，也不能误记为日程。
        let researchMarkers = ["判例", "裁判文书", "类案", "案例检索", "检索案例", "司法判例"]
        if researchMarkers.contains(where: { text.contains($0) }) { return nil }
        let date = parseDate(from: text)
        let time = parseTime(from: text)
        let scheduleKeywords = ["日程", "安排", "预约", "面谈", "开会", "会议", "开庭", "约见", "见面", "会见", "谈一下", "沟通一下", "提醒我", "提醒", "记一下", "别忘", "法院", "检察院", "仲裁", "提交", "立案", "取证", "签字", "签合同", "调解", "谈判", "拜访", "出差", "材料"]
        guard date != nil || time != nil else { return nil }
        guard scheduleKeywords.contains(where: { text.contains($0) }) else { return nil }
        // 问题句不作为日程写入
        if text.hasSuffix("？") || text.hasSuffix("?") { return nil }

        let calendar = Calendar.current
        let now = Date()
        let targetDay: Date
        if let date {
            targetDay = date
        } else {
            targetDay = calendar.startOfDay(for: now)
        }
        var components = calendar.dateComponents([.year, .month, .day], from: targetDay)
        let hour = time?.hour ?? 9
        let minute = time?.minute ?? 0
        components.hour = hour
        components.minute = minute
        components.second = 0
        guard var start = calendar.date(from: components) else { return nil }
        // 只给时间且时间已过，自动顺延到明天
        if date == nil, time != nil, start <= now {
            start = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        }
        let end = calendar.date(byAdding: .minute, value: 60, to: start) ?? start.addingTimeInterval(3600)

        let contacts = (try? store.contacts()) ?? []
        var contact = matchContact(in: text, contacts: contacts)
        if contact == nil, let defaultContactId {
            contact = contacts.first { $0.id == defaultContactId }
        }

        let kind: String
        if text.contains("面谈") || text.contains("客户") || text.contains("当事人")
            || text.contains("开庭") || text.contains("会议") || text.contains("会见") {
            kind = "client"
        } else if text.contains("举证") || text.contains("上诉") || text.contains("答辩")
                    || text.contains("合同") || text.contains("期限") || text.contains("提交") {
            kind = "document"
        } else {
            kind = "schedule"
        }

        let title = deriveTitle(from: text, contacts: contacts)
        let detail = contact.map { "关联客户：\($0.name)" } ?? ""

        let event = WorkEvent(
            title: title,
            detail: detail,
            kind: kind,
            assistantId: "schedule",
            start: start,
            end: end,
            contactId: contact?.id ?? "",
            matterId: "",
            status: "scheduled",
            location: "",
            source: "ai"
        )
        do {
            try store.addEvent(event)
            if let contact {
                try? store.addActivity(ClientActivity(
                    contactId: contact.id,
                    kind: kind == "client" ? "meeting" : "note",
                    title: "安排日程 · \(title)",
                    detail: "\(shortDate(start)) \(timeString(start))–\(timeString(end))",
                    createdAt: Date()
                ))
            }
            let clientSuffix = contact.map { "（\($0.name)）" } ?? ""
            let timeNote = time == nil ? "（未说具体时间，先记 09:00）" : ""
            return WorkbenchOutcome(
                assistantId: "schedule",
                reply: "已加入日历：\(shortDate(start)) \(timeString(start))–\(timeString(end))「\(title)」\(clientSuffix)\(timeNote)。"
            )
        } catch {
            return nil
        }
    }

    private static func parseDate(from text: String) -> Date? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        if text.contains("大后天") { return calendar.date(byAdding: .day, value: 3, to: today) }
        if text.contains("后天") { return calendar.date(byAdding: .day, value: 2, to: today) }
        if text.contains("明天") || text.contains("明日") {
            return calendar.date(byAdding: .day, value: 1, to: today)
        }
        if text.contains("今天") || text.contains("今日") { return today }

        if let regex = try? NSRegularExpression(pattern: "(?:(\\d{4})\\s*年\\s*)?(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*[日号]") {
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                var comps = calendar.dateComponents([.year], from: Date())
                if match.range(at: 1).location != NSNotFound,
                   let year = Int(ns.substring(with: match.range(at: 1))) {
                    comps.year = year
                }
                comps.month = Int(ns.substring(with: match.range(at: 2)))
                comps.day = Int(ns.substring(with: match.range(at: 3)))
                if let date = calendar.date(from: comps) {
                    let start = calendar.startOfDay(for: date)
                    if match.range(at: 1).location == NSNotFound, start < today {
                        return calendar.date(byAdding: .year, value: 1, to: start)
                    }
                    return start
                }
            }
        }

        let weekdayMap: [(String, Int)] = [
            ("周一", 2), ("星期一", 2), ("周一", 2), ("周二", 3), ("星期二", 3),
            ("周三", 4), ("星期三", 4), ("周四", 5), ("星期四", 5),
            ("周五", 6), ("星期五", 6), ("周六", 7), ("星期六", 7),
            ("周日", 1), ("星期日", 1), ("周天", 1), ("星期天", 1)
        ]
        for (token, target) in weekdayMap where text.contains(token) {
            let current = calendar.component(.weekday, from: today)
            var diff = (target - current + 7) % 7
            if diff == 0 { diff = 7 }
            return calendar.date(byAdding: .day, value: diff, to: today)
        }
        return nil
    }

    private static func parseTime(from text: String) -> (hour: Int, minute: Int)? {
        let periodPattern = "(上午|早上|早晨|中午|下午|傍晚|晚上|夜里)?\\s*"
        // 10:30 / 10：30
        if let regex = try? NSRegularExpression(pattern: periodPattern + "(\\d{1,2})\\s*[:：]\\s*(\\d{2})") {
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
               let rawHour = Int(ns.substring(with: match.range(at: 2))),
               let minute = Int(ns.substring(with: match.range(at: 3))) {
                let period = match.range(at: 1).location == NSNotFound ? "" : ns.substring(with: match.range(at: 1))
                return (adjustHour(rawHour, period: period), minute)
            }
        }
        // 10点 / 10点半 / 10点30
        if let regex = try? NSRegularExpression(pattern: periodPattern + "(\\d{1,2})\\s*点\\s*(半|\\d{1,2})?\\s*分?") {
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
               let rawHour = Int(ns.substring(with: match.range(at: 2))) {
                let period = match.range(at: 1).location == NSNotFound ? "" : ns.substring(with: match.range(at: 1))
                var minute = 0
                if match.range(at: 3).location != NSNotFound {
                    let token = ns.substring(with: match.range(at: 3))
                    minute = token == "半" ? 30 : (Int(token) ?? 0)
                }
                return (adjustHour(rawHour, period: period), minute)
            }
        }
        // 十点 / 下午三点半 / 上午十一点
        if let regex = try? NSRegularExpression(pattern: periodPattern + "([一二三四五六七八九十]{1,3})\\s*点\\s*(半)?") {
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
               let rawHour = chineseHour(ns.substring(with: match.range(at: 2))) {
                let period = match.range(at: 1).location == NSNotFound ? "" : ns.substring(with: match.range(at: 1))
                let minute = (match.range(at: 3).location != NSNotFound) ? 30 : 0
                return (adjustHour(rawHour, period: period), minute)
            }
        }
        return nil
    }

    private static func chineseHour(_ token: String) -> Int? {
        let digits: [Character: Int] = ["一": 1, "二": 2, "三": 3, "四": 4, "五": 5,
                                        "六": 6, "七": 7, "八": 8, "九": 9]
        if token == "十" { return 10 }
        if token.hasPrefix("十") {
            guard token.count == 2, let unit = digits[token.last!] else { return nil }
            return 10 + unit
        }
        if token.hasSuffix("十") {
            guard token.count == 2, let tens = digits[token.first!] else { return nil }
            return tens * 10
        }
        if token.count == 1 { return digits[token.first!] }
        return nil
    }

    private static func adjustHour(_ hour: Int, period: String) -> Int {
        switch period {
        case "下午", "傍晚", "晚上", "夜里":
            return hour < 12 ? hour + 12 : hour
        case "中午":
            return hour < 11 ? hour + 12 : hour
        case "上午", "早上", "早晨":
            return hour == 12 ? 0 : hour
        default:
            // 按中文习惯，1-7 点且没有时段时偏向下午/晚上
            if (1...7).contains(hour) { return hour + 12 }
            return hour
        }
    }

    private static func deriveTitle(from text: String, contacts: [Contact]) -> String {
        var title = text
        let removeTokens = [
            "上午", "下午", "傍晚", "晚上", "中午", "早上", "早晨", "夜里",
            "今天", "明天", "后天", "大后天", "今日", "明日",
            "帮我", "给我", "请", "麻烦", "记一下", "记下", "提醒", "别忘", "记得", "之前", "以前", "截止", "添加", "新建", "创建", "安排", "预约",
            "一个", "一下", "日程", "提醒我", "在日历里", "日历里", "日历", "有空"
        ]
        for token in removeTokens {
            title = title.replacingOccurrences(of: token, with: " ")
        }
        let patterns = [
            "\\d{4}\\s*年", "\\d{1,2}\\s*月\\s*\\d{1,2}\\s*[日号]",
            "周[一二三四五六日天]", "星期[一二三四五六日天]",
            "(上午|下午|傍晚|晚上|中午|早上|早晨)?\\s*\\d{1,2}\\s*[:：]\\s*\\d{2}",
            "(上午|下午|傍晚|晚上|中午|早上|早晨)?\\s*\\d{1,2}\\s*点\\s*(半|\\d{1,2})?\\s*分?",
            "(上午|下午|傍晚|晚上|中午|早上|早晨)?\\s*[一二三四五六七八九十]{1,3}\\s*点\\s*(半)?"
        ]
        for pattern in patterns {
            title = title.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        // 去掉“和张伟”“跟张伟”前后多余连接词
        title = title.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ：:，,。；;、-—"))
        title = title.replacingOccurrences(of: "^(和|跟|与|同|及|、)\\s*", with: "", options: .regularExpression)
        if title.isEmpty {
            let clientName = contacts.first(where: { text.contains($0.name) })?.name ?? ""
            title = clientName.isEmpty ? "日程安排" : "\(clientName) · 面谈"
        }
        if title.count > 36 { title = String(title.prefix(36)) }
        return title
    }

    // MARK: - Shared helpers

    private static func matchContact(in text: String, contacts: [Contact]) -> Contact? {
        contacts
            .filter { !$0.name.isEmpty && $0.name.count >= 1 && text.contains($0.name) }
            .sorted { $0.name.count > $1.name.count }
            .first
    }

    private static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    private static func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
