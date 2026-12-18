import SwiftUI
import UIKit
import PhotosUI
import OpenLawyerCore

struct MobileMe: View {
    @EnvironmentObject var state: MobileState

    @State private var assistantNames: [String: String] = [:]
    @State private var avatarItem: PhotosPickerItem?

    private var displayName: String {
        let trimmed = state.settings.lawyerName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "律师" : trimmed
    }

    private var displayFirm: String {
        let trimmed = state.settings.firmName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未填写律所" : trimmed
    }

    private var practiceAreas: [String] {
        (state.settings.practiceAreas
            ?? UserDefaults.standard.stringArray(forKey: "openlawyer.practice_areas")
            ?? []).sorted()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        PhotosPicker(selection: $avatarItem, matching: .images) {
                            ZStack {
                                if let image = state.avatarImage {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Circle()
                                        .fill(MTheme.accentSoft)
                                    Text(String(displayName.prefix(1)))
                                        .scaledFont(size: 22, weight: .semibold)
                                        .foregroundStyle(MTheme.accent)
                                }
                            }
                            .frame(width: 54, height: 54)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(MTheme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            MobileProfileEdit()
                                .environmentObject(state)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(displayName)
                                    .scaledFont(size: 16, weight: .semibold)
                                    .foregroundStyle(MTheme.text)
                                Text(displayFirm)
                                    .scaledFont(size: 11)
                                    .foregroundStyle(MTheme.secondary)
                                Text(practiceAreas.isEmpty ? "未选择执业方向" : practiceAreas.joined(separator: " · "))
                                    .scaledFont(size: 9)
                                    .foregroundStyle(MTheme.purple)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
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
                                .scaledFont(size: 12, weight: .medium)
                                Text(roleTitle(assistant.roleKey))
                                    .scaledFont(size: 9)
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
                        .scaledFont(size: 10)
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
            .task { await state.loadAvatarFromHub() }
            .onChange(of: avatarItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        await MainActor.run {
                            state.updateAvatar(image)
                            avatarItem = nil
                        }
                    }
                }
            }
        }
    }

    private func load() {
        assistantNames = Dictionary(uniqueKeysWithValues: state.assistants.map { ($0.id, $0.name) })
    }

    private func save() {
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
