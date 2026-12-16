import SwiftUI
import OpenLawyerCore

// MARK: - Edit contact

struct EditContactSheet: View {
    let contact: Contact
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var company: String
    @State private var phone: String
    @State private var wechat: String
    @State private var email: String
    @State private var type: String
    @State private var stage: String
    @State private var source: String
    @State private var tags: String
    @State private var note: String
    @State private var cycleDays: Int

    private let types = ["个人客户", "企业客户", "同行", "其他"]
    private let stages = ["潜在客户", "在谈", "在办", "已结案", "长期维护"]

    init(contact: Contact) {
        self.contact = contact
        _name = State(initialValue: contact.name)
        _company = State(initialValue: contact.company)
        _phone = State(initialValue: contact.phone)
        _wechat = State(initialValue: contact.wechat)
        _email = State(initialValue: contact.email)
        _type = State(initialValue: contact.type)
        _stage = State(initialValue: contact.stage.isEmpty ? "潜在客户" : contact.stage)
        _source = State(initialValue: contact.source)
        _tags = State(initialValue: contact.tags)
        _note = State(initialValue: contact.note)
        _cycleDays = State(initialValue: max(1, contact.followupCycleDays))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("编辑客户 · \(contact.name)")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)

            HStack(spacing: 12) {
                LabeledInput(label: "姓名", text: $name, placeholder: "张伟")
                LabeledInput(label: "公司", text: $company, placeholder: "杭州某科技有限公司")
            }

            HStack(spacing: 12) {
                LabeledInput(label: "电话", text: $phone, placeholder: "138-0000-0000")
                LabeledInput(label: "微信", text: $wechat, placeholder: "微信号")
            }

            LabeledInput(label: "邮箱", text: $email, placeholder: "name@example.com")

            Divider().overlay(Theme.border)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("客户类型")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $type) {
                        ForEach(types, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("客户阶段")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $stage) {
                        ForEach(stages, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("维护周期（天）")
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.secondary)
                HStack(spacing: 8) {
                    TextField("30", value: $cycleDays, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                    Stepper("", value: $cycleDays, in: 1...3650, step: 1)
                        .labelsHidden()
                    Text("天")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                    Spacer()
                    Text("下次维护 \(nextFollowupText)")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }
            }

            LabeledInput(label: "来源", text: $source, placeholder: "手动录入")
            LabeledInput(label: "标签（逗号分隔）", text: $tags, placeholder: "企业顾问, 合同纠纷")
            LabeledTextEditor(label: "备注", text: $note, placeholder: "背景、诉求、下一步…", height: 80)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("保存") {
                    var updated = contact
                    updated.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    updated.company = company.trimmingCharacters(in: .whitespaces)
                    updated.phone = phone.trimmingCharacters(in: .whitespaces)
                    updated.wechat = wechat.trimmingCharacters(in: .whitespaces)
                    updated.email = email.trimmingCharacters(in: .whitespaces)
                    updated.type = type
                    updated.stage = stage
                    updated.source = source
                    updated.tags = tags
                    updated.note = note
                    updated.followupCycleDays = max(1, min(cycleDays, 3650))
                    let base = updated.lastContactAt ?? updated.createdAt
                    updated.nextFollowupAt = Calendar.current.date(byAdding: .day, value: updated.followupCycleDays, to: base)
                    app.updateContact(updated)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 600)
        .background(Theme.bg)
    }

    private var nextFollowupText: String {
        let base = contact.lastContactAt ?? contact.createdAt
        guard let next = Calendar.current.date(byAdding: .day, value: max(1, cycleDays), to: base) else { return "—" }
        return next.formatted(.dateTime.year().month().day())
    }
}

// MARK: - Record contact

struct RecordContactSheet: View {
    let contact: Contact
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var note = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("记录联系 · \(contact.name)")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text("会刷新最近联系时间，并按每 \(contact.followupCycleDays) 天自动顺延下次维护日期。")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.muted)

            LabeledTextEditor(label: "沟通内容", text: $note, placeholder: "电话沟通了合同履行进度，对方下周提供对账单…", height: 100)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("记录并顺延") {
                    app.recordContact(contact, note: note.trimmingCharacters(in: .whitespacesAndNewlines))
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(20)
        .frame(width: 480)
        .background(Theme.bg)
    }
}

// MARK: - Add matter

struct AddMatterSheet: View {
    let contact: Contact?
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var contactID: String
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

    init(contact: Contact?) {
        self.contact = contact
        _contactID = State(initialValue: contact?.id ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("新增事项")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            if app.contacts.isEmpty {
                EmptyHint(symbol: "person.2", title: "先新增客户", detail: "事项必须归属到一位客户")
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("所属客户")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $contactID) {
                        ForEach(app.contacts) { item in
                            Text(item.company.isEmpty ? item.name : "\(item.name) · \(item.company)")
                                .tag(item.id)
                        }
                    }
                    .labelsHidden()
                    .onAppear {
                        if contactID.isEmpty { contactID = contact?.id ?? app.contacts.first?.id ?? "" }
                    }
                }

                HStack(spacing: 12) {
                    LabeledInput(label: "事项名称", text: $title, placeholder: "张伟劳动仲裁")
                    VStack(alignment: .leading, spacing: 6) {
                        Text("类型")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.secondary)
                        Picker("", selection: $category) {
                            ForEach(categories, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                    }
                }

                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("阶段")
                            .font(.system(size: 10.5))
                            .foregroundStyle(Theme.secondary)
                        Picker("", selection: $stage) {
                            ForEach(stages, id: \.self) { Text($0).tag($0) }
                        }
                        .labelsHidden()
                    }
                    LabeledInput(label: "受理机构", text: $court, placeholder: "杭州市劳动人事争议仲裁委员会")
                    LabeledInput(label: "案号", text: $caseNo, placeholder: "（2026）浙01民终…")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Toggle("设置关键期限", isOn: $hasDeadline)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                    if hasDeadline {
                        DatePicker("关键期限", selection: $deadline, displayedComponents: [.date, .hourAndMinute])
                            .datePickerStyle(.compact)
                            .font(.system(size: 11))
                    }
                }

                LabeledTextEditor(label: "事项摘要", text: $summary, placeholder: "诉求、争议焦点、下一步…", height: 84)
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("建立事项") {
                    let matter = Matter(
                        contactId: contactID,
                        title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                        category: category,
                        stage: stage,
                        status: stage == "已结案" ? "closed" : "active",
                        court: court,
                        caseNo: caseNo,
                        summary: summary,
                        nextDeadlineAt: hasDeadline ? deadline : nil
                    )
                    app.addMatter(matter)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(contactID.isEmpty || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 620)
        .background(Theme.bg)
    }
}

// MARK: - Event editor

struct EventEditorSheet: View {
    let existing: WorkEvent?
    let defaultDate: Date
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var detail: String
    @State private var kind: String
    @State private var start: Date
    @State private var end: Date
    @State private var location: String
    @State private var contactID: String
    @State private var matterID: String

    private let kinds: [(String, String)] = [
        ("client", "客户 / 面谈 / 开庭"),
        ("schedule", "日程"),
        ("document", "文书 / 期限"),
        ("content", "内容")
    ]

    init(existing: WorkEvent?, defaultDate: Date) {
        self.existing = existing
        self.defaultDate = defaultDate
        if let existing {
            _title = State(initialValue: existing.title)
            _detail = State(initialValue: existing.detail)
            _kind = State(initialValue: existing.kind)
            _start = State(initialValue: existing.start)
            _end = State(initialValue: existing.end)
            _location = State(initialValue: existing.location)
            _contactID = State(initialValue: existing.contactId)
            _matterID = State(initialValue: existing.matterId)
        } else {
            let calendar = Calendar.current
            let base = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: defaultDate) ?? defaultDate
            _title = State(initialValue: "")
            _detail = State(initialValue: "")
            _kind = State(initialValue: "client")
            _start = State(initialValue: base)
            _end = State(initialValue: base.addingTimeInterval(3600))
            _location = State(initialValue: "")
            _contactID = State(initialValue: "")
            _matterID = State(initialValue: "")
        }
    }

    private var contactMatters: [Matter] {
        app.matters.filter { contactID.isEmpty || $0.contactId == contactID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(existing == nil ? "新建日程" : "编辑日程")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            LabeledInput(label: "标题", text: $title, placeholder: "和张先生面谈合同纠纷")
            LabeledTextEditor(label: "备注", text: $detail, placeholder: "需要准备的材料、地点、要点…", height: 70)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("类型")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $kind) {
                        ForEach(kinds, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden()
                }
                LabeledInput(label: "地点 / 方式", text: $location, placeholder: "律所会议室 / 线上")
            }

            HStack(spacing: 12) {
                DatePicker("开始", selection: $start, displayedComponents: [.date, .hourAndMinute])
                    .font(.system(size: 11))
                DatePicker("结束", selection: $end, displayedComponents: [.date, .hourAndMinute])
                    .font(.system(size: 11))
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("关联客户")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $contactID) {
                        Text("不关联").tag("")
                        ForEach(app.contacts) { item in
                            Text(item.name).tag(item.id)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: contactID) { _, _ in
                        if !matterID.isEmpty, !contactMatters.contains(where: { $0.id == matterID }) {
                            matterID = ""
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("关联事项")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $matterID) {
                        Text("不关联").tag("")
                        ForEach(contactMatters) { item in
                            Text(item.title).tag(item.id)
                        }
                    }
                    .labelsHidden()
                }
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button(existing == nil ? "加入日历" : "保存") {
                    let safeEnd = end > start ? end : start.addingTimeInterval(3600)
                    if var updated = existing {
                        updated.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.detail = detail
                        updated.kind = kind
                        updated.start = start
                        updated.end = safeEnd
                        updated.location = location
                        updated.contactId = contactID
                        updated.matterId = matterID
                        app.updateEvent(updated)
                    } else {
                        app.addEvent(WorkEvent(
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            detail: detail,
                            kind: kind,
                            assistantId: "schedule",
                            start: start,
                            end: safeEnd,
                            contactId: contactID,
                            matterId: matterID,
                            status: "scheduled",
                            location: location,
                            source: "manual"
                        ))
                    }
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 620)
        .background(Theme.bg)
    }
}
