import SwiftUI
import AppKit
import OpenLawyerCore

struct WorkbenchSmartSearchHero: View {
    @EnvironmentObject var app: AppState
    @Environment(\.fontScale) private var fontScale
    @State private var query = ""
    @State private var preferredAssistantID = "auto"
    @State private var isDropTargeted = false
    @FocusState private var focused: Bool

    private let suggestions: [(text: String, label: String, symbol: String)] = [
        ("帮我整理证据材料并生成案件时间轴", "证据阅卷", "doc.text.viewfinder"),
        ("查一下山东省近两年招摇撞骗罪的类似判决案例", "裁判文书网案例", "building.columns.fill"),
        ("帮我审查一份买卖合同的风险并给出修改建议", "合同审查", "signature"),
        ("生成今天的短视频选题", "今日选题", "sparkles"),
        ("查一下竞业限制相关法条", "查法条", "books.vertical.fill"),
        ("查看今日日程", "今日日程", "calendar")
    ]

    private var trimmed: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var selectedAssistantName: String {
        guard preferredAssistantID != "auto",
              let assistant = app.assistants.first(where: { $0.id == preferredAssistantID || $0.roleKey == preferredAssistantID }) else {
            return "法律AI员工"
        }
        return assistant.name
    }

    private var routePreview: SmartSearchRoute? {
        guard preferredAssistantID == "auto" else { return nil }
        return SmartSearchRouter.route(for: trimmed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if query.isEmpty {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("我是你的法律 AI 搭档，能搜会答、懂法律。可以在这里做任何事情，今天帮您做些什么？")
                                .scaledFont(size: 15.5, weight: .medium)
                                .foregroundStyle(Theme.secondary)
                                .lineSpacing(4)
                            Text("输入「@」调应用，「/」调技能～")
                                .scaledFont(size: 12)
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.top, 2)
                        .allowsHitTesting(false)
                    }

                    TextField("", text: $query, axis: .vertical)
                        .textFieldStyle(.plain)
                        .scaledFont(size: 15)
                        .foregroundStyle(Theme.text)
                        .lineSpacing(4)
                        .lineLimit(2...4)
                        .frame(minHeight: max(62, 62 * fontScale * 0.78), alignment: .topLeading)
                        .focused($focused)
                        .onSubmit { submit() }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 9) {
                        toolbarLeading
                        Spacer(minLength: 8)
                        toolbarStatus
                        toolbarAssistantMenu
                        toolbarSend
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 9) {
                            toolbarLeading
                            Spacer(minLength: 8)
                            toolbarSend
                        }
                        HStack(spacing: 8) {
                            toolbarStatus
                            Spacer(minLength: 6)
                            toolbarAssistantMenu
                        }
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Theme.accent.opacity(0.11),
                                Theme.panel,
                                Theme.panel
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isDropTargeted ? Theme.accent : Theme.accent.opacity(focused ? 0.5 : 0.28),
                        lineWidth: isDropTargeted || focused ? 1.5 : 1
                    )
            )
            .shadow(color: Theme.accent.opacity(0.12), radius: 18, y: 8)
            .onTapGesture { focused = true }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(suggestions, id: \.text) { item in
                        Button {
                            query = item.text
                            submit()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: item.symbol)
                                    .scaledFont(size: 9.5)
                                Text(item.label)
                                    .scaledFont(size: 10.5, weight: .medium)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(Theme.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Theme.panel))
                            .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    @ViewBuilder
    private var toolbarLeading: some View {
        Menu {
            Button {
                app.startNewChatTask(threadId: "group")
            } label: {
                Label("新任务对话", systemImage: "plus.bubble")
            }
            Button {
                app.openKnowledge("evidence")
            } label: {
                Label("证据阅卷", systemImage: "doc.text.viewfinder")
            }
            Button {
                app.openKnowledge("cases")
            } label: {
                Label("案例检索", systemImage: "building.columns.fill")
            }
        } label: {
            Image(systemName: "plus")
                .scaledFont(size: 14, weight: .semibold)
                .foregroundStyle(Theme.text)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.panelAlt))
                .overlay(Circle().stroke(Theme.border, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("更多入口")

        Menu {
            Button("技能库") { app.openKnowledge("skills") }
            Button("专家工作流") { app.openKnowledge("experts") }
            Button("合同起草") { app.openKnowledge("contracts") }
            Button("法规检索") { app.openKnowledge("laws") }
            Button("证据阅卷") { app.openKnowledge("evidence") }
            Button("案例检索") { app.openKnowledge("cases") }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .scaledFont(size: 11, weight: .medium)
                Text("技能&应用")
                    .scaledFont(size: 11.5, weight: .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt.opacity(0.9)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    @ViewBuilder
    private var toolbarStatus: some View {
        if preferredAssistantID != "auto" {
            HStack(spacing: 4) {
                Image(systemName: "person.fill")
                    .scaledFont(size: 9)
                Text("指定：\(selectedAssistantName)")
                    .scaledFont(size: 10, weight: .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.accent.opacity(0.12)))
            .fixedSize(horizontal: true, vertical: false)
        } else if let preview = routePreview {
            HStack(spacing: 4) {
                Image(systemName: "arrow.triangle.branch")
                    .scaledFont(size: 9)
                Text("识别为：\(preview.title)")
                    .scaledFont(size: 10, weight: .medium)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.accent.opacity(0.12)))
        } else {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .scaledFont(size: 9)
                Text("自动识别业务")
                    .scaledFont(size: 10, weight: .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule().fill(Theme.panelAlt.opacity(0.85)))
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var toolbarAssistantMenu: some View {
        Menu {
            Button("自动路由") { preferredAssistantID = "auto" }
            Divider()
            ForEach(app.assistants.filter(\.enabled)) { assistant in
                Button(assistant.name) { preferredAssistantID = assistant.id }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .scaledFont(size: 10)
                Text(selectedAssistantName)
                    .scaledFont(size: 11.5, weight: .medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .scaledFont(size: 8, weight: .semibold)
            }
            .foregroundStyle(Theme.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var toolbarSend: some View {
        Button {
            submit()
        } label: {
            Image(systemName: "arrow.up")
                .scaledFont(size: 13, weight: .bold)
                .foregroundStyle(trimmed.isEmpty ? Theme.muted : Theme.onAccent)
                .frame(width: 34, height: 34)
                .background(Circle().fill(trimmed.isEmpty ? Theme.panelAlt : Theme.accent))
        }
        .buttonStyle(.plain)
        .disabled(trimmed.isEmpty)
        .keyboardShortcut(.return, modifiers: .command)
        .help("开始处理（⌘↩）")
    }

    private func submit() {
        let text = trimmed
        guard !text.isEmpty else { return }
        query = ""
        focused = false
        app.executeSmartSearch(text, preferredAssistantID: preferredAssistantID == "auto" ? nil : preferredAssistantID)
    }
}
