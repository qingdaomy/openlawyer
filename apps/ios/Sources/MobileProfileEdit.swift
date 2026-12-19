import SwiftUI
import UIKit
import PhotosUI
import OpenLawyerCore

struct MobileProfileEdit: View {
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    @State private var lawyerName = ""
    @State private var firmName = ""
    @State private var practiceAreas: Set<String> = []
    @State private var avatarItem: PhotosPickerItem?
    @State private var loaded = false
    @State private var assistantNames: [String: String] = [:]

    private let areas = [
        "劳动纠纷", "婚姻家事", "公司商事", "刑事辩护",
        "知识产权", "房产纠纷", "债权债务", "交通事故",
        "继承", "行政诉讼", "企业顾问", "合规"
    ]

    var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    PhotosPicker(selection: $avatarItem, matching: .images) {
                        ZStack(alignment: .bottomTrailing) {
                            ZStack {
                                if let image = state.avatarImage {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Circle().fill(MTheme.accentSoft)
                                    Text(String((lawyerName.isEmpty ? "律" : lawyerName).prefix(1)))
                                        .scaledFont(size: 30, weight: .semibold)
                                        .foregroundStyle(MTheme.accent)
                                }
                            }
                            .frame(width: 88, height: 88)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(MTheme.border, lineWidth: 1))

                            ZStack {
                                Circle().fill(MTheme.accent)
                                Image(systemName: "arrow.up.right")
                                    .scaledFont(size: 10, weight: .bold)
                                    .foregroundStyle(MTheme.onAccent)
                            }
                            .frame(width: 26, height: 26)
                            .overlay(Circle().stroke(MTheme.bg, lineWidth: 2))
                        }
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            }

            Section("个人资料") {
                TextField("称呼", text: $lawyerName)
                TextField("律所 / 团队", text: $firmName)
                VStack(alignment: .leading, spacing: 7) {
                    Text("执业方向（可多选）")
                        .scaledFont(size: 11)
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
                                            .scaledFont(size: 8, weight: .bold)
                                    }
                                    Text(area)
                                        .scaledFont(size: 10)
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
                if state.assistants.isEmpty {
                    Text("连接 Mac 后会自动同步助理列表")
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.muted)
                } else {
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
            }
            .listRowBackground(MTheme.panel)
        }
        .scrollContentBackground(.hidden)
        .background(MTheme.bg)
        .navigationTitle("个人资料")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("保存") { save() }
            }
        }
        .onAppear(perform: load)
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

    private func load() {
        guard !loaded else { return }
        loaded = true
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

    private func save() {
        state.settings.lawyerName = lawyerName.trimmingCharacters(in: .whitespacesAndNewlines)
        state.settings.firmName = firmName.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = Array(practiceAreas).sorted()
        UserDefaults.standard.set(sorted, forKey: "openlawyer.practice_areas")
        state.settings.practiceAreas = sorted
        state.saveSettings()
        for assistant in state.assistants {
            let raw = (assistantNames[assistant.id] ?? assistant.name).trimmingCharacters(in: .whitespacesAndNewlines)
            if !raw.isEmpty, raw != assistant.name {
                state.renameAssistant(assistant, name: raw)
            }
        }
        dismiss()
    }
}
