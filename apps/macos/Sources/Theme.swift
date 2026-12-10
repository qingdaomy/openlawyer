import SwiftUI

enum Theme {
    static let bg = Color(hex: 0x0C0D10)
    static let sidebar = Color(hex: 0x101216)
    static let panel = Color(hex: 0x15181E)
    static let panelAlt = Color(hex: 0x1A1E26)
    static let border = Color(hex: 0x242A34)
    static let text = Color(hex: 0xE7EAF0)
    static let secondary = Color(hex: 0x8D95A5)
    static let muted = Color(hex: 0x5C6474)
    static let accent = Color(hex: 0x8B9DFF)
    static let accentSoft = Color(hex: 0x8B9DFF).opacity(0.14)
    static let green = Color(hex: 0x6FD39A)
    static let amber = Color(hex: 0xE3B341)
    static let red = Color(hex: 0xF0736A)
    static let teal = Color(hex: 0x5FC8C2)
    static let purple = Color(hex: 0xB49BFF)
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
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.accent.opacity(configuration.isPressed ? 0.78 : 1))
            )
            .foregroundStyle(Color(hex: 0x0B0D12))
    }
}

struct GhostButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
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
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.red.opacity(configuration.isPressed ? 0.28 : 0.14))
            )
            .foregroundStyle(Theme.red)
    }
}
