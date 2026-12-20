import Foundation

// MARK: - 原生计算 / 期限工具（补齐脚本型技能）

/// 供 `util-legal-calculator`、`legal-damages-calc`、`legal-deadline-extractor` 等技能调用的确定性计算引擎。
/// 模型通过输出 `LEGAL_TOOL: {json}` 指令请求计算，Orchestrator 执行后把结果回注，模型再据此成稿。
public enum NativeLegalTools {
    public static let marker = "【OpenLawyer 原生计算引擎】"
    public static let directivePrefix = "LEGAL_TOOL:"

    public static let instruction = """
    \(marker)
    当任务涉及金额/期限等精确计算时，必须先调用原生计算引擎，不得只凭心算：
    需要计算时，输出且仅输出下列一行（可连续多行，不要输出其他正文）：
    LEGAL_TOOL: {"tool":"<工具名>", ...参数...}
    系统会返回确定性计算结果，你再据此写成律师可用的答复。

    可用工具：
    1. tool="severance"（经济补偿金/违法解除赔偿金）
       参数：startDate: "YYYY-MM-DD" 入职日；endDate: "YYYY-MM-DD" 解除/终止日；monthlyWage: 解除前12个月平均工资（元）；avgWage: 当地上年度职工月平均工资（元，可选，用于三倍封顶）；illegal: true/false 是否违法解除。
       示例：LEGAL_TOOL: {"tool":"severance","startDate":"2019-03-01","endDate":"2025-06-30","monthlyWage":12000,"avgWage":9000,"illegal":true}
    2. tool="deadline"（期间届满日与顺延）
       参数：triggerDate: "YYYY-MM-DD" 签收/送达/起算事件日；days: 期间天数（整数）；unit: "calendar_days"（默认）或 "working_days"；excludeTriggerDay: true/false（默认 true，次日起算）；rollForward: true/false（默认 true，末日为非工作日顺延）。
       示例：LEGAL_TOOL: {"tool":"deadline","triggerDate":"2026-12-18","days":15,"unit":"calendar_days"}
    3. tool="injury_damages"（人身损害赔偿试算）
       参数（全部为数字，未提供可省略）：medical 医疗费；hospitalDays 住院天数；mealDaily 住院伙食补助日标准；nutritionDays 营养期；nutritionDaily 营养费日标准；sickDays 误工天数；dailyIncome 日收入；nursingDays 护理天数；nursingDaily 护工日报酬；nursingCount 护理人数（默认1）；age 受害人年龄；urbanIncome 上年度城镇居民人均可支配收入；disabilityCoefficient 伤残系数（如十级填 0.1）；mentalDistress 精神抚慰金（可选）；responsibilityRatio 责任比例（如全责填 1，主次责按认定填小数，默认 1）。
    4. tool="interest"（单利/逾期利息）
       参数：principal 本金；annualRate 年利率（如 0.05 表示 5%，也兼容填 5 表示 5%）；startDate/endDate（YYYY-MM-DD）二选一或 days；dailyRate 日利率（可选，如 0.0005）。
    5. tool="litigation_fee"（财产案件受理费）
       参数：amount 诉讼请求金额（元）。

    注意：计算器只做算术与日期运算；法律定性、证据与责任判断仍由你按技能规范说明，不得把计算器结果说成法院判决。
    """

    public struct ToolResult: Sendable {
        public let tool: String
        public let text: String
    }

    // MARK: 指令解析

    public struct Parsed: Sendable {
        public var requests: [String]
        public var remainder: String
    }

    public static func parseAll(from raw: String) -> Parsed {
        var requests: [String] = []
        var remainderLines: [String] = []
        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix(directivePrefix) else {
                remainderLines.append(line)
                continue
            }
            let payload = String(trimmed.dropFirst(directivePrefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !payload.isEmpty { requests.append(payload) }
        }
        return Parsed(requests: requests, remainder: remainderLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    public static func run(_ jsonText: String) -> String {
        guard let data = jsonText.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tool = object["tool"] as? String else {
            return "【原生计算失败】无法解析工具指令，请检查 JSON 参数格式。"
        }
        switch tool {
        case "severance": return runSeverance(object)
        case "deadline": return runDeadline(object)
        case "injury_damages": return runInjuryDamages(object)
        case "interest": return runInterest(object)
        case "litigation_fee": return runLitigationFee(object)
        default: return "【原生计算失败】未知工具 \(tool)。"
        }
    }

    // MARK: 数值与日期辅助

    private static func number(_ object: [String: Any], _ key: String) -> Double? {
        if let value = object[key] as? NSNumber { return value.doubleValue }
        if let value = object[key] as? String { return Double(value.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func intValue(_ object: [String: Any], _ key: String) -> Int? {
        if let value = number(object, key) { return Int(value.rounded()) }
        return nil
    }

    private static func boolValue(_ object: [String: Any], _ key: String, default defaultValue: Bool) -> Bool {
        if let value = object[key] as? Bool { return value }
        if let value = object[key] as? NSNumber { return value.boolValue }
        if let value = object[key] as? String {
            let lower = value.lowercased()
            if ["true", "1", "yes", "是"].contains(lower) { return true }
            if ["false", "0", "no", "否"].contains(lower) { return false }
        }
        return defaultValue
    }

    private static func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        formatter.dateFormat = format
        return formatter
    }

    private static let dayFormatter = makeFormatter("yyyy-MM-dd")

    private static func parseDate(_ value: Any?) -> Date? {
        guard let string = value as? String else { return nil }
        let cleaned = string.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "年", with: "-")
            .replacingOccurrences(of: "月", with: "-")
            .replacingOccurrences(of: "日", with: "")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ".", with: "-")
        return dayFormatter.date(from: cleaned)
    }

    private static func formatDate(_ date: Date) -> String {
        dayFormatter.string(from: date)
    }

    private static var calendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        cal.locale = Locale(identifier: "en_US_POSIX")
        return cal
    }

    private static func money(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.locale = Locale(identifier: "en_US")
        formatter.usesGroupingSeparator = true
        formatter.groupingSeparator = ","
        formatter.groupingSize = 3
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }

    // MARK: severance

    public static func severanceMonths(startDate: Date, endDate: Date) -> (years: Int, months: Int, days: Int, monthsCredit: Double) {
        let cal = calendar
        guard endDate >= startDate else { return (0, 0, 0, 0) }
        // 先算满整年
        var years = 0
        var cursor = startDate
        while let next = cal.date(byAdding: .year, value: 1, to: cursor), next <= endDate {
            cursor = next
            years += 1
        }
        // 再算满整月
        var months = 0
        while let next = cal.date(byAdding: .month, value: 1, to: cursor), next <= endDate {
            cursor = next
            months += 1
        }
        let days = cal.dateComponents([.day], from: cursor, to: endDate).day ?? 0
        var credit = Double(years)
        if months >= 6 {
            credit += 1
        } else if months > 0 || days > 0 {
            credit += 0.5
        }
        return (years, months, days, credit)
    }

    private static func runSeverance(_ object: [String: Any]) -> String {
        guard let start = parseDate(object["startDate"]),
              let end = parseDate(object["endDate"]),
              let monthlyWage = number(object, "monthlyWage"), monthlyWage > 0 else {
            return "【经济补偿金计算失败】需要 startDate、endDate（YYYY-MM-DD）和 monthlyWage。"
        }
        let result = severanceMonths(startDate: start, endDate: end)
        let avgWage = number(object, "avgWage")
        let illegal = boolValue(object, "illegal", default: false)
        var base = monthlyWage
        var credit = result.monthsCredit
        var notes: [String] = []
        if let avgWage, avgWage > 0, monthlyWage > avgWage * 3 {
            base = avgWage * 3
            credit = min(credit, 12)
            notes.append("月工资高于当地上年度职工月平均工资三倍（\(money(avgWage * 3)) 元），基数按三倍封顶且年限最高按 12 年计。")
        }
        let compensation = round2(base * credit)
        var lines: [String] = []
        lines.append("【原生计算引擎 · 经济补偿金/赔偿金】")
        lines.append("入职日：\(formatDate(start))；解除/终止日：\(formatDate(end))")
        lines.append("工作年限：\(result.years) 年 \(result.months) 个月 \(result.days) 天")
        let creditText: String = {
            if credit == Double(result.years) { return "\(result.years) 年 × 1 个月/年 = \(credit) 个月" }
            if result.months >= 6 { return "满 \(result.years) 年 + 剩余 \(result.months) 个月（≥6 个月按 1 年计）= \(credit) 个月" }
            return "满 \(result.years) 年 + 剩余 \(result.months) 个月 \(result.days) 天（不满 6 个月按半个月计）= \(credit) 个月工资"
        }()
        lines.append("年限折算：\(creditText)")
        lines.append("计算基数：\(money(base)) 元/月（解除前 12 个月平均工资）")
        if illegal {
            lines.append("经济补偿金（N）：\(money(base)) × \(credit) = \(money(compensation)) 元")
            lines.append("违法解除赔偿金（2N）：\(money(compensation)) × 2 = \(money(round2(compensation * 2))) 元")
            lines.append("提示：支付赔偿金后不再另行支付经济补偿金（《劳动合同法实施条例》第 25 条）。")
        } else {
            lines.append("经济补偿金（N）：\(money(base)) × \(credit) = \(money(compensation)) 元")
            lines.append("如经认定属违法解除，赔偿金（2N）为 \(money(round2(compensation * 2))) 元。")
        }
        lines.append(contentsOf: notes)
        return lines.joined(separator: "\n")
    }

    // MARK: deadline

    private struct HolidayCalendar {
        let coverageStart: String
        let coverageEnd: String
        let nonWorking: Set<String>
        let workingWeekends: Set<String>
        let complete: Bool
    }

    private static let holidayCalendars: [String: HolidayCalendar] = {
        var result: [String: HolidayCalendar] = [:]
        for name in ["legal-deadline-holidays-cn-2025", "legal-deadline-holidays-cn-2026"] {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let start = obj["coverage_start"] as? String,
                  let end = obj["coverage_end"] as? String else { continue }
            let nonWorking = Set((obj["non_working_dates"] as? [String]) ?? [])
            let workingWeekends = Set((obj["working_weekend_dates"] as? [String]) ?? [])
            let complete = (obj["complete"] as? Bool) ?? false
            let cal = HolidayCalendar(coverageStart: start, coverageEnd: end, nonWorking: nonWorking, workingWeekends: workingWeekends, complete: complete)
            let year = String(start.prefix(4))
            result[year] = cal
        }
        return result
    }()

    private static func calendarCovered(_ dateString: String) -> (covered: Bool, calendar: HolidayCalendar?) {
        guard let year = dateString.split(separator: "-").first.map(String.init) else { return (false, nil) }
        guard let cal = holidayCalendars[year] else { return (false, nil) }
        let covered = cal.complete && dateString >= cal.coverageStart && dateString <= cal.coverageEnd
        return (covered, cal)
    }

    private static func isWeekend(_ date: Date) -> Bool {
        let weekday = calendar.component(.weekday, from: date)
        return weekday == 1 || weekday == 7
    }

    /// 是否非工作日；返回 nil 表示超出已内置日历覆盖年份（只能按周末判断）。
    private static func isNonWorking(_ date: Date) -> (nonWorking: Bool, covered: Bool) {
        let key = formatDate(date)
        let (covered, cal) = calendarCovered(key)
        if covered, let cal {
            if cal.workingWeekends.contains(key) { return (false, true) }
            if cal.nonWorking.contains(key) { return (true, true) }
            return (isWeekend(date), true)
        }
        return (isWeekend(date), false)
    }

    private static func runDeadline(_ object: [String: Any]) -> String {
        guard let trigger = parseDate(object["triggerDate"]),
              let days = intValue(object, "days"), days > 0 else {
            return "【期限计算失败】需要 triggerDate（YYYY-MM-DD）和 days（正整数）。"
        }
        let unit = (object["unit"] as? String) ?? "calendar_days"
        let excludeTrigger = boolValue(object, "excludeTriggerDay", default: true)
        let rollForward = boolValue(object, "rollForward", default: true)
        let cal = calendar
        var notes: [String] = []
        var uncoveredYears = Set<String>()

        // 起算日
        var current = trigger
        if excludeTrigger {
            guard let next = cal.date(byAdding: .day, value: 1, to: current) else {
                return "【期限计算失败】无法计算起算日。"
            }
            current = next
        }
        let startDate = current

        func noteCoverage(_ date: Date) {
            let key = formatDate(date)
            let (covered, _) = calendarCovered(key)
            if !covered { uncoveredYears.insert(String(key.prefix(4))) }
        }

        var due = startDate
        if unit == "working_days" {
            var counted = 0
            while counted < days {
                noteCoverage(current)
                let info = isNonWorking(current)
                if !info.nonWorking { counted += 1 }
                if counted == days { due = current }
                if let next = cal.date(byAdding: .day, value: 1, to: current) { current = next } else { break }
            }
            if due == startDate && days > 0 && isNonWorking(startDate).nonWorking {
                // 罕见情况：循环未推进
            }
        } else {
            // 自然日：起算日为第 1 日
            due = cal.date(byAdding: .day, value: days - 1, to: startDate) ?? startDate
            var check = startDate
            while check <= due {
                noteCoverage(check)
                if let next = cal.date(byAdding: .day, value: 1, to: check) { check = next } else { break }
            }
        }
        let originalDue = due
        noteCoverage(due)
        var rolled = false
        if rollForward {
            var guardCount = 0
            while isNonWorking(due).nonWorking && guardCount < 30 {
                guard let next = cal.date(byAdding: .day, value: 1, to: due) else { break }
                due = next
                rolled = true
                guardCount += 1
                noteCoverage(due)
            }
        }
        let tentative = !uncoveredYears.isEmpty
        if tentative {
            notes.append("期间覆盖或届满日落在未内置节假日安排的年份（\(uncoveredYears.sorted().joined(separator: "、"))）；以上仅按周末与顺延规则计算，节假日安排未核验，到期日暂定，请以国务院办公厅当年节假日安排及法院口径复核。")
        }
        let unitLabel = unit == "working_days" ? "工作日" : "自然日"
        var lines: [String] = []
        lines.append("【原生计算引擎 · 期限计算】")
        lines.append("触发日（签收/送达/事件日）：\(formatDate(trigger))")
        lines.append("起算规则：\(excludeTrigger ? "次日起算（触发日不计入）" : "当日起算")")
        lines.append("起算日：\(formatDate(startDate))；期间：\(days) 日（\(unitLabel)）")
        lines.append("原届满日：\(formatDate(originalDue))（星期\(weekdayName(originalDue))）")
        if rolled {
            lines.append("末日为非工作日，顺延至：\(formatDate(due))（星期\(weekdayName(due))）")
        } else {
            lines.append("到期日：\(formatDate(due))（星期\(weekdayName(due))）")
        }
        lines.append("状态：\(tentative ? "暂定（超出内置节假日日历覆盖年份，需核验）" : "已按内置 2025/2026 节假日日历核验")")
        lines.append(contentsOf: notes)
        return lines.joined(separator: "\n")
    }

    private static func weekdayName(_ date: Date) -> String {
        let names = ["日", "一", "二", "三", "四", "五", "六"]
        let index = calendar.component(.weekday, from: date) - 1
        return names[max(0, min(names.count - 1, index))]
    }

    // MARK: injury_damages

    private static func runInjuryDamages(_ object: [String: Any]) -> String {
        let ratio = number(object, "responsibilityRatio") ?? 1
        let medical = number(object, "medical")
        let hospitalDays = number(object, "hospitalDays")
        let mealDaily = number(object, "mealDaily")
        let nutritionDays = number(object, "nutritionDays")
        let nutritionDaily = number(object, "nutritionDaily")
        let sickDays = number(object, "sickDays")
        let dailyIncome = number(object, "dailyIncome")
        let nursingDays = number(object, "nursingDays")
        let nursingDaily = number(object, "nursingDaily")
        let nursingCount = number(object, "nursingCount") ?? 1
        let age = number(object, "age")
        let urbanIncome = number(object, "urbanIncome")
        let disability = number(object, "disabilityCoefficient")
        let mental = number(object, "mentalDistress")

        var items: [(String, Double?, String)] = []
        items.append(("医疗费", medical, "按票据金额；医保外用药/无关治疗可能核减"))
        items.append(("住院伙食补助费", (hospitalDays != nil && mealDaily != nil) ? hospitalDays! * mealDaily! : nil, "住院天数 × 当地伙食补助日标准"))
        items.append(("营养费", (nutritionDays != nil && nutritionDaily != nil) ? nutritionDays! * nutritionDaily! : nil, "营养期 × 当地营养费日标准"))
        items.append(("护理费", (nursingDays != nil && nursingDaily != nil) ? nursingDays! * nursingDaily! * nursingCount : nil, "护理天数 × 日护理报酬 × 护理人数（默认1人）"))
        items.append(("误工费", (sickDays != nil && dailyIncome != nil) ? sickDays! * dailyIncome! : nil, "误工天数 × 日收入；计算至定残日前一天与医嘱休养期需核对"))
        if let age, let urbanIncome, let disability {
            let years: Double
            if age < 60 { years = 20 }
            else if age >= 75 { years = 5 }
            else { years = max(5, 20 - (age - 60)) }
            items.append(("残疾赔偿金", urbanIncome * years * disability, "城镇居民人均可支配收入 × \(years) 年 × 伤残系数 \(disability)；年限按定残日周岁核定"))
        } else {
            items.append(("残疾赔偿金", nil, "需 age、urbanIncome、disabilityCoefficient"))
        }
        items.append(("精神抚慰金", mental, "按当地裁判口径与伤残等级酌定"))

        let knownTotal = items.compactMap { $0.1 }.reduce(0, +)
        let adjusted = round2(knownTotal * ratio)
        let missing = items.filter { $0.1 == nil }.map(\.0)
        var lines: [String] = []
        lines.append("【原生计算引擎 · 人身损害赔偿试算】")
        lines.append("责任比例：\(ratio)（\(String(format: "%.0f", ratio * 100))%）")
        for (name, value, note) in items {
            if let value {
                lines.append("· \(name)：\(money(round2(value))) 元（\(note)）")
            } else {
                lines.append("· \(name)：【待填】（\(note)）")
            }
        }
        lines.append("已知项目合计（责任比例前）：\(money(round2(knownTotal))) 元")
        lines.append("按责任比例计算：\(money(adjusted)) 元")
        if !missing.isEmpty {
            lines.append("待补标准/参数（未计入合计）：\(missing.joined(separator: "、"))")
        }
        lines.append("说明：本结果仅为按公式的可复算草稿，未包含交通费、鉴定费、被扶养人生活费等未提供项目；地方标准须以官方公布数据核对。")
        return lines.joined(separator: "\n")
    }

    // MARK: interest

    private static func runInterest(_ object: [String: Any]) -> String {
        guard let principal = number(object, "principal"), principal > 0 else {
            return "【利息计算失败】需要 principal（本金，>0）。"
        }
        let cal = calendar
        var days = intValue(object, "days")
        var basis = "days"
        if days == nil, let start = parseDate(object["startDate"]), let end = parseDate(object["endDate"]) {
            days = cal.dateComponents([.day], from: start, to: end).day
            basis = "\(formatDate(start)) 至 \(formatDate(end))（相差天数，含首尾口径由调用方选择）"
        }
        guard let dayCount = days, dayCount >= 0 else {
            return "【利息计算失败】需要 days 或 startDate/endDate。"
        }
        var annualRate = number(object, "annualRate")
        if let rate = annualRate, rate > 1 { annualRate = rate / 100 } // 兼容填 5 表示 5%
        var dailyRate = number(object, "dailyRate")
        if let rate = dailyRate, rate > 1 { dailyRate = rate / 100 }
        let interest: Double
        var rateText = ""
        if let dailyRate {
            interest = principal * dailyRate * Double(dayCount)
            rateText = "日利率 \(dailyRate) × 天数 \(dayCount)"
        } else if let annualRate {
            interest = principal * annualRate * Double(dayCount) / 365
            rateText = "本金 × 年利率 \(annualRate) × \(dayCount) / 365"
        } else {
            return "【利息计算失败】需要 annualRate 或 dailyRate。"
        }
        var lines: [String] = []
        lines.append("【原生计算引擎 · 单利计算】")
        lines.append("本金：\(money(principal)) 元；计息天数：\(dayCount) 天（\(basis)）")
        lines.append("公式：\(rateText)")
        lines.append("利息：\(money(round2(interest))) 元；本息合计：\(money(round2(principal + interest))) 元")
        lines.append("提示：如涉及分段利率、LPR 四倍上限、迟延履行加倍部分债务利息，请分别调用工具或按规则分段计算；利率是否受法律保护由律师依规范判断。")
        return lines.joined(separator: "\n")
    }

    // MARK: litigation_fee

    public static func propertyCaseFee(amount: Double) -> Double {
        guard amount > 0 else { return 0 }
        let tiers: [(limit: Double, rate: Double, base: Double)] = [
            (10_000, 0, 50),
            (100_000, 0.025, 50),
            (200_000, 0.02, 2_300),
            (500_000, 0.015, 4_300),
            (1_000_000, 0.01, 8_800),
            (2_000_000, 0.009, 13_800),
            (5_000_000, 0.008, 22_800),
            (10_000_000, 0.007, 46_800),
            (20_000_000, 0.006, 81_800),
            (Double.greatestFiniteMagnitude, 0.005, 141_800)
        ]
        var lower = 0.0
        for tier in tiers {
            if amount <= tier.limit {
                if tier.limit == 10_000 { return 50 }
                return round2(tier.base + (amount - lower) * tier.rate)
            }
            lower = tier.limit
        }
        return 0
    }

    private static func runLitigationFee(_ object: [String: Any]) -> String {
        guard let amount = number(object, "amount"), amount > 0 else {
            return "【诉讼费计算失败】需要 amount（诉讼请求金额）。"
        }
        let fee = propertyCaseFee(amount: amount)
        return """
        【原生计算引擎 · 财产案件受理费】
        诉讼请求金额：\(money(amount)) 元
        按《诉讼费用交纳办法》分段累计计算：\(money(fee)) 元
        提示：适用简易程序减半、调解/撤诉减半、反诉/上诉按相应规则计算，需按程序阶段核对。
        """
    }
}
