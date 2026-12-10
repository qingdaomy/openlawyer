import SwiftUI
import AppKit
import OpenLawyerCore

struct InspectorView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("上下文")
                .font(.mono(9))
                .foregroundStyle(Theme.muted)
                .padding(.top, 18)

            switch app.section {
            case .clients:
                contactDetail
            case .team:
                assistantDetail
            default:
                overview
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.sidebar)
    }

    // MARK: - Contact

    @ViewBuilder
    private var contactDetail: some View {
        if let contact = app.selectedContact {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Text(String(contact.name.prefix(1)))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(Theme.accentSoft))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(contact.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text(contact.type)
                            .font(.mono(9))
                            .foregroundStyle(Theme.muted)
                    }
                }

                detailRow("公司", contact.displayCompany)
                detailRow("电话", contact.phone.isEmpty ? "—" : contact.phone)
                detailRow("微信", contact.wechat.isEmpty ? "—" : contact.wechat)
                detailRow("邮箱", contact.email.isEmpty ? "—" : contact.email)
                detailRow("来源", contact.source)
                detailRow("加入", contact.createdAt.formatted(date: .abbreviated, time: .omitted))

                if !contact.tags.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("标签")
                            .font(.mono(9))
                            .foregroundStyle(Theme.muted)
                        HStack(spacing: 5) {
                            ForEach(contact.tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }, id: \.self) { tag in
                                TagChip(text: tag, tint: Theme.accent)
                            }
                        }
                    }
                }

                if !contact.note.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("备注")
                            .font(.mono(9))
                            .foregroundStyle(Theme.muted)
                        Text(contact.note)
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondary)
                            .lineSpacing(3)
                    }
                }

                Divider().overlay(Theme.border)

                HStack(spacing: 8) {
                    Button("复制微信") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(contact.wechat, forType: .string)
                        app.showToast("微信号已复制")
                    }
                    .buttonStyle(GhostButtonStyle())

                    Button("删除") { app.deleteContact(contact) }
                        .buttonStyle(DangerButtonStyle())
                }

                Text("客户时间线将在后续版本接入消息、邮件与交付记录。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
            }
        } else {
            EmptyHint(symbol: "person.crop.circle", title: "未选择客户",
                      detail: "在左侧列表中选择一位客户")
        }
    }

    private func detailRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.muted)
                .frame(width: 42, alignment: .leading)
            Text(value)
                .font(.system(size: 11))
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Assistant

    @ViewBuilder
    private var assistantDetail: some View {
        if let assistant = app.selectedAssistant {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    AssistantAvatar(assistant: assistant, size: 40)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(assistant.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text(assistant.tagline)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                    }
                }

                HStack {
                    TrustPill(level: assistant.trustLevel)
                    Spacer()
                    Text(assistant.enabled ? "运行中" : "已停用")
                        .font(.mono(9))
                        .foregroundStyle(assistant.enabled ? Theme.green : Theme.muted)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("能力")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                    ForEach(capabilities(for: assistant.roleKey), id: \.self) { item in
                        HStack(spacing: 6) {
                            Circle().fill(Theme.accent.opacity(0.6)).frame(width: 4, height: 4)
                            Text(item)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                }

                Button("与 \(assistant.name) 对话") {
                    app.section = .chat
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        } else {
            EmptyHint(symbol: "person.3", title: "未选择助理",
                      detail: "在团队页选择一位助理")
        }
    }

    private func capabilities(for role: String) -> [String] {
        switch role {
        case "chief": return ["理解意图", "拆解任务", "分派与交接", "汇总汇报"]
        case "content": return ["选题打分", "口播文案", "分镜与成片", "发布与回评"]
        case "client": return ["客户档案", "线索跟进", "交付管理", "回访提醒"]
        case "document": return ["风格卡", "交付配方", "文书出稿", "法条校验"]
        case "schedule": return ["日历与预约", "冲突检测", "提醒", "晨报/日终"]
        case "intel": return ["法规动态", "热门案件", "订阅词", "跟踪与转选题"]
        default: return []
        }
    }

    // MARK: - Overview

    private var overview: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accent.opacity(0.14))
                    .overlay(
                        Image(systemName: "sparkles")
                            .font(.system(size: 16))
                            .foregroundStyle(Theme.accent)
                    )
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.settings.lawyerName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(app.settings.firmName.isEmpty ? "本地工作区" : app.settings.firmName)
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }
            }

            Divider().overlay(Theme.border)

            detailRow("待审批", "\(app.pendingApprovals.count) 条")
            detailRow("客户", "\(app.contacts.count) 位")
            detailRow("文档", "\(app.documents.count) 份")
            detailRow("配方", "\(app.recipes.count) 个")

            Divider().overlay(Theme.border)

            VStack(alignment: .leading, spacing: 7) {
                Text("快捷动作")
                    .font(.mono(9))
                    .foregroundStyle(Theme.muted)
                quickButton("去对话", "bubble.left") { app.section = .chat }
                quickButton("看客户", "person.2") { app.section = .clients }
                quickButton("运行配方", "doc.text") { app.section = .knowledge }
                quickButton("看资讯", "antenna.radiowaves.left.and.right") { app.section = .content }
            }

            Spacer(minLength: 0)

            Text("数据保存在本机 · \(app.dbPath)")
                .font(.mono(8.5))
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
                .textSelection(.enabled)
        }
    }

    private func quickButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 10))
                Text(title)
                    .font(.system(size: 11))
                Spacer()
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(Theme.panel))
            .foregroundStyle(Theme.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
