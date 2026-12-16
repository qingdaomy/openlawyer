import SwiftUI
import OpenLawyerCore

struct MobileMe: View {
    @EnvironmentObject var state: MobileState

    @State private var lawyerName = ""
    @State private var firmName = ""
    @State private var practiceAreas: Set<String> = Set(
        UserDefaults.standard.stringArray(forKey: "openlawyer.practice_areas")
        ?? UserDefaults.standard.string(forKey: "practiceArea").map { [$0] }
        ?? []
    )
    @State private var assistantNames: [String: String] = [:]

    private let areas = [
        "劳动纠纷", "婚姻家事", "公司商事", "刑事辩护",
        "知识产权", "房产纠纷", "债权债务", "交通事故",
        "继承", "行政诉讼", "企业顾问", "合规"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(MTheme.accentSoft)
                            Text(String((lawyerName.isEmpty ? "律" : lawyerName).prefix(1)))
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(MTheme.accent)
                        }
                        .frame(width: 54, height: 54)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(lawyerName.isEmpty ? "律师" : lawyerName)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(MTheme.text)
                            Text(firmName.isEmpty ? "未填写律所" : firmName)
                                .font(.system(size: 11))
                                .foregroundStyle(MTheme.secondary)
                            Text(practiceAreas.isEmpty ? "未选择执业方向" : practiceAreas.sorted().joined(separator: " · "))
                                .font(.system(size: 9))
                                .foregroundStyle(MTheme.purple)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                }
                .listRowBackground(MTheme.panel)

                Section("个人资料") {
                    TextField("称呼", text: $lawyerName)
                    TextField("律所 / 团队", text: $firmName)
                    VStack(alignment: .leading, spacing: 7) {
                        Text("执业方向（可多选）")
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.secondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 6)], spacing: 6) {
                            ForEach(areas, id: \.self) { area in
                                Button {
                                    if practiceAreas.contains(area) {
                                        practiceAreas.remove(area)
                                    } else {
                                        practiceAreas.insert(area)
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        if practiceAreas.contains(area) {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 8, weight: .bold))
                                        }
                                        Text(area)
                                            .font(.system(size: 10))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .frame(maxWidth: .infinity)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(practiceAreas.contains(area) ? MTheme.accent.opacity(0.16) : MTheme.panelAlt)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(practiceAreas.contains(area) ? MTheme.accent.opacity(0.4) : MTheme.border, lineWidth: 1)
                                    )
                                    .foregroundStyle(practiceAreas.contains(area) ? MTheme.text : MTheme.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .listRowBackground(MTheme.panel)

                Section("我的助理") {
                    ForEach(state.assistants) { assistant in
                        HStack(spacing: 10) {
                            MAvatar(assistant: assistant, size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                TextField("助理名字", text: Binding(
                                    get: { assistantNames[assistant.id] ?? assistant.name },
                                    set: { assistantNames[assistant.id] = $0 }
                                ))
                                .font(.system(size: 12, weight: .medium))
                                Text(roleTitle(assistant.roleKey))
                                    .font(.system(size: 9))
                                    .foregroundStyle(MTheme.muted)
                            }
                        }
                    }
                }
                .listRowBackground(MTheme.panel)

                Section("律师工作") {
                    NavigationLink {
                        MobileDeliverables()
                            .environmentObject(state)
                    } label: {
                        Label("海报 / PPT / 对外 H5", systemImage: "square.stack.3d.up")
                    }
                    NavigationLink {
                        MobileKnowledge()
                            .environmentObject(state)
                    } label: {
                        Label("法律知识库", systemImage: "books.vertical")
                    }
                    NavigationLink {
                        MobileContracts()
                            .environmentObject(state)
                    } label: {
                        Label("合同配方与远程起草", systemImage: "doc.text")
                    }
                    NavigationLink {
                        MobileCalendarView()
                            .environmentObject(state)
                    } label: {
                        Label("日程与安排", systemImage: "calendar")
                    }
                    NavigationLink {
                        MobileClients()
                            .environmentObject(state)
                    } label: {
                        Label("客户与交付", systemImage: "person.2")
                    }
                    NavigationLink {
                        MobileSocialMetrics()
                            .environmentObject(state)
                    } label: {
                        Label("新媒体数据", systemImage: "chart.bar.xaxis")
                    }
                }
                .listRowBackground(MTheme.panel)

                Section("系统") {
                    NavigationLink {
                        MobileSettings()
                            .environmentObject(state)
                    } label: {
                        Label("设置", systemImage: "gearshape")
                    }
                    HStack {
                        Text("Mac Hub")
                        Spacer()
                        Text(state.hubConnected ? "已连接" : "未连接")
                            .foregroundStyle(state.hubConnected ? MTheme.green : MTheme.amber)
                    }
                    Text("OpenLawyer v0.1.0 · Apache-2.0")
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存") { save() }
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        lawyerName = state.settings.lawyerName
        firmName = state.settings.firmName
        practiceAreas = Set(
            UserDefaults.standard.stringArray(forKey: "openlawyer.practice_areas")
            ?? state.settings.practiceAreas
            ?? UserDefaults.standard.string(forKey: "practiceArea").map { [$0] }
            ?? []
        )
        assistantNames = Dictionary(uniqueKeysWithValues: state.assistants.map { ($0.id, $0.name) })
    }

    private func save() {
        state.settings.lawyerName = lawyerName
        state.settings.firmName = firmName
        UserDefaults.standard.set(Array(practiceAreas).sorted(), forKey: "openlawyer.practice_areas")
        state.settings.practiceAreas = Array(practiceAreas).sorted()
        state.saveSettings()

        for assistant in state.assistants {
            let name = (assistantNames[assistant.id] ?? assistant.name)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty, name != assistant.name {
                state.renameAssistant(assistant, name: name)
            }
        }
    }

    private func roleTitle(_ key: String) -> String {
        switch key {
        case "chief": return "总控 · 调度与汇总"
        case "content": return "内容 · 选题、文案、成片、发布"
        case "client": return "客户 · 档案、维护周期、交付"
        case "document": return "文书 · 合同、意见、校验"
        case "schedule": return "日程 · 预约、期限、今日安排"
        case "intel": return "资讯 · 法规、案例、热点"
        default: return key
        }
    }
}
