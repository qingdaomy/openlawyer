import SwiftUI
import OpenLawyerCore

/// 小媒口播/视频风格：包含文案写作要求与画面/配音默认参数，可保存为律师自己的风格。
struct ContentStyle: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var prompt: String
    var visualStyle: String   // gold / crimson / ink
    var voice: String? = nil
    var rate: Int? = nil
    var music: String? = nil  // soft / off
    var isBuiltin: Bool = false

    var visualStyleTitle: String {
        VideoStyleStore.styles.first { $0.id == visualStyle }?.title ?? "墨金律师"
    }
}

enum ContentStyleStore {
    private static let stylesKey = "openlawyer.content_styles.v1"
    private static let selectedKey = "openlawyer.content_style_selected.v1"

    static let builtins: [ContentStyle] = [
        ContentStyle(
            id: "builtin:professional",
            name: "专业严谨",
            prompt: "口播风格：专业、克制、可信，先给结论再讲依据；法条与事实边界表述准确，不夸大、不承诺办案结果，语速沉稳。",
            visualStyle: "gold", isBuiltin: true
        ),
        ContentStyle(
            id: "builtin:friendly",
            name: "亲切口语",
            prompt: "口播风格：像和身边朋友聊天，短句为主、口语自然，用生活化比喻解释法律概念，避免堆砌法言法语；最后给一句实用提醒。",
            visualStyle: "ink", isBuiltin: true
        ),
        ContentStyle(
            id: "builtin:sharp",
            name: "犀利点评",
            prompt: "口播风格：观点鲜明、开门见山，先抛冲突或反常识点，再分点拆解法律依据；语气有力量但不攻击个人、不对未决案件定性、不制造焦虑。",
            visualStyle: "crimson", rate: 1, isBuiltin: true
        ),
        ContentStyle(
            id: "builtin:story",
            name: "故事叙事",
            prompt: "口播风格：用具体人物、场景和细节讲故事，按事件经过推进，在关键转折处落到法律点；事实不确定处注明【待核实】，结尾给律师视角的一句话总结。",
            visualStyle: "gold", isBuiltin: true
        )
    ]

    static func load() -> [ContentStyle] {
        var result = builtins
        if let data = UserDefaults.standard.data(forKey: stylesKey),
           let custom = try? JSONDecoder().decode([ContentStyle].self, from: data) {
            for style in custom where !result.contains(where: { $0.id == style.id }) {
                var copy = style
                copy.isBuiltin = false
                result.append(copy)
            }
        }
        return result
    }

    static func saveCustom(_ styles: [ContentStyle]) {
        let custom = styles.filter { !$0.isBuiltin }
        if let data = try? JSONEncoder().encode(custom) {
            UserDefaults.standard.set(data, forKey: stylesKey)
        }
    }

    static var selectedID: String {
        UserDefaults.standard.string(forKey: selectedKey) ?? builtins[0].id
    }

    static func saveSelectedID(_ id: String) {
        UserDefaults.standard.set(id, forKey: selectedKey)
    }
}

/// 小媒风格选择 / 新建 / 编辑弹窗。
struct ContentStylePickerSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var editing: ContentStyle?
    @State private var draftName = ""
    @State private var draftPrompt = ""
    @State private var draftVisual = "gold"

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "paintpalette.fill")
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(Theme.purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("小媒风格")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("选择或保存律师自己的口播风格；文案与成片会按所选风格输出")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            Divider().overlay(Theme.border)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(app.contentStyles) { style in
                        styleRow(style)
                    }
                    Divider().overlay(Theme.border)
                    editor
                }
                .padding(16)
            }
            .background(Theme.bg)
        }
        .frame(width: 620, height: 660)
        .background(Theme.bg)
    }

    private func styleRow(_ style: ContentStyle) -> some View {
        let selected = app.selectedContentStyleID == style.id
        return HStack(alignment: .top, spacing: 10) {
            Button {
                app.selectContentStyle(style.id)
            } label: {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .scaledFont(size: 15)
                    .foregroundStyle(selected ? Theme.accent : Theme.muted)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(style.name)
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(style.visualStyleTitle)
                        .scaledMono(8.5)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.purple.opacity(0.12)))
                        .foregroundStyle(Theme.purple)
                    if style.isBuiltin {
                        Text("内置").scaledMono(8).foregroundStyle(Theme.muted)
                    }
                    if selected {
                        Text("当前使用").scaledMono(8).foregroundStyle(Theme.green)
                    }
                }
                Text(style.prompt)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(3)
                    .lineSpacing(2)
            }
            Spacer(minLength: 6)
            Button("编辑") {
                editing = style
                draftName = style.name
                draftPrompt = style.prompt
                draftVisual = style.visualStyle
            }
            .buttonStyle(GhostButtonStyle())
            if !style.isBuiltin {
                Button(role: .destructive) {
                    app.deleteContentStyle(style.id)
                } label: { Image(systemName: "trash") }
                .buttonStyle(GhostButtonStyle())
            }
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(selected ? Theme.accent.opacity(0.55) : Theme.border, lineWidth: 1))
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(editing == nil ? "新建自定义风格" : "编辑风格「\(editing?.name ?? "")」")
                    .scaledFont(size: 12.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                if editing != nil {
                    Button("改为新建") {
                        editing = nil; draftName = ""; draftPrompt = ""; draftVisual = "gold"
                    }
                    .buttonStyle(GhostButtonStyle())
                }
            }
            TextField("风格名称，例如：知心大姐 / 庭审复盘风", text: $draftName)
                .textFieldStyle(.plain)
                .scaledFont(size: 12.5)
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))
            VStack(alignment: .leading, spacing: 4) {
                Text("口播文案风格要求")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
                TextEditor(text: $draftPrompt)
                    .scaledFont(size: 12)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(height: 110)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))
            }
            HStack(spacing: 8) {
                Text("成片画面风格")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.secondary)
                ForEach(VideoStyleStore.styles, id: \.id) { item in
                    let chosen = draftVisual == item.id
                    Button {
                        draftVisual = item.id
                    } label: {
                        Text(item.title)
                            .scaledFont(size: 11, weight: chosen ? .semibold : .medium)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 7).fill(chosen ? Theme.accent.opacity(0.16) : Theme.panel))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(chosen ? Theme.accent.opacity(0.5) : Theme.border, lineWidth: 1))
                            .foregroundStyle(chosen ? Theme.accent : Theme.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button {
                    saveDraft()
                } label: {
                    Label(editing == nil ? "保存为新风格" : "保存修改", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draftPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panelAlt.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    private func saveDraft() {
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = draftPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !prompt.isEmpty else { return }
        var style = editing ?? ContentStyle(id: "custom-\(UUID().uuidString)", name: name, prompt: prompt, visualStyle: draftVisual, isBuiltin: false)
        style.name = name
        style.prompt = prompt
        style.visualStyle = draftVisual
        style.isBuiltin = false
        app.saveContentStyle(style)
        editing = nil
        draftName = ""
        draftPrompt = ""
        draftVisual = "gold"
    }
}
