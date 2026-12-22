import SwiftUI

enum MobileQuickEntryID: String, CaseIterable, Identifiable, Codable {
    case ask, clients, calendar, practice, knowledge, content, contracts, workDirectory, deliverables, metrics

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ask: return "问助理"
        case .clients: return "客户与事项"
        case .calendar: return "日历"
        case .practice: return "办案"
        case .knowledge: return "知识"
        case .content: return "内容发布"
        case .contracts: return "合同配方"
        case .workDirectory: return "Agent 工作目录"
        case .deliverables: return "交付物"
        case .metrics: return "新媒体数据"
        }
    }

    var symbol: String {
        switch self {
        case .ask: return "bubble.left.and.bubble.right.fill"
        case .clients: return "person.crop.rectangle.stack.fill"
        case .calendar: return "calendar"
        case .practice: return "briefcase.fill"
        case .knowledge: return "books.vertical.fill"
        case .content: return "play.rectangle.fill"
        case .contracts: return "doc.text.fill"
        case .workDirectory: return "folder.fill"
        case .deliverables: return "square.stack.3d.up.fill"
        case .metrics: return "chart.bar.xaxis"
        }
    }

    var tint: Color {
        switch self {
        case .ask: return MTheme.accent
        case .clients: return MTheme.green
        case .calendar: return MTheme.teal
        case .practice: return MTheme.accent
        case .knowledge: return MTheme.purple
        case .content: return MTheme.amber
        case .contracts: return MTheme.amber
        case .workDirectory: return MTheme.teal
        case .deliverables: return MTheme.red
        case .metrics: return MTheme.green
        }
    }

    static let defaultIDs: [MobileQuickEntryID] = [.ask, .clients, .calendar, .practice, .knowledge, .content]
}

enum MobileQuickEntryStore {
    private static let key = "openlawyer.mobile.quickEntries.v2"

    static func load() -> [MobileQuickEntryID] {
        guard let raw = UserDefaults.standard.stringArray(forKey: key) else {
            return MobileQuickEntryID.defaultIDs
        }
        let parsed = raw.compactMap { MobileQuickEntryID(rawValue: $0) }
        return parsed.isEmpty ? MobileQuickEntryID.defaultIDs : parsed
    }

    static func save(_ ids: [MobileQuickEntryID]) {
        UserDefaults.standard.set(ids.map(\.rawValue), forKey: key)
    }
}

struct MobileQuickEntryEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: [MobileQuickEntryID]

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    private func toggle(_ id: MobileQuickEntryID) {
        if let index = selection.firstIndex(of: id) {
            selection.remove(at: index)
        } else {
            selection.append(id)
        }
        MobileQuickEntryStore.save(selection)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("点击图标即可保留或添加常用入口，再次点击移除；顺序按你选择的先后排列。右侧「更多」按钮会始终保留。")
                        .scaledFont(size: 11.5)
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(3)

                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(MobileQuickEntryID.allCases) { entry in
                            let selected = selection.contains(entry)
                            Button {
                                toggle(entry)
                            } label: {
                                HStack(spacing: 9) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(entry.tint.opacity(selected ? 0.20 : 0.10))
                                        Image(systemName: entry.symbol)
                                            .scaledFont(size: 14, weight: .semibold)
                                            .foregroundStyle(entry.tint)
                                    }
                                    .frame(width: 34, height: 34)
                                    Text(entry.title)
                                        .scaledFont(size: 12.5, weight: selected ? .semibold : .medium)
                                        .foregroundStyle(selected ? MTheme.text : MTheme.secondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                    Spacer(minLength: 2)
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .scaledFont(size: 15)
                                        .foregroundStyle(selected ? MTheme.accent : MTheme.muted.opacity(0.6))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 10)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? MTheme.accent.opacity(0.08) : MTheme.panel))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? MTheme.accent.opacity(0.55) : MTheme.border, lineWidth: selected ? 1.4 : 1))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack {
                        Button("恢复默认") {
                            selection = MobileQuickEntryID.defaultIDs
                            MobileQuickEntryStore.save(selection)
                        }
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundStyle(MTheme.accent)
                        Spacer()
                        Text("已选 \(selection.count) 项")
                            .scaledMono(10)
                            .foregroundStyle(MTheme.muted)
                    }
                    .padding(.top, 4)
                }
                .padding(16)
            }
            .background(MTheme.bg)
            .navigationTitle("自定义快捷入口")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
