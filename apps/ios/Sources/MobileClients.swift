import SwiftUI
import OpenLawyerCore

struct MobileClients: View {
    @EnvironmentObject var state: MobileState
    @State private var showAdd = false
    @State private var query = ""

    private var filtered: [Contact] {
        guard !query.isEmpty else { return state.contacts }
        return state.contacts.filter {
            $0.name.localizedCaseInsensitiveContains(query)
            || $0.company.localizedCaseInsensitiveContains(query)
            || $0.tags.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered) { contact in
                    NavigationLink {
                        MobileClientDetail(contact: contact)
                            .environmentObject(state)
                    } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(contact.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(MTheme.text)
                            Text(contact.type)
                                .font(.mono(9))
                                .foregroundStyle(MTheme.muted)
                        }
                        Text(contact.displayCompany)
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.secondary)
                        HStack(spacing: 5) {
                            ForEach(contact.tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.prefix(3), id: \.self) { tag in
                                MChip(text: tag, tint: MTheme.accent)
                            }
                        }
                        HStack(spacing: 8) {
                            Text(contact.stage)
                                .foregroundStyle(MTheme.accent)
                            Text("每 \(contact.followupCycleDays) 天维护")
                            if let next = contact.nextFollowupAt {
                                Text(contact.isFollowupDue ? "已到期" : next.formatted(date: .abbreviated, time: .omitted))
                                    .foregroundStyle(contact.isFollowupDue ? MTheme.amber : MTheme.muted)
                            }
                        }
                        .font(.mono(9))
                        .foregroundStyle(MTheme.muted)
                        .lineLimit(1)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(MTheme.panel)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .searchable(text: $query, prompt: "搜索姓名、公司、标签")
            .navigationTitle("客户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            MobileAddContactSheet()
                .environmentObject(state)
        }
    }
}

struct MobileAddContactSheet: View {
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var company = ""
    @State private var phone = ""
    @State private var wechat = ""
    @State private var email = ""
    @State private var tags = ""
    @State private var note = ""
    @State private var type = "个人客户"
    @State private var source = "手动录入"
    @State private var customSource = ""
    @State private var stage = "潜在客户"
    @State private var cycleDays = 30

    private let types = ["个人客户", "企业客户", "同行", "其他"]
    private let stages = ["潜在客户", "在谈", "在办", "已结案", "长期维护"]
    private let sources = ["手动录入", "电子名片扫码", "抖音内容", "转介绍", "线下活动", "公众号", "其他"]

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("姓名", text: $name)
                    TextField("公司", text: $company)
                    Picker("类型", selection: $type) {
                        ForEach(types, id: \.self) { Text($0).tag($0) }
                    }
                }
                Section("联系方式") {
                    TextField("电话", text: $phone)
                        .keyboardType(.phonePad)
                    TextField("微信", text: $wechat)
                    TextField("邮箱", text: $email)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("维护") {
                    Picker("客户阶段", selection: $stage) {
                        ForEach(stages, id: \.self) { Text($0).tag($0) }
                    }
                    Stepper("维护周期：每 \(cycleDays) 天", value: $cycleDays, in: 1...3650)
                }
                Section("来源") {
                    Picker("客户来源", selection: $source) {
                        ForEach(sources, id: \.self) { Text($0).tag($0) }
                    }
                    if source == "其他" {
                        TextField("自定义来源", text: $customSource)
                    }
                }
                Section("标签与备注") {
                    TextField("标签，逗号分隔", text: $tags)
                    TextField("备注", text: $note, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("新增客户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        state.addContact(Contact(
                            name: name,
                            company: company,
                            phone: phone,
                            wechat: wechat,
                            email: email,
                            type: type,
                            tags: tags,
                            source: source == "其他"
                                ? (customSource.trimmingCharacters(in: .whitespaces).isEmpty ? "其他" : customSource)
                                : source,
                            note: note,
                            stage: stage,
                            followupCycleDays: max(1, cycleDays)
                        ))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
