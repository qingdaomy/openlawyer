import SwiftUI
import OpenLawyerCore

struct AssistantAvatar: View {
    let assistant: Assistant
    var size: CGFloat = 34

    var tint: Color {
        switch assistant.roleKey {
        case "chief": return Theme.accent
        case "content": return Theme.amber
        case "client": return Theme.green
        case "document": return Theme.purple
        case "schedule": return Theme.teal
        case "intel": return Theme.red
        default: return Theme.secondary
        }
    }

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(tint.opacity(0.16))
            .overlay(
                Image(systemName: assistant.symbol)
                    .scaledFont(size: size * 0.42, weight: .medium)
                    .foregroundStyle(tint)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .stroke(tint.opacity(0.28), lineWidth: 1)
            )
            .frame(width: size, height: size)
    }
}

struct TagChip: View {
    let text: String
    var tint: Color = Theme.secondary

    var body: some View {
        Text(text)
            .scaledMono(10)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(tint.opacity(0.12))
            )
            .foregroundStyle(tint)
    }
}

struct StatCard: View {
    let value: String
    let label: String
    let symbol: String
    var tint: Color = Theme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol)
                .scaledFont(size: 16, weight: .medium)
                .foregroundStyle(tint)
            Text(value)
                .scaledFont(size: 30, weight: .semibold, design: .rounded)
                .foregroundStyle(Theme.text)
            Text(label)
                .scaledFont(size: 13.5, weight: .medium)
                .foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(padding: 16)
    }
}

struct SectionCard: View {
    let section: BriefSection

    var tint: Color {
        switch section.kind {
        case "schedule": return Theme.teal
        case "approval": return Theme.amber
        case "lead": return Theme.green
        case "intel": return Theme.red
        case "content": return Theme.accent
        case "goal": return Theme.purple
        default: return Theme.secondary
        }
    }

    var symbol: String {
        switch section.kind {
        case "schedule": return "calendar"
        case "approval": return "checkmark.shield"
        case "lead": return "person.badge.plus"
        case "intel": return "antenna.radiowaves.left.and.right"
        case "content": return "play.rectangle"
        case "goal": return "target"
        default: return "doc.text"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(tint)
                Text(section.title)
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 0)
            }
            Text(section.body)
                .scaledFont(size: 13.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(5)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .panel(padding: 16)
        .cardHover()
    }
}

struct EmptyHint: View {
    let symbol: String
    let title: String
    let detail: String
    var compact: Bool = false

    var body: some View {
        VStack(spacing: compact ? 6 : 10) {
            Image(systemName: symbol)
                .scaledFont(size: compact ? 21 : 26, weight: .light)
                .foregroundStyle(Theme.muted)
            Text(title)
                .scaledFont(size: compact ? 12 : 13, weight: .medium)
                .foregroundStyle(Theme.secondary)
            Text(detail)
                .scaledFont(size: compact ? 10 : 11)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 14 : 34)
    }
}

struct PageHeader: View {
    let title: String
    let subtitle: String
    var trailing: AnyView?

    init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = nil
    }

    init<T: View>(title: String, subtitle: String, @ViewBuilder trailing: () -> T) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = AnyView(trailing())
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .scaledFont(size: 24, weight: .semibold)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(subtitle)
                    .scaledFont(size: 12.5)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let trailing {
                trailing
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }
}

struct TrustPill: View {
    let level: TrustLevel

    var body: some View {
        Text(level.label)
            .scaledMono(10)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill((level == .assist ? Theme.accent : Theme.green).opacity(0.14))
            )
            .foregroundStyle(level == .assist ? Theme.accent : Theme.green)
    }
}

struct LabeledInput: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var secure: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.secondary)

            Group {
                if secure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .scaledFont(size: 12.5)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
        }
    }
}

struct LabeledTextEditor: View {
    let label: String
    @Binding var text: String
    var placeholder: String = ""
    var height: CGFloat = 90

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.secondary)

            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .scaledFont(size: 12.5)
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                }
                TextEditor(text: $text)
                    .scaledFont(size: 12.5)
                    .foregroundStyle(Theme.text)
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
            }
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Theme.bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
        }
    }
}

