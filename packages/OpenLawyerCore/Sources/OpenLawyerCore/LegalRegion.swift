import Foundation

public enum LegalRegionStatus: String, Codable, Hashable, Sendable {
    case supported = "已支持"
    case importable = "可导入"
    case planned = "规划中"
}

public struct LegalRegion: Codable, Hashable, Identifiable, Sendable {
    public var id: String { code }
    public var code: String
    public var name: String
    public var shortName: String
    public var flag: String
    public var legalSystem: String
    public var languages: String
    public var status: LegalRegionStatus
    public var sourceDescription: String
    public var importHint: String

    public init(code: String, name: String, shortName: String, flag: String, legalSystem: String, languages: String, status: LegalRegionStatus, sourceDescription: String, importHint: String) {
        self.code = code
        self.name = name
        self.shortName = shortName
        self.flag = flag
        self.legalSystem = legalSystem
        self.languages = languages
        self.status = status
        self.sourceDescription = sourceDescription
        self.importHint = importHint
    }
}

public enum LegalRegions {
    public static let userDefaultsKey = "openlawyer.legal_region"
    public static let defaultCode = "cn"

    public static let all: [LegalRegion] = [
        LegalRegion(
            code: "cn", name: "中国大陆", shortName: "中国大陆", flag: "🇨🇳",
            legalSystem: "中国特色社会主义法律体系（成文法为主）", languages: "中文",
            status: .supported,
            sourceDescription: "内置自建离线法规库（来源于 MIT 许可公开语料 + 支持律师手动导入官方 DOCX/TXT/JSONL）",
            importHint: "已支持：可直接使用离线法规库检索与法条核验。"
        ),
        LegalRegion(
            code: "hk", name: "中国香港特别行政区", shortName: "中国香港", flag: "🇭🇰",
            legalSystem: "普通法体系（香港成文法 + 判例法）", languages: "中文、英文",
            status: .importable,
            sourceDescription: "香港电子版法规（Hong Kong e-Legislation）及香港法院判例",
            importHint: "可导入：律师手动下载香港电子版法规 DOCX/HTML/TXT 或判例文本，使用 tools/legal-import 导入本地法域库；未导入前引用须标【待核实：需核对香港官方文本/判例】。"
        ),
        LegalRegion(
            code: "sg", name: "新加坡", shortName: "新加坡", flag: "🇸🇬",
            legalSystem: "普通法体系（新加坡成文法 + 判例法）", languages: "英文",
            status: .importable,
            sourceDescription: "Singapore Statutes Online 及新加坡法院判例",
            importHint: "可导入：手动下载新加坡法规/判例文本后导入；未导入前不得默认适用中国法。"
        ),
        LegalRegion(
            code: "my", name: "马来西亚", shortName: "马来西亚", flag: "🇲🇾",
            legalSystem: "普通法体系（联邦成文法 + 州法律 + 判例法）", languages: "马来文、英文",
            status: .importable,
            sourceDescription: "马来西亚联邦法律网站（Laws of Malaysia）及法院判例",
            importHint: "可导入：手动下载马来西亚联邦/州法规与判例后导入。"
        ),
        LegalRegion(
            code: "th", name: "泰国", shortName: "泰国", flag: "🇹🇭",
            legalSystem: "大陆法系（成文法为主）", languages: "泰文、英文",
            status: .importable,
            sourceDescription: "泰国政府公报、泰国法律数据库及法院判例",
            importHint: "可导入：手动下载泰国官方法规与判例文本后导入。"
        ),
        LegalRegion(
            code: "vn", name: "越南", shortName: "越南", flag: "🇻🇳",
            legalSystem: "社会主义法系（成文法为主）", languages: "越南文、英文",
            status: .importable,
            sourceDescription: "越南法律数据库（VBPL）及法院判例",
            importHint: "可导入：手动下载越南官方法规与判例文本后导入。"
        ),
        LegalRegion(
            code: "id", name: "印度尼西亚", shortName: "印度尼西亚", flag: "🇮🇩",
            legalSystem: "大陆法系（成文法为主，含伊斯兰法/习惯法因素）", languages: "印尼文、英文",
            status: .importable,
            sourceDescription: "印尼法律法规数据库（JDIH）及最高法院判例",
            importHint: "可导入：手动下载印尼官方法规与判例文本后导入。"
        ),
        LegalRegion(
            code: "ph", name: "菲律宾", shortName: "菲律宾", flag: "🇵🇭",
            legalSystem: "混合法系（大陆法 + 普通法）", languages: "英文、菲律宾文",
            status: .importable,
            sourceDescription: "菲律宾官方法律数据库（LawPhil/ChanRobles）及最高法院判例",
            importHint: "可导入：手动下载菲律宾官方法规与判例文本后导入。"
        ),
        LegalRegion(
            code: "jp", name: "日本", shortName: "日本", flag: "🇯🇵",
            legalSystem: "大陆法系（成文法为主）", languages: "日文",
            status: .importable,
            sourceDescription: "日本 e-Gov 法令检索及裁判所判例",
            importHint: "可导入：手动下载日本官方法令与判例文本后导入。"
        ),
        LegalRegion(
            code: "kr", name: "韩国", shortName: "韩国", flag: "🇰🇷",
            legalSystem: "大陆法系（成文法为主）", languages: "韩文",
            status: .importable,
            sourceDescription: "韩国国家法令信息中心及法院判例",
            importHint: "可导入：手动下载韩国官方法令与判例文本后导入。"
        ),
        LegalRegion(
            code: "ae", name: "阿联酋", shortName: "阿联酋", flag: "🇦🇪",
            legalSystem: "混合法系（大陆法 + 普通法自由区 + 伊斯兰法）", languages: "阿拉伯文、英文",
            status: .importable,
            sourceDescription: "阿联酋联邦法规、DIFC/ADGM 自由区法律与法院判例",
            importHint: "可导入：手动下载阿联酋联邦/自由区法规与判例文本后导入。"
        ),
        LegalRegion(
            code: "us", name: "美国", shortName: "美国", flag: "🇺🇸",
            legalSystem: "普通法体系（联邦法 + 州法 + 判例法）", languages: "英文",
            status: .importable,
            sourceDescription: "美国联邦法典（U.S. Code）、联邦法规（CFR）、各州法典与法院判例",
            importHint: "可导入：按联邦/州分别手动下载官方法规与判例文本后导入。"
        ),
        LegalRegion(
            code: "uk", name: "英国", shortName: "英国", flag: "🇬🇧",
            legalSystem: "普通法体系（成文法 + 普通法判例）", languages: "英文",
            status: .importable,
            sourceDescription: "legislation.gov.uk 及英国法院判例",
            importHint: "可导入：手动下载英国官方法规与判例文本后导入。"
        ),
        LegalRegion(
            code: "au", name: "澳大利亚", shortName: "澳大利亚", flag: "🇦🇺",
            legalSystem: "普通法体系（联邦法 + 州法 + 判例法）", languages: "英文",
            status: .importable,
            sourceDescription: "Federal Register of Legislation、各州法规与法院判例",
            importHint: "可导入：按联邦/州分别手动下载官方法规与判例文本后导入。"
        ),
        LegalRegion(
            code: "kh", name: "柬埔寨", shortName: "柬埔寨", flag: "🇰🇭",
            legalSystem: "大陆法系（成文法为主）", languages: "高棉文、英文",
            status: .planned,
            sourceDescription: "柬埔寨官方法规与法院判例",
            importHint: "规划中：后续支持导入与法域对齐。"
        ),
        LegalRegion(
            code: "la", name: "老挝", shortName: "老挝", flag: "🇱🇦",
            legalSystem: "社会主义法系（成文法为主）", languages: "老挝文、英文",
            status: .planned,
            sourceDescription: "老挝官方法规与法院判例",
            importHint: "规划中：后续支持导入与法域对齐。"
        ),
        LegalRegion(
            code: "mm", name: "缅甸", shortName: "缅甸", flag: "🇲🇲",
            legalSystem: "普通法与成文法混合", languages: "缅甸文、英文",
            status: .planned,
            sourceDescription: "缅甸官方法规与法院判例",
            importHint: "规划中：后续支持导入与法域对齐。"
        ),
        LegalRegion(
            code: "bn", name: "文莱", shortName: "文莱", flag: "🇧🇳",
            legalSystem: "普通法与伊斯兰法混合", languages: "马来文、英文",
            status: .planned,
            sourceDescription: "文莱官方法规与法院判例",
            importHint: "规划中：后续支持导入与法域对齐。"
        ),
        LegalRegion(
            code: "sa", name: "沙特阿拉伯", shortName: "沙特阿拉伯", flag: "🇸🇦",
            legalSystem: "大陆法/伊斯兰法混合（成文法持续扩张）", languages: "阿拉伯文、英文",
            status: .planned,
            sourceDescription: "沙特官方法规与法院判例",
            importHint: "规划中：后续支持导入与法域对齐。"
        )
    ]

    public static var supported: [LegalRegion] { all.filter { $0.status == .supported } }
    public static var importable: [LegalRegion] { all.filter { $0.status == .importable } }
    public static var planned: [LegalRegion] { all.filter { $0.status == .planned } }

    public static func region(code: String?) -> LegalRegion {
        let target = (code ?? defaultCode).lowercased()
        return all.first(where: { $0.code == target }) ?? all[0]
    }

    public static func region(nameOrCode raw: String) -> LegalRegion? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if value.isEmpty { return nil }
        return all.first(where: { $0.code == value || $0.name.lowercased() == value || $0.shortName.lowercased() == value })
    }

    public static var currentCode: String {
        let raw = UserDefaults.standard.string(forKey: userDefaultsKey) ?? defaultCode
        return region(code: raw).code
    }

    public static var current: LegalRegion { region(code: currentCode) }

    public static func setCurrentCode(_ code: String) {
        let normalized = region(code: code).code
        UserDefaults.standard.set(normalized, forKey: userDefaultsKey)
    }

    /// 案件办理 / 阅卷 / 文书起草 / 追问统一注入的法域对齐规则。
    public static func promptRule(code: String?) -> String {
        let region = region(code: code)
        if region.code == "cn" {
            return "本案适用法域：【中国大陆（中华人民共和国）】。只能适用中国大陆现行有效法律、司法解释与诉讼/非诉程序；引用法条须以中国大陆官方法律文本核对，无法确认的标【待核实：需核对官方法律文本】；不得混用香港、澳门、台湾地区或外国法律概念与程序。"
        }
        return """
        本案适用法域：【\(region.name)】（法系：\(region.legalSystem)；官方语言：\(region.languages)）。
        必须主动按该法域法律体系办理本案：
        1. 全部分析、证据规则、程序阶段、法律责任、文书结构与法律术语必须与该法域对齐，不得默认适用中国大陆法律，也不得把中国法概念（如中国民事诉讼程序、刑事诉讼法、行政复议、中国请求权基础表述等）直接套用到本案；如材料中出现中国法概念，应说明其在本法域案件中的对应/冲突/需当地律师确认。
        2. 涉及法条、判例、法院规则、时限、费用或主管机构时，只能依据材料或该法域本地法规库中已核验内容；无法确认当地法条/判例/程序时，必须明确标注【待核实：需核对\(region.name)官方法律文本或当地执业律师意见】，严禁编造或把中国法条当作当地法。
        3. 如案件同时涉及中国大陆与\(region.name)的跨境因素（合同准据法、管辖、承认与执行、送达取证等），必须分别列明两法域规则及冲突要点，不得将两者混为一体。
        4. 输出语言可沿用律师工作语言（默认简体中文），但关键法律术语需附\(region.name)官方语言原文（如英文/当地语言）以便当地律师核对；需要当地持牌律师出具正式意见或出庭的，应明确提示。
        """
    }

    public static func evidenceRequirementSuffix(code: String?) -> String {
        let region = region(code: code)
        if region.code == "cn" { return "" }
        return "\n【法域强制要求】\(region.name)（\(region.legalSystem)）案件：证据分类、证明标准、可采性/证据排除规则、程序节点与法律适用一律按\(region.name)法律体系分析；不得套用中国大陆刑事/民商事/行政程序或证据规则；无法确认当地规则时标【待核实：需核对\(region.name)官方法律文本或当地律师意见】。"
    }
}
