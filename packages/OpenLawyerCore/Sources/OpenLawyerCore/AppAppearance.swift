import Foundation

/// 应用外观偏好：浅色 / 深色 / 跟随系统。
/// 偏好仅保存在当前设备，避免把界面习惯同步到另一台设备。
public enum AppAppearance: String, CaseIterable, Codable, Sendable, Identifiable {
    case light
    case dark
    case system

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色模式"
        case .dark: return "深色模式"
        }
    }

    public var detail: String {
        switch self {
        case .system: return "跟随系统外观自动切换"
        case .light: return "明亮背景，适合白天和强光环境"
        case .dark: return "深色背景，适合夜间和长时间阅读"
        }
    }

    public var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
}

public enum AppearanceStore {
    public static let key = "openlawyer.appearance"

    public static func load(defaults: UserDefaults = .standard) -> AppAppearance {
        guard let raw = defaults.string(forKey: key),
              let value = AppAppearance(rawValue: raw) else {
            // 未设置过外观时保持原有深色工作台，升级后界面不突然变化。
            return .dark
        }
        return value
    }

    public static func save(_ appearance: AppAppearance, defaults: UserDefaults = .standard) {
        defaults.set(appearance.rawValue, forKey: key)
    }
}
