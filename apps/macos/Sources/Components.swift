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

struct TagChip: View {
    let text: String
    var tint: Color = Theme.secondary

    var body: some View {
        Text(text)
            .font(.mono(10))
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
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.text)
            Text(label)
                .font(.system(size: 13.5, weight: .medium))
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
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                Text(section.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 0)
            }
            Text(section.body)
                .font(.system(size: 13.5))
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

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 26, weight: .light))
                .foregroundStyle(Theme.muted)
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.secondary)
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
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
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            if let trailing {
                trailing
            }
        }
    }
}

struct TrustPill: View {
    let level: TrustLevel

    var body: some View {
        Text(level.label)
            .font(.mono(10))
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
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.secondary)

            Group {
                if secure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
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
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.secondary)

            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                }
                TextEditor(text: $text)
                    .font(.system(size: 12.5))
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

