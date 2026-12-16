import SwiftUI
import AppKit
import OpenLawyerCore

struct InspectorView: View {
    @EnvironmentObject var app: AppState
    @State private var showEmail = false
    @State private var showActivity = false
    @State private var showProposal = false
    @State private var showEdit = false
    @State private var showRecord = false
    @State private var showAddMatter = false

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
        .sheet(isPresented: $showEmail) {
            if let contact = app.selectedContact {
                SendEmailSheet(contact: contact)
                    .environmentObject(app)
            }
        }
        .sheet(isPresented: $showActivity) {
            if let contact = app.selectedContact {
                AddClientActivitySheet(contact: contact)
                    .environmentObject(app)
            }
        }
        .sheet(isPresented: $showProposal) {
            if let contact = app.selectedContact {
                ClientProposalSheet(contact: contact)
                    .environmentObject(app)
            }
        }
        .sheet(isPresented: $showEdit) {
            if let contact = app.selectedContact {
                EditContactSheet(contact: contact)
                    .environmentObject(app)
            }
        }
        .sheet(isPresented: $showRecord) {
            if let contact = app.selectedContact {
                RecordContactSheet(contact: contact)
                    .environmentObject(app)
            }
        }
        .sheet(isPresented: $showAddMatter) {
            AddMatterSheet(contact: app.selectedContact)
                .environmentObject(app)
        }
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
                detailRow("阶段", contact.stage)
                detailRow("维护", "每 \(contact.followupCycleDays) 天")
                detailRow("上次联系", contact.effectiveLastContact.formatted(date: .abbreviated, time: .omitted))
                detailRow("下次维护", nextFollowupText(contact))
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

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Button("编辑") { showEdit = true }
                            .buttonStyle(GhostButtonStyle())
                        Button("已联系") { showRecord = true }
                            .buttonStyle(PrimaryButtonStyle())
                        Button("记录") { showActivity = true }
                            .buttonStyle(GhostButtonStyle())
                    }
                    HStack(spacing: 8) {
                        Button("发送邮件") { showEmail = true }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(contact.email.isEmpty)
                        Button("方案") { showProposal = true }
                            .buttonStyle(GhostButtonStyle())
                        Button("复制微信") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(contact.wechat, forType: .string)
                            app.showToast("微信号已复制")
                        }
                        .buttonStyle(GhostButtonStyle())
                        Button("删除") { app.deleteContact(contact) }
                            .buttonStyle(DangerButtonStyle())
                    }
                }

                if contact.email.isEmpty {
                    Text("这位客户还没有邮箱地址，先补充后再发送。")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.amber)
                }

                Divider().overlay(Theme.border)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("事项")
                            .font(.mono(9))
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        Button("＋ 新增") { showAddMatter = true }
                            .font(.system(size: 10))
                            .buttonStyle(.plain)
                            .foregroundStyle(Theme.accent)
                    }
                    let items = app.matters.filter { $0.contactId == contact.id }
                    if items.isEmpty {
                        Text("还没有事项")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                    } else {
                        ForEach(items) { matter in
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(matter.title)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(Theme.text)
                                    Spacer(minLength: 0)
                                    Button(matter.isActive ? "结案" : "重开") {
                                        var updated = matter
                                        if updated.isActive {
                                            updated.status = "closed"
                                            updated.stage = "已结案"
                                            updated.closedAt = Date()
                                        } else {
                                            updated.status = "active"
                                            updated.stage = "在办"
                                            updated.closedAt = nil
                                        }
                                        app.updateMatter(updated)
                                    }
                                    .font(.system(size: 9))
                                    .buttonStyle(.plain)
                                    .foregroundStyle(Theme.accent)
                                }
                                HStack(spacing: 6) {
                                    Text("\(matter.category) · \(matter.stage)")
                                        .font(.mono(8.5))
                                        .foregroundStyle(Theme.secondary)
                                    if let deadline = matter.nextDeadlineAt {
                                        Text("期限 \(deadline.formatted(.dateTime.month().day()))")
                                            .font(.mono(8.5))
                                            .foregroundStyle(deadline < Date() ? Theme.red : Theme.amber)
                                    }
                                }
                                if !matter.summary.isEmpty {
                                    Text(matter.summary)
                                        .font(.system(size: 10))
                                        .foregroundStyle(Theme.secondary)
                                        .lineLimit(2)
                                }
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
                        }
                    }
                }

                Divider().overlay(Theme.border)

                VStack(alignment: .leading, spacing: 8) {
                    Text("客户时间线")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)

                    let activities = (try? app.store.activities(for: contact.id)) ?? []
                    if activities.isEmpty {
                        Text("还没有记录")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                    } else {
                        ForEach(Array(activities.prefix(12))) { activity in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: activitySymbol(activity.kind))
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.accent)
                                    .frame(width: 16, height: 16)
                                    .background(Circle().fill(Theme.accent.opacity(0.12)))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(activity.title)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(Theme.text)
                                    if !activity.detail.isEmpty {
                                        Text(activity.detail)
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.secondary)
                                            .lineLimit(2)
                                    }
                                    Text(activity.createdAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.mono(8))
                                        .foregroundStyle(Theme.muted)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        } else {
            EmptyHint(symbol: "person.crop.circle", title: "未选择客户",
                      detail: "在左侧列表中选择一位客户")
        }
    }

    private func nextFollowupText(_ contact: Contact) -> String {
        guard let next = contact.nextFollowupAt else { return "—" }
        let date = next.formatted(date: .abbreviated, time: .omitted)
        if contact.isFollowupDue { return "\(date) · 已到期" }
        return date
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

                detailRow("正在做", assistant.currentTask.isEmpty ? "待命中" : assistant.currentTask)
                detailRow("接下来", assistant.nextTask.isEmpty ? "等待你的指令" : assistant.nextTask)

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
        case "client": return ["客户档案", "维护周期", "跟进稿", "交付管理"]
        case "document": return ["风格卡", "交付配方", "文书出稿", "法条校验"]
        case "schedule": return ["日历与预约", "冲突检测", "期限管理", "今日安排"]
        case "intel": return ["法规检索", "案例梳理", "跟踪与转选题"]
        default: return []
        }
    }

    // MARK: - Overview

    private var overview: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                if let avatar = ProfileStore.loadAvatar() {
                    Image(nsImage: avatar)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 40, height: 40)
                        .clipShape(Circle())
                } else {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                        .overlay(
                            Image(systemName: "sparkles")
                                .font(.system(size: 16))
                                .foregroundStyle(Theme.accent)
                        )
                        .frame(width: 40, height: 40)
                }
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

    private func activitySymbol(_ kind: String) -> String {
        switch kind {
        case "email": return "envelope"
        case "call": return "phone"
        case "meeting": return "person.2"
        case "delivery": return "doc.text"
        case "document": return "doc.text"
        case "consult": return "bubble.left"
        case "court": return "building.columns"
        default: return "note.text"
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


struct SendEmailSheet: View {
    let contact: Contact
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var subject = ""
    @State private var messageBody = ""
    @State private var selectedDocuments: Set<String> = []
    @State private var status = ""
    @State private var sending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("发送邮件 · \(contact.name)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(contact.email.isEmpty ? "这位客户还没有邮箱地址" : "收件人：\(contact.email)")
                        .font(.system(size: 10))
                        .foregroundStyle(contact.email.isEmpty ? Theme.amber : Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            LabeledInput(label: "主题", text: $subject, placeholder: "关于您的案件材料")
            LabeledTextEditor(label: "正文", text: $messageBody, placeholder: "王先生您好，附件是……", height: 120)

            VStack(alignment: .leading, spacing: 6) {
                Text("附件（来自知识库）")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.secondary)

                if app.documents.isEmpty {
                    Text("知识库还没有文档")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(app.documents) { document in
                                Toggle(isOn: Binding(
                                    get: { selectedDocuments.contains(document.id) },
                                    set: { isOn in
                                        if isOn { selectedDocuments.insert(document.id) }
                                        else { selectedDocuments.remove(document.id) }
                                    }
                                )) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(document.title)
                                            .font(.system(size: 11))
                                            .foregroundStyle(Theme.text)
                                        Text(document.type)
                                            .font(.mono(8))
                                            .foregroundStyle(Theme.muted)
                                    }
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    .frame(maxHeight: 110)
                }
            }

            if !status.isEmpty {
                Text(status)
                    .font(.system(size: 10))
                    .foregroundStyle(status.contains("失败") ? Theme.red : Theme.green)
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button(sending ? "发送中…" : "发送邮件") {
                    send()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(sending || contact.email.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 560)
        .background(Theme.bg)
    }

    private func send() {
        guard let account = EmailAccountStore.load(), account.isValid else {
            status = "请先在 设置 → 邮件 绑定邮箱"
            return
        }

        let attachments = app.documents
            .filter { selectedDocuments.contains($0.id) }
            .map { (name: "\($0.title).txt", data: Data($0.body.utf8)) }

        sending = true
        do {
            try EmailSender.send(
                account: account,
                to: contact.email,
                subject: subject.isEmpty ? "来自 \(app.settings.lawyerName) 的资料" : subject,
                body: messageBody,
                attachments: attachments
            )
            try? app.store.addActivity(ClientActivity(
                contactId: contact.id,
                kind: "email",
                title: "发送邮件：\(subject.isEmpty ? "资料" : subject)",
                detail: "附件 \(attachments.count) 个"
            ))
            app.reload()
            app.toast = "邮件已发送"
            dismiss()
        } catch {
            sending = false
            status = "发送失败：\(error.localizedDescription)"
        }
    }
}

struct AddClientActivitySheet: View {
    let contact: Contact
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var kind = "consult"
    @State private var title = ""
    @State private var detail = ""

    private let kinds: [(String, String)] = [
        ("consult", "咨询"),
        ("document", "文书 / 合同"),
        ("email", "邮件"),
        ("meeting", "面谈"),
        ("call", "电话"),
        ("court", "开庭"),
        ("delivery", "交付"),
        ("note", "其他")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("记录客户服务 · \(contact.name)")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text("每一次咨询、合同、邮件、面谈和交付都会进入客户时间线。")
                .font(.system(size: 10))
                .foregroundStyle(Theme.muted)

            Picker("类型", selection: $kind) {
                ForEach(kinds, id: \.0) { item in
                    Text(item.1).tag(item.0)
                }
            }
            .pickerStyle(.segmented)

            TextField("事项，例如：房屋租赁合同审查", text: $title)
                .textFieldStyle(.roundedBorder)

            TextEditor(text: $detail)
                .font(.system(size: 11.5))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 120)
                .background(Theme.panel)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1)
                )

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("保存记录") {
                    app.logClientActivity(
                        contactID: contact.id,
                        kind: kind,
                        title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                        detail: detail
                    )
                    app.showToast("已记录到客户时间线")
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
        .background(Theme.bg)
    }
}
