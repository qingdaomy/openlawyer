import Foundation

public struct HotTopicItem: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let platform: String
    public let platformName: String
    public let title: String
    public let snippet: String
    public let url: String

    public init(
        id: String,
        platform: String,
        platformName: String,
        title: String,
        snippet: String = "",
        url: String = ""
    ) {
        self.id = id
        self.platform = platform
        self.platformName = platformName
        self.title = title
        self.snippet = snippet
        self.url = url
    }
}

public struct HotTopicsResponse: Codable, Sendable {
    public let ok: Bool
    public let text: String
    public let hotTopics: [HotTopicItem]
    public let message: String

    public init(ok: Bool, text: String = "", hotTopics: [HotTopicItem] = [], message: String = "") {
        self.ok = ok
        self.text = text
        self.hotTopics = hotTopics
        self.message = message
    }
}

public enum HotTopicPlatform: String, CaseIterable, Identifiable, Sendable {
    case douyin
    case xiaohongshu
    case wechat
    case kuaishou

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .douyin: return "抖音"
        case .xiaohongshu: return "小红书"
        case .wechat: return "视频号"
        case .kuaishou: return "快手"
        }
    }

    public static let defaultKeys: [String] = HotTopicPlatform.allCases.map(\.rawValue)
}

/// 今日热点的抓取方向。平台来源由系统统一聚合，律师只需要指定想看的新闻/内容方向。
public enum HotTopicDirection {
    public static let presets: [String] = [
        "社会新闻",
        "民生政策",
        "法律法治",
        "财经商业",
        "科技互联网",
        "娱乐文化",
        "体育",
        "教育",
        "健康医疗",
        "国际时事",
        "生活消费",
        "房产汽车"
    ]

    private struct Rule {
        let include: [String]
        let exclude: [String]

        init(_ include: [String], exclude: [String] = []) {
            self.include = include.map { $0.lowercased() }
            self.exclude = exclude.map { $0.lowercased() }
        }
    }

    private static let rules: [String: Rule] = [
        "社会新闻": Rule([
            "警方", "公安", "通报", "事件", "事故", "回应", "调查", "遇难", "遇害", "死亡",
            "受伤", "失联", "救援", "地震", "火灾", "暴雨", "台风", "洪水", "坍塌", "爆炸",
            "纠纷", "法院", "判决", "检察", "起诉", "刑拘", "拘留", "逮捕", "立案", "诈骗",
            "拐卖", "家暴", "霸凌", "校园", "学校", "学生", "老师", "医院", "医生", "患者",
            "小区", "物业", "业主", "老人", "孩子", "女子", "男子", "市民", "网友", "社会",
            "民生", "政策", "医保", "社保", "养老金", "补贴", "涨价", "降价", "维权", "官方",
            "部门", "通报", "违法", "犯罪", "被曝", "曝光", "安全", "食品", "中毒", "污染",
            "车祸", "交通", "坠楼", "溺水", "走失", "寻人", "受灾", "新规", "实施", "调整",
            "争议", "热议", "纪委", "反腐", "落马", "双开", "审查", "处罚", "罚款", "监管",
            "曝光", "暗访", "记者", "调查组", "联合调查", "情况通报", "警情通报", "辟谣"
        ], exclude: [
            "游戏", "电竞", "王者荣耀", "和平精英", "原神", "英雄联盟", "副本", "新皮肤",
            "nba", "cba", "足球", "篮球", "球员", "夺冠", "决赛", "演唱会", "电影", "电视剧",
            "综艺", "明星", "演员", "歌手", "恋情", "官宣", "红毯", "票房", "首播", "美妆",
            "穿搭", "美食教程", "拍照姿势", "开箱", "测评", "考研", "高考", "中考", "四六级"
        ]),
        "民生政策": Rule([
            "政策", "新规", "医保", "社保", "养老金", "补贴", "公积金", "房贷", "利率", "教育",
            "学校", "医院", "医疗", "就业", "工资", "最低工资", "个税", "税", "水电", "燃气",
            "物业", "公交", "地铁", "高铁", "出行", "假期", "放假", "调休", "春运", "养老",
            "托育", "生育", "户籍", "身份证", "驾驶证", "交通", "消费者", "维权", "12315",
            "市场监管", "民政", "退休", "医保局", "人社部", "住建部", "教育部", "卫健委"
        ]),
        "法律法治": Rule([
            "法", "法院", "检察", "公安", "警方", "判决", "起诉", "刑拘", "拘留", "逮捕",
            "立案", "处罚", "罚款", "违法", "犯罪", "诈骗", "合同", "纠纷", "维权", "律师",
            "司法", "立法", "新规", "条例", "司法解释", "最高法", "最高检", "人大", "宪法",
            "民法典", "刑法", "治安", "监管", "执法", "宣判", "庭审", "案", "判刑", "获刑",
            "无罪", "缓刑", "赔偿", "侵权", "行政复议", "仲裁", "执行"
        ]),
        "财经商业": Rule([
            "股", "a股", "基金", "央行", "利率", "汇率", "人民币", "美元", "经济", "gdp",
            "财报", "营收", "利润", "上市", "ipo", "融资", "投资", "并购", "破产", "裁员",
            "降薪", "房价", "楼市", "房地产", "黄金", "油价", "关税", "贸易", "出口", "进口",
            "消费", "电商", "直播带货", "品牌", "企业", "公司", "商业", "市场", "金融", "银行",
            "保险", "债券", "税", "降息", "加息", "美联储", "养老金", "薪酬", "市值"
        ]),
        "科技互联网": Rule([
            "ai", "人工智能", "大模型", "芯片", "半导体", "手机", "苹果", "华为", "小米",
            "特斯拉", "新能源", "机器人", "航天", "卫星", "火箭", "互联网", "平台", "数据",
            "算法", "网络安全", "黑客", "量子", "5g", "6g", "vr", "ar", "游戏", "app", "软件",
            "操作系统", "鸿蒙", "开源", "算力", "自动驾驶", "无人机", "低空经济", "电池", "科技"
        ]),
        "娱乐文化": Rule([
            "明星", "演员", "歌手", "电影", "电视剧", "综艺", "演唱会", "票房", "导演", "角色",
            "恋情", "结婚", "离婚", "官宣", "绯闻", "红毯", "音乐", "歌曲", "专辑", "小说",
            "动漫", "游戏", "首播", "收视", "春晚", "网红", "主播", "粉丝", "娱乐圈", "影视",
            "博物馆", "文物", "非遗", "文化", "话剧", "展览", "出版", "文学"
        ]),
        "体育": Rule([
            "足球", "篮球", "nba", "cba", "世界杯", "欧冠", "英超", "中超", "网球", "乒乓",
            "羽毛球", "游泳", "田径", "马拉松", "奥运", "亚运", "全运会", "比赛", "夺冠",
            "冠军", "决赛", "半决赛", "球员", "教练", "球队", "体育", "滑雪", "赛车", "f1",
            "电竞", "亚冠", "国足", "女排", "男足", "联赛", "赛季"
        ]),
        "教育": Rule([
            "学校", "学生", "老师", "教师", "教育", "高考", "中考", "考研", "考公", "大学",
            "高校", "专业", "招生", "录取", "校园", "幼儿园", "小学", "中学", "课程", "作业",
            "减负", "留学", "奖学金", "毕业", "就业", "考试", "教育部", "学区", "填报志愿",
            "研究生", "本科", "职校", "培优", "补课"
        ]),
        "健康医疗": Rule([
            "医院", "医生", "护士", "患者", "医疗", "医保", "药品", "药", "疾病", "病毒",
            "流感", "疫苗", "健康", "养生", "减肥", "睡眠", "心理", "癌症", "肿瘤", "手术",
            "体检", "传染病", "疫情", "疾控", "卫健", "中医", "食品安全", "中毒", "急救",
            "临床", "试验", "医生", "诊所", "药店", "处方"
        ]),
        "国际时事": Rule([
            "美国", "日本", "韩国", "俄罗斯", "乌克兰", "欧洲", "欧盟", "英国", "法国", "德国",
            "以色列", "伊朗", "巴勒斯坦", "加沙", "联合国", "北约", "特朗普", "拜登", "普京",
            "泽连斯基", "朝鲜", "印度", "东南亚", "菲律宾", "越南", "泰国", "缅甸", "国际",
            "外交", "峰会", "制裁", "停火", "冲突", "战争", "大选", "总统", "首相", "外长",
            "大使", "领土", "南海", "台海", "全球", "地震", "海啸", "飓风"
        ]),
        "生活消费": Rule([
            "消费", "美食", "旅游", "旅行", "酒店", "机票", "景区", "假期", "出行", "购物",
            "电商", "直播", "优惠", "折扣", "价格", "涨价", "降价", "家电", "汽车", "房产",
            "装修", "家居", "宠物", "穿搭", "美妆", "护肤", "健身", "餐厅", "咖啡", "奶茶",
            "外卖", "快递", "物流", "网红打卡", "攻略", "机票", "退票", "消费者", "以旧换新"
        ]),
        "房产汽车": Rule([
            "房", "楼市", "房价", "房贷", "公积金", "物业", "业主", "小区", "租房", "中介",
            "土地", "开发商", "楼盘", "装修", "家居", "汽车", "新能源车", "电动车", "车企",
            "特斯拉", "比亚迪", "问界", "小米汽车", "华为汽车", "召回", "销量", "车", "驾照",
            "摇号", "充电桩", "自动驾驶", "二手车", "购置税"
        ])
    ]

    private static func tokens(for custom: String) -> [String] {
        let cleaned = custom
            .lowercased()
            .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        let chars = Array(cleaned)
        if chars.count <= 2 { return cleaned.isEmpty ? [] : [cleaned] }
        var result: [String] = []
        for index in 0..<(chars.count - 1) {
            let token = String(chars[index...index + 1])
            if !result.contains(token) { result.append(token) }
        }
        return result
    }

    fileprivate static func matchScore(title: String, directions: [String]) -> Int? {
        let text = title.lowercased()
        var best: Int?
        for direction in directions {
            if let rule = rules[direction] {
                if rule.exclude.contains(where: { text.contains($0) }) { continue }
                let hits = rule.include.reduce(0) { $0 + (text.contains($1) ? 1 : 0) }
                if hits > 0 { best = max(best ?? 0, hits) }
            } else {
                let tokens = tokens(for: direction)
                guard !tokens.isEmpty else { continue }
                let hits = tokens.reduce(0) { $0 + (text.contains($1) ? 1 : 0) }
                if hits > 0 { best = max(best ?? 0, hits) }
            }
        }
        return best
    }
}

public enum HotTopicsFetcher {
    private struct Board: Sendable {
        let id: String
        let platform: String
        let name: String
        let order: Int
    }

    private struct RawItem: Sendable {
        let board: Board
        let rank: Int
        let title: String
        let heat: String
        let url: String

        var snippet: String {
            heat.isEmpty ? "\(board.name)热榜第 \(rank) 位" : "热度 \(heat)"
        }

        var heatValue: Double {
            HotTopicsFetcher.heatValue(heat)
        }
    }

    private struct Candidate {
        let raw: RawItem
        let score: Int
        let key: String
    }

    private static let entryTitleFragments: [String] = [
        "记录美好生活", "发现好玩有趣的游戏", "记录世界记录你", "拥抱每一种生活",
        "你的生活兴趣社区", "内容加热和营销推广工具", "营销推广工具", "创作服务平台",
        "创作者服务平台", "开放平台", "电商平台", "商家入驻", "广告投放", "广告服务",
        "品牌营销", "使用帮助", "帮助中心", "法律声明", "用户协议", "隐私政策",
        "隐私保护", "举报专区", "网上有害信息举报", "侵权投诉", "版权声明", "关于我们",
        "联系我们", "加入我们", "网站地图", "备案号", "京icp", "营业执照", "安全中心",
        "规则中心", "社区公约", "自律公约", "无障碍", "适老化", "未成年人保护",
        "平台介绍", "网站介绍", "直播入口", "频道导航", "版本更新", "更新日志",
        "电脑版下载", "客户端下载", "app下载", "app 下载", "立即下载", "下载安装",
        "扫码登录", "登录/注册", "注册/登录", "官方入口", "下载地址", "网页版入口",
        "电脑客户端", "移动客户端", "服务协议", "个人信息保护"
    ]

    /// 平台官网、下载页、登录页、帮助/举报/协议等入口标题不是热点事件，不能进入选题。
    private static func isPlatformEntryTitle(_ rawTitle: String, platformName: String = "") -> Bool {
        let title = rawTitle
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return true }
        let compact = normalize(title)
        let platformCompact = normalize(platformName)
        if !platformCompact.isEmpty {
            if compact == platformCompact { return true }
            for suffix in ["官网", "首页", "下载", "电脑版", "客户端", "登录", "注册"] {
                if compact == platformCompact + suffix || compact == platformName.lowercased() + suffix { return true }
            }
        }
        let lower = title.lowercased()
        if entryTitleFragments.contains(where: { lower.contains($0) }) { return true }
        let pattern = "^(抖音|快手|小红书|微信|视频号|微博|百度|今日头条|头条)\\s*[-—_｜|·:：]?\\s*(官网|首页|电脑版|客户端|下载|登录|注册|记录美好生活|发现好玩有趣的游戏|拥抱每一种生活|你的生活兴趣社区|帮助中心|使用帮助|法律声明|开放平台|创作者|电商|小店|营销|广告)"
        if title.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil { return true }
        return false
    }

    private static let boards: [Board] = [
        Board(id: "K7GdaMgdQy", platform: "douyin", name: "抖音", order: 0),
        Board(id: "L4MdA5ldxD", platform: "xiaohongshu", name: "小红书", order: 1),
        Board(id: "MZd7PrPerO", platform: "kuaishou", name: "快手", order: 2),
        Board(id: "WnBe01o371", platform: "wechat", name: "微信", order: 3),
        Board(id: "KqndgxeLl9", platform: "weibo", name: "微博", order: 4),
        Board(id: "Jb0vmloB1G", platform: "baidu", name: "百度", order: 5),
        Board(id: "x9ozB4KoXb", platform: "toutiao", name: "今日头条", order: 6)
    ]

    private static let toutiaoAPI = Board(id: "api-toutiao", platform: "toutiao", name: "今日头条", order: -2)
    private static let baiduAPI = Board(id: "api-baidu", platform: "baidu", name: "百度", order: -1)

    private static func formatHot(_ raw: String) -> String {
        let digits = raw.filter { "0123456789.".contains($0) }
        guard let value = Double(digits), value > 0 else { return raw }
        if value >= 100_000_000 {
            return String(format: "%.1f亿", value / 100_000_000)
        }
        if value >= 10_000 {
            return String(format: "%.1f万", value / 10_000)
        }
        return String(format: "%.0f", value)
    }

    private static func fetchToutiaoHot() async -> [RawItem] {
        guard let url = URL(string: "https://www.toutiao.com/hot-event/hot-board/?origin=toutiao_pc") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        var loaded: Data?
        if let pair = try? await directSession.data(for: request) {
            loaded = pair.0
        } else if let pair = try? await URLSession.shared.data(for: request) {
            loaded = pair.0
        }
        guard let data = loaded,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["data"] as? [[String: Any]] else { return [] }
        var items: [RawItem] = []
        for (index, entry) in list.enumerated() {
            guard let titleRaw = entry["Title"] as? String else { continue }
            let title = cleanHTML(titleRaw)
            guard title.count >= 4 else { continue }
            let hotRaw = entry["HotValue"] as? String ?? ""
            let link = entry["Url"] as? String ?? ""
            items.append(RawItem(
                board: toutiaoAPI,
                rank: index + 1,
                title: title,
                heat: formatHot(hotRaw),
                url: link
            ))
        }
        return items
    }

    private static func fetchBaiduHot() async -> [RawItem] {
        guard let url = URL(string: "https://top.baidu.com/board?tab=realtime") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36", forHTTPHeaderField: "User-Agent")
        var loaded: Data?
        if let pair = try? await directSession.data(for: request) {
            loaded = pair.0
        } else if let pair = try? await URLSession.shared.data(for: request) {
            loaded = pair.0
        }
        guard let data = loaded,
              let html = String(data: data, encoding: .utf8),
              let regex = try? NSRegularExpression(pattern: "<!--s-data:(.*?)-->", options: [.dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: html, range: NSRange(location: 0, length: (html as NSString).length)),
              let jsonData = (html as NSString).substring(with: match.range(at: 1)).data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else { return [] }

        var collected: [(query: String, score: String, url: String)] = []
        var seen = Set<String>()
        func walk(_ value: Any) {
            if let dict = value as? [String: Any] {
                if let query = dict["query"] as? String, !query.isEmpty {
                    let cleaned = cleanHTML(query)
                    if cleaned.count >= 4, seen.insert(cleaned).inserted {
                        let score: String
                        if let v = dict["hotScore"] as? String { score = v }
                        else if let v = dict["hotScore"] as? NSNumber { score = v.stringValue }
                        else { score = "" }
                        let link = dict["appUrl"] as? String ?? dict["rawUrl"] as? String ?? ""
                        collected.append((cleaned, score, link))
                    }
                }
                for child in dict.values { walk(child) }
            } else if let array = value as? [Any] {
                for child in array { walk(child) }
            }
        }
        walk(root)
        return collected.enumerated().map { index, item in
            RawItem(
                board: baiduAPI,
                rank: index + 1,
                title: item.query,
                heat: formatHot(item.score),
                url: item.url
            )
        }
    }

    private static let cacheLock = NSLock()
    private static var cachedRaw: [RawItem]?
    private static var cacheDate: Date?
    private static let cacheTTL: TimeInterval = 180

    private static func loadRawItems() async -> [RawItem] {
        cacheLock.lock()
        if let cachedRaw, !cachedRaw.isEmpty,
           let cacheDate, Date().timeIntervalSince(cacheDate) < cacheTTL {
            cacheLock.unlock()
            return cachedRaw
        }
        cacheLock.unlock()
        let raw: [RawItem] = await withTaskGroup(of: [RawItem].self) { group in
            for board in boards {
                group.addTask { await fetchBoard(board) }
            }
            group.addTask { await fetchToutiaoHot() }
            group.addTask { await fetchBaiduHot() }
            var result: [RawItem] = []
            for await list in group {
                result.append(contentsOf: list)
            }
            return result
        }
        if !raw.isEmpty {
            cacheLock.lock()
            cachedRaw = raw
            cacheDate = Date()
            cacheLock.unlock()
        }
        return raw
    }

    private static let directSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 28
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    private static func normalize(_ value: String) -> String {
        value.lowercased()
            .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[，,。！!？?：:；;、\\-—_|｜（）()【】\\[\\]“”\"'·]", with: "", options: .regularExpression)
    }

    private static func decodeEntities(_ value: String) -> String {
        var text = value
        let named: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"),
            ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">")
        ]
        for (key, replacement) in named {
            text = text.replacingOccurrences(of: key, with: replacement)
        }
        if let regex = try? NSRegularExpression(pattern: "&#(x?[0-9a-fA-F]+);") {
            let original = text as NSString
            var result = ""
            var cursor = 0
            for match in regex.matches(in: text, range: NSRange(location: 0, length: original.length)) {
                result += original.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
                let raw = original.substring(with: match.range(at: 1))
                let value: UInt32?
                if raw.lowercased().hasPrefix("x") {
                    value = UInt32(raw.dropFirst(), radix: 16)
                } else {
                    value = UInt32(raw)
                }
                if let value, let scalar = UnicodeScalar(value) {
                    result.append(Character(scalar))
                }
                cursor = match.range.location + match.range.length
            }
            result += original.substring(from: cursor)
            text = result
        }
        return text
    }

    private static func cleanHTML(_ raw: String) -> String {
        let stripped = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let decoded = decodeEntities(stripped)
        return decoded
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func firstGroup(in text: String, pattern: String, group: Int = 1) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return nil
        }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > group else { return nil }
        return ns.substring(with: match.range(at: group))
    }

    private static func heatValue(_ raw: String) -> Double {
        var text = raw
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ",", with: "")
        var multiplier = 1.0
        if text.contains("亿") {
            multiplier = 100_000_000
            text = text.replacingOccurrences(of: "亿", with: "")
        } else if text.contains("万") {
            multiplier = 10_000
            text = text.replacingOccurrences(of: "万", with: "")
        }
        let digits = text.filter { "0123456789.".contains($0) }
        return (Double(digits) ?? 0) * multiplier
    }

    private static func fetchBoard(_ board: Board) async -> [RawItem] {
        guard let url = URL(string: "https://tophub.today/n/\(board.id)") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")

        var loaded: Data?
        if let pair = try? await directSession.data(for: request) {
            loaded = pair.0
        } else if let pair = try? await URLSession.shared.data(for: request) {
            loaded = pair.0
        }
        guard let data = loaded,
              let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .unicode) else {
            return []
        }
        guard let rowRegex = try? NSRegularExpression(
            pattern: "<tr[^>]*>(.*?)</tr>",
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else { return [] }

        let ns = html as NSString
        var items: [RawItem] = []
        let rows = rowRegex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        for (index, match) in rows.enumerated() {
            guard match.numberOfRanges > 1 else { continue }
            let row = ns.substring(with: match.range(at: 1))
            guard let titleRaw = firstGroup(in: row, pattern: "<td[^>]*>\\s*<a[^>]*>(.*?)</a>"),
                  case let title = cleanHTML(titleRaw),
                  title.count >= 4 else { continue }
            let heat = firstGroup(in: row, pattern: "<td[^>]*class=\"ws\"[^>]*>(.*?)</td>")
                .map(cleanHTML) ?? ""
            let href = firstGroup(in: row, pattern: "<a[^>]*href=\"([^\"]+)\"") ?? ""
            items.append(RawItem(
                board: board,
                rank: index + 1,
                title: title,
                heat: heat,
                url: decodeEntities(href)
            ))
        }
        return items
    }

    private static func fetchWebFallback(directions: [String], range: String, limit: Int, excluding: Set<String> = []) async -> [HotTopicItem] {
        let rangeLabel = range == "today" ? "今天 今日" : "本周 最近7天"
        var collected: [HotTopicItem] = []
        var seen = Set<String>()
        for direction in directions.prefix(3) {
            let results = await WebSearch.search("\(direction) 热点 热榜 \(rangeLabel)", limit: max(limit, 8))
            for result in results {
                let title = result.title
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard title.count >= 4 else { continue }
                guard !isPlatformEntryTitle(title) else { continue }
                let genericFragments = ["百度百科", "维基百科", "汉语词语", "词语解释", "的意思", "知乎", "汉典"]
                guard !genericFragments.contains(where: { title.contains($0) }) else { continue }
                let key = normalize(title)
                guard key.count >= 3, !excluding.contains(key), seen.insert(key).inserted else { continue }
                collected.append(HotTopicItem(
                    id: "web-\(collected.count + 1)-\(abs(key.hashValue))",
                    platform: "web",
                    platformName: direction,
                    title: title,
                    snippet: String(result.snippet.prefix(140)),
                    url: result.url
                ))
                if collected.count >= limit { return collected }
            }
        }
        return collected
    }

    /// 抓取公开热榜，按指定方向筛选最热内容；不要求与律师行业相关，最多返回 limit 条。
    public static func fetch(directions: [String], range: String, limit: Int, excluding: [String] = []) async -> [HotTopicItem] {
        let effectiveLimit = min(max(limit, 1), 20)
        let selectedDirections = directions.isEmpty ? ["社会新闻"] : directions
        let raw = await loadRawItems()

        var candidates: [Candidate] = []
        var seen = Set<String>()
        for item in raw {
            let key = normalize(item.title)
            guard key.count >= 3 else { continue }
            guard !isPlatformEntryTitle(item.title, platformName: item.board.name) else { continue }
            guard let score = HotTopicDirection.matchScore(title: item.title, directions: selectedDirections) else {
                continue
            }
            if let existing = candidates.firstIndex(where: { $0.key == key }) {
                if score > candidates[existing].score {
                    candidates[existing] = Candidate(raw: item, score: score, key: key)
                }
            } else if seen.insert(key).inserted {
                candidates.append(Candidate(raw: item, score: score, key: key))
            }
        }

        candidates.sort { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if lhs.raw.heatValue != rhs.raw.heatValue { return lhs.raw.heatValue > rhs.raw.heatValue }
            if lhs.raw.board.order != rhs.raw.board.order { return lhs.raw.board.order < rhs.raw.board.order }
            return lhs.raw.rank < rhs.raw.rank
        }

        let excludedKeys = Set(excluding.map(normalize))
        let fresh = candidates.filter { !excludedKeys.contains($0.key) }
        var chosen = Array((fresh.isEmpty ? candidates : fresh).prefix(effectiveLimit))
        if chosen.count < min(effectiveLimit, 3) {
            // 方向命中很少时，用公开热榜头部内容补足，但保持已命中的方向内容在前。
            let remaining = raw.sorted { lhs, rhs in
                if lhs.board.order != rhs.board.order { return lhs.board.order < rhs.board.order }
                return lhs.rank < rhs.rank
            }
            for item in remaining {
                let key = normalize(item.title)
                guard key.count >= 3, !excludedKeys.contains(key), seen.insert(key).inserted else { continue }
                guard !isPlatformEntryTitle(item.title, platformName: item.board.name) else { continue }
                chosen.append(Candidate(raw: item, score: 0, key: key))
                if chosen.count >= min(effectiveLimit, 8) { break }
            }
        }

        if chosen.isEmpty {
            let fallback = await fetchWebFallback(directions: selectedDirections, range: range, limit: effectiveLimit, excluding: excludedKeys)
            if !fallback.isEmpty { return fallback }
        }

        return chosen.prefix(effectiveLimit).enumerated().map { index, item in
            HotTopicItem(
                id: "\(index + 1)-\(item.raw.board.platform)-\(abs(item.key.hashValue))",
                platform: item.raw.board.platform,
                platformName: item.raw.board.name,
                title: item.raw.title,
                snippet: item.raw.snippet,
                url: item.raw.url
            )
        }
    }
}
