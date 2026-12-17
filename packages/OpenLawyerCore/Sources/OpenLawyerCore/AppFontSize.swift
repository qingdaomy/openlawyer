import Foundation

/// 工作台字体尺寸偏好：标准 / +20% / +40% / +60% / +80%。
/// 偏好仅保存在当前设备，不同步到其他设备。
public enum AppFontSize: String, CaseIterable, Codable, Sendable, Identifiable {
    case standard
    case plus20
    case plus40
    case plus60
    case plus80

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .standard: return "标准"
        case .plus20: return "+20%"
        case .plus40: return "+40%"
        case .plus60: return "+60%"
        case .plus80: return "+80%"
        }
    }

    public var detail: String {
        switch self {
        case .standard: return "默认字号"
        case .plus20: return "放大 20%"
        case .plus40: return "放大 40%"
        case .plus60: return "放大 60%"
        case .plus80: return "放大 80%"
        }
    }

    /// 字号缩放系数（标准为 1.0）。
    public var scale: Double {
        switch self {
        case .standard: return 1.0
        case .plus20: return 1.2
        case .plus40: return 1.4
        case .plus60: return 1.6
        case .plus80: return 1.8
        }
    }

    public var symbol: String {
        switch self {
        case .standard: return "textformat.size.smaller"
        case .plus20: return "textformat.size"
        case .plus40: return "textformat.size"
        case .plus60: return "textformat.size.larger"
        case .plus80: return "textformat.size.larger"
        }
    }
}

public enum FontSizeStore {
    public static let key = "openlawyer.font_size"

    public static func load(defaults: UserDefaults = .standard) -> AppFontSize {
        guard let raw = defaults.string(forKey: key),
              let value = AppFontSize(rawValue: raw) else {
            return .standard
        }
        return value
    }

    public static func save(_ fontSize: AppFontSize, defaults: UserDefaults = .standard) {
        defaults.set(fontSize.rawValue, forKey: key)
    }
}
