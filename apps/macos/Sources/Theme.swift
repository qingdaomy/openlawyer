import SwiftUI
import AppKit
import OpenLawyerCore

private extension NSColor {
    convenience init(themeHex hex: UInt32, alpha: Double = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: CGFloat(alpha)
        )
    }
}

private func adaptiveThemeColor(light: UInt32, dark: UInt32, alpha: Double = 1) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return NSColor(themeHex: isDark ? dark : light, alpha: alpha)
    })
}

extension AppAppearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
}

enum Theme {
    static let bg = adaptiveThemeColor(light: 0xF4F5F8, dark: 0x0C0D10)
    static let sidebar = adaptiveThemeColor(light: 0xEDEFF3, dark: 0x101216)
    static let panel = adaptiveThemeColor(light: 0xFFFFFF, dark: 0x15181E)
    static let panelAlt = adaptiveThemeColor(light: 0xF1F3F7, dark: 0x1A1E26)
    static let border = adaptiveThemeColor(light: 0xDDE2EA, dark: 0x242A34)
    static let text = adaptiveThemeColor(light: 0x161A22, dark: 0xE7EAF0)
    static let secondary = adaptiveThemeColor(light: 0x4E5A6B, dark: 0x8D95A5)
    static let muted = adaptiveThemeColor(light: 0x6F7A8C, dark: 0x5C6474)
    static let accent = adaptiveThemeColor(light: 0x4A5FD6, dark: 0x8B9DFF)
    static let accentSoft = adaptiveThemeColor(light: 0x4A5FD6, dark: 0x8B9DFF, alpha: 0.14)
    static let onAccent = adaptiveThemeColor(light: 0xFFFFFF, dark: 0x0B0D12)
    static let codeBackground = adaptiveThemeColor(light: 0xF1F3F7, dark: 0x0A0C10)
    static let green = adaptiveThemeColor(light: 0x1F8F5F, dark: 0x6FD39A)
    static let amber = adaptiveThemeColor(light: 0xB37414, dark: 0xE3B341)
    static let red = adaptiveThemeColor(light: 0xCF4038, dark: 0xF0736A)
    static let teal = adaptiveThemeColor(light: 0x1A8A84, dark: 0x5FC8C2)
    static let purple = adaptiveThemeColor(light: 0x7356CC, dark: 0xB49BFF)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

extension Font {
    static func mono(_ size: CGFloat) -> Font {
        .system(size: size, design: .monospaced)
    }
}

private struct PanelModifier: ViewModifier {
    var padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }
}

extension View {
    func panel(padding: CGFloat = 16) -> some View {
        modifier(PanelModifier(padding: padding))
    }

    func cardHover() -> some View {
        modifier(HoverModifier())
    }
}

private struct HoverModifier: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(hovering ? Theme.accent.opacity(0.35) : Color.clear, lineWidth: 1)
            )
            .onHover { hovering = $0 }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(size: 13, weight: .semibold)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.accent.opacity(configuration.isPressed ? 0.78 : 1))
            )
            .foregroundStyle(Theme.onAccent)
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(size: 13, weight: .medium)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(configuration.isPressed ? Theme.panelAlt : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
            .foregroundStyle(Theme.text)
    }
}

struct DangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(size: 12, weight: .medium)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.red.opacity(configuration.isPressed ? 0.28 : 0.14))
            )
            .foregroundStyle(Theme.red)
    }
}
