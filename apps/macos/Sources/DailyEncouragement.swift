import Foundation

/// 工作台每日鼓励语：30 × 12 共 360 条原创短句。
/// 同一天固定展示同一句，跨天按伪随机步长轮换，避免每天机械顺延。
enum DailyEncouragement {
    private static let starts: [String] = [
        "你今天认真完成的每件小事，",
        "你耐心倾听的每一刻，",
        "你反复打磨的每一份专业，",
        "你默默坚持的每一天，",
        "你认真对待的每一次沟通，",
        "你走过的每一段弯路，",
        "你积累的每一点经验，",
        "你付出的每一分耐心，",
        "你在低谷时守住的勇气，",
        "你重新出发的每一次尝试，",
        "你稳住情绪的每一个瞬间，",
        "你认真准备过的每一次机会，",
        "你仔细观察的每一个细节，",
        "你及时回应的每一次善意，",
        "你认真生活过的每一个清晨，",
        "你克制住的每一次浮躁，",
        "你选择相信自己的每一次，",
        "你踏实做完的每一件小事，",
        "你慢慢养成的每一个好习惯，",
        "你勇敢说出的每一次想法，",
        "你为明天多做的每一分准备，",
        "你从疲惫里重新站起来的每一次，",
        "你愿意学习新事物的每一刻，",
        "你认真守护的每一份信任，",
        "你安静沉淀的每一段时间，",
        "你从容面对的每一个挑战，",
        "你认真记录下的每一点成长，",
        "你坚持原则的每一次选择，",
        "你给自己留出的每一分余地，",
        "你迈向目标的每一小步，"
    ]

    private static let ends: [String] = [
        "都会在未来变成你的底气。",
        "都在悄悄把你变成更好的人。",
        "都算数。",
        "都值得被认真记住。",
        "都在靠近你想要的答案。",
        "都会在某个时刻回响。",
        "都在为你铺一条更稳的路。",
        "都让你离从容更近一点。",
        "都藏着生活给你的礼物。",
        "都值得你为自己骄傲。",
        "都在积累成属于你的力量。",
        "都不会被时间辜负。"
    ]

    private static let phrases: [String] = {
        var result: [String] = []
        for start in starts {
            for end in ends {
                result.append(start + end)
            }
        }
        return result
    }()

    static func phrase(for date: Date = Date(), calendar: Calendar = .current) -> String {
        guard !phrases.isEmpty else { return "今天也请认真生活。" }
        let year = calendar.component(.year, from: date)
        let day = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        // 37 与 360 互质：同一年内不会连续重复，且按固定步长覆盖全部短句。
        let index = abs(((day - 1) * 37 + year * 13) % phrases.count)
        return phrases[index]
    }
}
