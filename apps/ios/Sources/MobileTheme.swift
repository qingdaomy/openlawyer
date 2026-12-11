import SwiftUI
import OpenLawyerCore

enum MTheme {
    static let bg = Color(hex: 0x0C0D10)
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

struct MCard: ViewModifier {
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(MTheme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(MTheme.border, lineWidth: 1)
            )
    }
}

extension View {
    func mCard(padding: CGFloat = 14) -> some View {
        modifier(MCard(padding: padding))
    }
}

struct MStat: View {
    let value: String
    let label: String
    let symbol: String
    var tint: Color = MTheme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(MTheme.text)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(MTheme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 12)
    }
}

struct MChip: View {
    let text: String
    var tint: Color = MTheme.secondary

    var body: some View {
        Text(text)
            .font(.mono(9))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(tint.opacity(0.13))
            )
            .foregroundStyle(tint)
    }
}

struct MAvatar: View {
    let assistant: Assistant
    var size: CGFloat = 30

    var tint: Color {
        switch assistant.roleKey {
        case "chief": return MTheme.accent
        case "content": return MTheme.amber
        case "client": return MTheme.green
        case "document": return MTheme.purple
        case "schedule": return MTheme.teal
        case "intel": return MTheme.red
        default: return MTheme.secondary
        }
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(tint.opacity(0.16))
            .overlay(
                Image(systemName: assistant.symbol)
                    .font(.system(size: size * 0.42, weight: .medium))
                    .foregroundStyle(tint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .stroke(tint.opacity(0.28), lineWidth: 1)
            )
            .frame(width: size, height: size)
    }
}

struct MSectionCard: View {
    let section: BriefSection

    var tint: Color {
        switch section.kind {
        case "schedule": return MTheme.teal
        case "approval": return MTheme.amber
        case "lead": return MTheme.green
        case "intel": return MTheme.red
        case "content": return MTheme.accent
        case "goal": return MTheme.purple
        default: return MTheme.secondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(tint).frame(width: 5, height: 5)
                Text(section.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(MTheme.muted)
            }
            Text(section.body)
                .font(.system(size: 12))
                .foregroundStyle(MTheme.secondary)
                .lineSpacing(4)
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mCard(padding: 12)
    }
}

struct MobilePlatformLogo: View {
    let platform: String
    var size: CGFloat = 22

    private var asset: String? {
        switch platform {
        case "douyin": return "PlatformDouyin"
        case "wechat": return "PlatformChannels"
        case "xiaohongshu": return "PlatformXiaohongshu"
        case "kuaishou": return "PlatformKuaishou"
        default: return nil
        }
    }

    var body: some View {
        Group {
            if let asset {
                Image(asset)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Image(systemName: "play.rectangle")
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}
