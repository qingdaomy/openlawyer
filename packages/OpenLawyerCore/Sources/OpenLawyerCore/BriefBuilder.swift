import Foundation

public enum BriefBuilder {
    public static func dateKey(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    public static func displayDate(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日 EEEE"
        return formatter.string(from: date)
    }

    private static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private static func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    public static func build(store: Store, settings: AppSettings) -> Brief {
        let now = Date()
        let calendar = Calendar.current
        let contacts = (try? store.contacts()) ?? []
        let matters = (try? store.matters()) ?? []
        let events = (try? store.events()) ?? []
        let approvals = ((try? store.approvals()) ?? []).filter(\.isPending)

        let todayEvents = events
            .filter { $0.status != "cancelled" && calendar.isDate($0.start, inSameDayAs: now) }
            .sorted { $0.start < $1.start }
        let scheduleBody: String
        if todayEvents.isEmpty {
            scheduleBody = "今天暂无日程安排。"
        } else {
            scheduleBody = todayEvents.map { event in
                let client = contacts.first { $0.id == event.contactId }?.name
                let suffix = client.map { " · \($0)" } ?? ""
                let done = event.status == "done" ? "（已完成）" : ""
                return "\(time(event.start))–\(time(event.end))  \(event.title)\(suffix)\(done)"
            }.joined(separator: "\n")
        }

        let weekEnd = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: now)) ?? now
        let maintenanceContacts = contacts
            .filter { contact in
                guard let next = contact.nextFollowupAt else { return false }
                return next <= weekEnd
            }
            .sorted { ($0.nextFollowupAt ?? .distantFuture) < ($1.nextFollowupAt ?? .distantFuture) }
        let maintenanceBody: String
        if maintenanceContacts.isEmpty {
            maintenanceBody = "未来 7 天没有到期的客户维护。"
        } else {
            maintenanceBody = maintenanceContacts.prefix(8).map { contact in
                let next = contact.nextFollowupAt.map(shortDate) ?? "—"
                let overdue = contact.isFollowupDue ? "已到期" : "\(next)"
                let company = contact.company.isEmpty ? "" : " · \(contact.company)"
                return "\(contact.name)\(company)  \(overdue)  · 每 \(contact.followupCycleDays) 天维护"
            }.joined(separator: "\n")
        }

        let activeMatters = matters.filter(\.isActive)
        let mattersBody: String
        if activeMatters.isEmpty {
            mattersBody = "暂无在办事项。"
        } else {
            mattersBody = activeMatters.prefix(8).map { matter in
                let client = contacts.first { $0.id == matter.contactId }?.name
                let owner = client.map { " · \($0)" } ?? ""
                let deadline = matter.nextDeadlineAt.map { "  · 期限 \(shortDate($0))" } ?? ""
                return "\(matter.title)\(owner)  · \(matter.stage)\(deadline)"
            }.joined(separator: "\n")
        }

        let approvalBody: String
        if approvals.isEmpty {
            approvalBody = "暂无待处理事项。"
        } else {
            approvalBody = approvals.prefix(5).enumerated().map { index, item in
                "\(index + 1). \(item.title)\n   \(item.detail)"
            }.joined(separator: "\n")
        }

        let sections: [BriefSection] = [
            BriefSection(title: "今日日程", body: scheduleBody, kind: "schedule"),
            BriefSection(title: "客户维护", body: maintenanceBody, kind: "maintenance"),
            BriefSection(title: "在办事项", body: mattersBody, kind: "matters"),
            BriefSection(title: "待处理事项", body: approvalBody, kind: "approval")
        ]

        let brief = Brief(date: dateKey(now), sections: sections)
        try? store.saveBrief(brief)
        return brief
    }
}
