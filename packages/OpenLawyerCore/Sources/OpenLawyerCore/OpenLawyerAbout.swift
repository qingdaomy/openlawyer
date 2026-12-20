import Foundation

/// 软件「关于」信息集中配置，Mac / iOS 共用；后续补充介绍只需修改这里（Android 同步修改 AboutInfo.kt）。
public enum OpenLawyerAbout {
    public static let appName = "OpenLawyer"
    public static let version = "0.1.0"
    public static let licenseName = "Apache License 2.0"
    public static let authors = "Ross.Wang & Orik.Wang"
    public static let location = "Tsingdao, China"
    public static let gitURLString = "https://github.com/qingdaomy/openlawyer"
    public static let licenseURLString = "https://github.com/qingdaomy/openlawyer/blob/main/LICENSE"
    public static let introTitle = "本地优先的律师 AI 工作台"
    public static let intro = "以客户、事项、日历与交付物为主线，AI 助理作为统一执行层；模型配置、敏感数据与工作文件都留在律师自己掌控的本机。"
    public static let footerNote = "更多介绍后续补充"
}
