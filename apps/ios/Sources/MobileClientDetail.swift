import SwiftUI
import OpenLawyerCore

struct MobileClientDetail: View {
    let contact: Contact
    @EnvironmentObject var state: MobileState
    @State private var activities: [ClientActivity] = []
    @State private var loading = false
    @State private var showRecord = false
    @State private var recordNote = ""
    @State private var showAddMatter = false

    private var current: Contact {
        state.contacts.first { $0.id == contact.id } ?? contact
    }

    var body: some View {
        List {
            Section("客户") {
                infoRow("姓名", current.name)
                infoRow("公司", current.displayCompany)
                infoRow("类型", current.type)
                infoRow("阶段", current.stage)
                infoRow("维护周期", "每 \(current.followupCycleDays) 天")
                infoRow("上次联系", current.effectiveLastContact.formatted(date: .abbreviated, time: .omitted))
                infoRow("下次维护", current.nextFollowupAt.map {
                    $0.formatted(date: .abbreviated, time: .omitted) + (current.isFollowupDue ? " · 已到期" : "")
                } ?? "—")
                infoRow("电话", current.phone.isEmpty ? "未填写" : current.phone)
                infoRow("微信", current.wechat.isEmpty ? "未填写" : current.wechat)
                infoRow("邮箱", current.email.isEmpty ? "未填写 · 合同可下载 PDF" : current.email)
                if !current.tags.isEmpty {
                    infoRow("标签", current.tags)
                }
                if !current.note.isEmpty {
                    Text(current.note)
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.secondary)
                }
            }
            .listRowBackground(MTheme.panel)

            Section("快捷指令") {
                Button {
                    showRecord = true
                } label: {
                    Label("已联系 · 记录并顺延维护日期", systemImage: "phone.arrow.up.right")
                }
                Button {
                    send("给客户\(current.name)生成一份法律服务方案，先了解需求并给出服务目标、服务内容、交付物、响应机制、报价和下一步。")
                } label: {
                    Label("生成客户方案", systemImage: "doc.text.magnifyingglass")
                }
                Button {
                    send("帮我跟进客户\(current.name)：梳理最近沟通、待办事项和下一步回访建议。")
                } label: {
                    Label("跟进与回访", systemImage: "phone.arrow.up.right")
                }
            }
            .listRowBackground(MTheme.panel)

            Section {
                let items = state.matters(for: current.id)
                if items.isEmpty {
                    Text("还没有事项")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.muted)
                } else {
                    ForEach(items) { matter in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(matter.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(MTheme.text)
                                Spacer()
                                Text(matter.stage)
                                    .font(.mono(9))
                                    .foregroundStyle(matter.isActive ? MTheme.accent : MTheme.muted)
                            }
                            HStack(spacing: 6) {
                                Text(matter.category)
                                    .font(.mono(9))
                                    .foregroundStyle(MTheme.muted)
                                if let deadline = matter.nextDeadlineAt {
                                    Text("期限 \(deadline.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.mono(9))
                                        .foregroundStyle(deadline < Date() ? MTheme.red : MTheme.amber)
                                }
                            }
                            if !matter.summary.isEmpty {
                                Text(matter.summary)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(MTheme.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                Button {
                    showAddMatter = true
                } label: {
                    Label("新增事项", systemImage: "plus.circle")
                }
            } header: {
                Text("事项")
            }
            .listRowBackground(MTheme.panel)

            Section("服务日志") {
                if loading && activities.isEmpty {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("同步中…")
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.muted)
                    }
                } else if activities.isEmpty {
                    Text("还没有服务记录")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.muted)
                } else {
                    ForEach(activities) { activity in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: symbol(activity.kind))
                                .font(.system(size: 12))
                                .foregroundStyle(MTheme.accent)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(MTheme.accent.opacity(0.12)))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(activity.title)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(MTheme.text)
                                if !activity.detail.isEmpty {
                                    Text(activity.detail)
                                        .font(.system(size: 10))
                                        .foregroundStyle(MTheme.secondary)
                                }
                                Text(activity.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.mono(8))
                                    .foregroundStyle(MTheme.muted)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .listRowBackground(MTheme.panel)
        }
        .scrollContentBackground(.hidden)
        .background(MTheme.bg)
        .navigationTitle(current.name)
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
        .alert("记录联系 · \(current.name)", isPresented: $showRecord) {
            TextField("沟通内容（可选）", text: $recordNote)
            Button("记录并顺延") {
                state.recordContact(current, note: recordNote)
                recordNote = ""
            }
            Button("取消", role: .cancel) { recordNote = "" }
        } message: {
            Text("会按每 \(current.followupCycleDays) 天自动顺延下次维护日期")
        }
        .sheet(isPresented: $showAddMatter) {
            MobileAddMatterSheet(contact: current)
                .environmentObject(state)
        }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(MTheme.muted)
            Spacer()
            Text(value)
                .font(.system(size: 11))
                .foregroundStyle(MTheme.text)
                .multilineTextAlignment(.trailing)
        }
    }

    private func symbol(_ kind: String) -> String {
        switch kind {
        case "email": return "envelope"
        case "call": return "phone"
        case "meeting": return "person.2"
        case "document": return "doc.text"
        case "delivery": return "shippingbox"
        case "consult": return "bubble.left"
        case "court": return "building.columns"
        default: return "note.text"
        }
    }

    private func send(_ text: String) {
        state.send(text, contactId: contact.id)
        state.tab = .chat
    }

    private func load() async {
        guard let client = state.hubClient else { return }
        await MainActor.run { loading = true }
        do {
            let items = try await client.activities(contactId: contact.id)
            await MainActor.run {
                activities = items
                loading = false
            }
        } catch {
            await MainActor.run { loading = false }
        }
    }
}


struct MobileAddMatterSheet: View {
    let contact: Contact
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var category = "合同纠纷"
    @State private var stage = "在办"
    @State private var court = ""
    @State private var caseNo = ""
    @State private var hasDeadline = false
    @State private var deadline = Date().addingTimeInterval(7 * 86400)
    @State private var summary = ""

    private let categories = ["合同纠纷", "劳动争议", "婚姻家事", "刑事辩护", "公司法务", "知识产权", "房产纠纷", "债权债务", "侵权", "其他"]
    private let stages = ["咨询", "在谈", "在办", "待开庭", "已结案"]

    var body: some View {
        NavigationStack {
            Form {
                Section("事项") {
                    TextField("事项名称", text: $title)
                    Picker("类型", selection: $category) {
                        ForEach(categories, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("阶段", selection: $stage) {
                        ForEach(stages, id: \.self) { Text($0).tag($0) }
                    }
                }
                Section("案件信息") {
                    TextField("受理机构", text: $court)
                    TextField("案号", text: $caseNo)
                    Toggle("设置关键期限", isOn: $hasDeadline)
                    if hasDeadline {
                        DatePicker("关键期限", selection: $deadline, displayedComponents: [.date, .hourAndMinute])
                    }
                    TextField("事项摘要", text: $summary, axis: .vertical)
                        .lineLimit(2...5)
                }
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("新增事项 · \(contact.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let matter = Matter(
                            contactId: contact.id,
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            category: category,
                            stage: stage,
                            status: stage == "已结案" ? "closed" : "active",
                            court: court,
                            caseNo: caseNo,
                            summary: summary,
                            nextDeadlineAt: hasDeadline ? deadline : nil
                        )
                        state.saveMatter(matter)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
