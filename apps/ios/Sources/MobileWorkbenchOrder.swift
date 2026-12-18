import SwiftUI
import OpenLawyerCore

enum MobileWorkbenchSection: String, CaseIterable, Identifiable {
    case smartSearch
    case overview
    case content
    case knowledge
    case schedule

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartSearch: return "智能搜索"
        case .overview: return "今日概览"
        case .content: return "内容获客"
        case .knowledge: return "知识与技能"
        case .schedule: return "今日安排"
        }
    }

    var symbol: String {
        switch self {
        case .smartSearch: return "sparkles"
        case .overview: return "square.grid.2x2.fill"
        case .content: return "megaphone.fill"
        case .knowledge: return "books.vertical.fill"
        case .schedule: return "calendar.badge.clock"
        }
    }

    var tint: Color {
        switch self {
        case .smartSearch: return MTheme.accent
        case .overview: return MTheme.teal
        case .content: return MTheme.amber
        case .knowledge: return MTheme.teal
        case .schedule: return MTheme.teal
        }
    }
}

enum MobileWorkbenchOrderStore {
    private static let key = "openlawyer.mobile_workbench_sections"

    static func load() -> [MobileWorkbenchSection] {
        let saved = (UserDefaults.standard.stringArray(forKey: key) ?? [])
            .compactMap { MobileWorkbenchSection(rawValue: $0) }
        var result: [MobileWorkbenchSection] = []
        for item in saved where !result.contains(item) {
            result.append(item)
        }
        // 老版本保存过排序时，把新增的智能搜索放到最前，之后仍可自由拖动调整。
        if !result.contains(.smartSearch) {
            result.insert(.smartSearch, at: 0)
        }
        for item in MobileWorkbenchSection.allCases where !result.contains(item) {
            result.append(item)
        }
        return result
    }

    static func save(_ order: [MobileWorkbenchSection]) {
        UserDefaults.standard.set(order.map(\.rawValue), forKey: key)
    }
}

struct MobileWorkbenchOrderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var order: [MobileWorkbenchSection]
    let onChange: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(order) { section in
                        HStack(spacing: 11) {
                            Image(systemName: section.symbol)
                                .scaledFont(size: 13, weight: .semibold)
                                .foregroundStyle(section.tint)
                                .frame(width: 28, height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(section.tint.opacity(0.13))
                                )
                            Text(section.title)
                                .scaledFont(size: 14, weight: .medium)
                                .foregroundStyle(MTheme.text)
                            Spacer()
                            Image(systemName: "line.3.horizontal")
                                .scaledFont(size: 14, weight: .medium)
                                .foregroundStyle(MTheme.muted)
                        }
                        .padding(.vertical, 4)
                    }
                    .onMove { indices, newOffset in
                        order.move(fromOffsets: indices, toOffset: newOffset)
                        onChange()
                    }
                } header: {
                    Text("按住右侧排序图标拖动调整顺序")
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.muted)
                }
                .listRowBackground(MTheme.panel)
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("调整工作台顺序")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") {
                        onChange()
                        dismiss()
                    }
                }
            }
        }
    }
}
