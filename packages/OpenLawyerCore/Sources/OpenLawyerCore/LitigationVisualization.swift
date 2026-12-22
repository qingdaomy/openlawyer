import Foundation

// MARK: - 新诉讼可视化模块（MiaoQichuan/new-litigation-visualization）

/// 上游诉讼可视化技能包的模块清单。技能包本身以 AGPL-3.0-only 发布，由律师按需从上游仓库安装到本机，
/// OpenLawyer 只负责入口、材料准备、脚本调度与成果归档，不将上游代码打包进 Apache-2.0 仓库。
public struct VisualizationModule: Identifiable, Hashable, Sendable {
    public let id: String          // V0 ... V8
    public let skillFolder: String // 上游 plugins/mqc-nlv/skills/<folder>
    public let title: String
    public let subtitle: String
    public let group: String
    public let symbol: String
    public let outputHint: String
    public let isEntry: Bool

    public init(
        id: String,
        skillFolder: String,
        title: String,
        subtitle: String,
        group: String,
        symbol: String,
        outputHint: String,
        isEntry: Bool = false
    ) {
        self.id = id
        self.skillFolder = skillFolder
        self.title = title
        self.subtitle = subtitle
        self.group = group
        self.symbol = symbol
        self.outputHint = outputHint
        self.isEntry = isEntry
    }
}

public enum LitigationVisualizationCatalog {
    public static let upstreamName = "新诉讼可视化"
    public static let upstreamAuthor = "缪奇川律师"
    public static let upstreamURL = "https://github.com/MiaoQichuan/new-litigation-visualization"
    public static let upstreamLicense = "AGPL-3.0-only"
    public static let pluginVersion = "3.1.0"

    /// 按办案顺序排列：先理清材料 → 出庭与交付 → 总控入口。
    public static let modules: [VisualizationModule] = [
        VisualizationModule(
            id: "V8",
            skillFolder: "mqc-fact-chronology-master",
            title: "案件看板大师",
            subtitle: "把各方材料拼成一条经过，日期、金额说法不一逐条并排留给律师裁决；可点击回溯原文。",
            group: "先理清材料",
            symbol: "rectangle.3.group.fill",
            outputHint: "单页案件看板 HTML + 事实底稿"
        ),
        VisualizationModule(
            id: "V2",
            skillFolder: "mqc-timeline-master",
            title: "时间轴大师",
            subtitle: "判决书、合同、流水、聊天记录 → 案件经过时间轴，附逐项溯源索引。",
            group: "先理清材料",
            symbol: "timeline.selection",
            outputHint: "SVG 时间轴 + 溯源索引"
        ),
        VisualizationModule(
            id: "V4",
            skillFolder: "mqc-chronicle-master",
            title: "大事记表大师",
            subtitle: "整套卷宗整理为 Word 大事记、Excel 母表、A4 简表，可按争点分组。",
            group: "先理清材料",
            symbol: "tablecells.fill",
            outputHint: "Word 大事记 + Excel 母表 + A4 简表"
        ),
        VisualizationModule(
            id: "V3",
            skillFolder: "mqc-legal-relation-master",
            title: "法律关系图大师",
            subtitle: "谁与谁、就什么标的、成立何种关系，输出关系图与出处索引。",
            group: "先理清材料",
            symbol: "point.3.connected.trianglepath.dotted",
            outputHint: "SVG 法律关系图 + 出处索引"
        ),
        VisualizationModule(
            id: "V1",
            skillFolder: "mqc-litigation-visual-redraw",
            title: "诉讼可视化重画",
            subtitle: "把手绘图、截图或已有图重画为可交卷宗的规范图，白描一档可交法院。",
            group: "出庭与交付",
            symbol: "pencil.and.ruler.fill",
            outputHint: "SVG / PPTX / PNG"
        ),
        VisualizationModule(
            id: "V5",
            skillFolder: "mqc-trial-confrontation-master",
            title: "庭审对抗图大师",
            subtitle: "谁主张什么、对方怎么抗辩、法院审查什么，输出三栏对抗图与 Excel 分析表。",
            group: "出庭与交付",
            symbol: "arrow.left.arrow.right.square.fill",
            outputHint: "对抗图 + Excel 分析表"
        ),
        VisualizationModule(
            id: "V6",
            skillFolder: "mqc-legal-chart-master",
            title: "法律图表大师",
            subtitle: "判决结果、案由、金额、流水等一组数据，画成标题数字可算出的统计图。",
            group: "出庭与交付",
            symbol: "chart.pie.fill",
            outputHint: "统计图 SVG / 可编辑 PPTX"
        ),
        VisualizationModule(
            id: "V7",
            skillFolder: "mqc-legal-courseware-master",
            title: "法律课件大师",
            subtitle: "把 V1–V6 的图排进课件页，配结论、读图要点与法条，导出可编辑 PPTX。",
            group: "出庭与交付",
            symbol: "rectangle.on.rectangle.angled",
            outputHint: "可编辑 PPTX 课件"
        ),
        VisualizationModule(
            id: "V0",
            skillFolder: "mqc-spec-engine",
            title: "出图方案助手",
            subtitle: "不确定用哪个？说出给谁看、想表达什么，先出一份出图方案（推荐模块、取舍清单与红线清单），再一键生成。",
            group: "快速开始",
            symbol: "sparkles",
            outputHint: "出图方案 + 底稿 + 红线清单",
            isEntry: true
        )
    ]

    public static func module(id: String) -> VisualizationModule? {
        modules.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
    }

    public static let groups: [String] = ["总控入口", "先理清材料", "出庭与交付"]

    public static func modules(in group: String) -> [VisualizationModule] {
        modules.filter { $0.group == group }
    }
}

