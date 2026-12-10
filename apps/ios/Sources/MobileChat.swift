import SwiftUI
import OpenLawyerCore

struct MobileChat: View {
    @EnvironmentObject var state: MobileState
    @State private var input = ""

    private let quickPrompts = [
        "把张总的材料发过去",
        "今天讲调岗降薪",
        "约李娜周四面谈"
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let work = state.lastWork {
                    lastWorkStrip(work)
                }

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(state.messages) { message in
                                row(message)
                            }
                            if state.isThinking {
                                HStack(spacing: 7) {
                                    ProgressView().controlSize(.small)
                                    Text("助理正在处理…")
                                        .font(.system(size: 11))
                                        .foregroundStyle(MTheme.secondary)
                                }
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(14)
                    }
                    .onChange(of: state.messages.count) { _, _ in
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                    .onChange(of: state.isThinking) { _, _ in
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                    .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
                }

                composer
            }
            .background(MTheme.bg)
            .navigationTitle("对话")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func lastWorkStrip(_ work: (assistant: Assistant?, message: ChatMessage)) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if let assistant = work.assistant {
                MAvatar(assistant: assistant, size: 22)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("上一步 · \(work.assistant?.name ?? "助理")")
                    .font(.mono(9))
                    .foregroundStyle(MTheme.muted)
                Text(work.message.text.replacingOccurrences(of: "\n", with: " "))
                    .font(.system(size: 11))
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Text(work.message.createdAt.formatted(date: .omitted, time: .shortened))
                .font(.mono(9))
                .foregroundStyle(MTheme.muted)
                .padding(.top, 6)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(MTheme.panel)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(MTheme.border)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private func row(_ message: ChatMessage) -> some View {
        if message.role == "user" {
            HStack {
                Spacer(minLength: 40)
                Text(message.text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(MTheme.text)
                    .lineSpacing(4)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(MTheme.accent.opacity(0.17))
                    )
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                if let assistant = assistant(for: message) {
                    MAvatar(assistant: assistant, size: 24)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(assistant(for: message)?.name ?? "助理")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(MTheme.secondary)
                    Text(message.text)
                        .font(.system(size: 12.5))
                        .foregroundStyle(MTheme.text)
                        .lineSpacing(5)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(MTheme.panel)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(MTheme.border, lineWidth: 1)
                        )
                }
                Spacer(minLength: 30)
            }
        }
    }

    private func assistant(for message: ChatMessage) -> Assistant? {
        guard let id = message.assistantId else { return nil }
        return state.assistants.first { $0.id == id }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(quickPrompts, id: \.self) { prompt in
                        Button(prompt) { state.send(prompt) }
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(MTheme.panel))
                            .overlay(Capsule().stroke(MTheme.border, lineWidth: 1))
                            .disabled(state.isThinking)
                    }
                }
                .padding(.horizontal, 14)
            }

            HStack(spacing: 8) {
                TextField("告诉助理你要做什么…", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.system(size: 12.5))
                    .foregroundStyle(MTheme.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(MTheme.panel)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(MTheme.border, lineWidth: 1)
                    )

                Button {
                    let text = input
                    input = ""
                    state.send(text)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(hex: 0x0B0D12))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(MTheme.accent))
                }
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || state.isThinking)
                .opacity(input.trimmingCharacters(in: .whitespaces).isEmpty ? 0.45 : 1)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
        .padding(.top, 6)
        .background(MTheme.bg)
    }
}
