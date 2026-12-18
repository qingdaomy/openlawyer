import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct PersonalSettingsSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fontScale) private var fontScale
    @State private var avatar = ProfileStore.loadAvatar()
    @State private var lawyerName = ""
    @State private var firmName = ""
    @State private var phone = ""
    @State private var wechat = ""
    @State private var practiceAreas: Set<String> = []
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("个人设置")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("个人资料与执业方向独立管理，不影响其他设置")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .scaledFont(size: 11, weight: .semibold)
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Theme.panel))
                        .overlay(Circle().stroke(Theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .help("关闭，不保存修改")
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    profileSection
                    practiceSection
                }
            }

            HStack {
                Text("点击右上角关闭返回不会保存本次修改。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button("保存") {
                    save()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 660, height: 620)
        .background(Theme.bg)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            lawyerName = app.settings.lawyerName
            firmName = app.settings.firmName
            phone = UserDefaults.standard.string(forKey: "profile.phone") ?? ""
            wechat = UserDefaults.standard.string(forKey: "profile.wechat") ?? ""
            practiceAreas = PracticeAreaStore.load()
            avatar = ProfileStore.loadAvatar()
        }
        .onReceive(NotificationCenter.default.publisher(for: .openLawyerAvatarChanged)) { _ in
            avatar = ProfileStore.loadAvatar()
        }
    }

    private var profileSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "person.text.rectangle")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                Text("个人资料")
                    .scaledFont(size: 13.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 7) {
                    if let avatar {
                        Image(nsImage: avatar)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 68, height: 68)
                            .clipShape(Circle())
                    } else {
                        Circle()
                            .fill(Theme.panelAlt)
                            .frame(width: 68, height: 68)
                            .overlay(
                                Image(systemName: "person")
                                    .scaledFont(size: 22)
                                    .foregroundStyle(Theme.muted)
                            )
                    }
                    Button("上传头像") { pickAvatar() }
                        .buttonStyle(GhostButtonStyle())
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        LabeledInput(label: "称呼", text: $lawyerName, placeholder: "律师")
                        LabeledInput(label: "律所 / 团队", text: $firmName, placeholder: "某某律师事务所")
                    }
                    HStack(spacing: 12) {
                        LabeledInput(label: "电话", text: $phone, placeholder: "138-0000-0000")
                        LabeledInput(label: "微信号", text: $wechat, placeholder: "微信号")
                    }
                    Text("头像与联系方式会用于名片、分享页和交付物页脚。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    private var practiceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "scale.3d")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                Text("执业方向")
                    .scaledFont(size: 13.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
            }
            Text("用于选题、文案和助理判断。点击添加，再点一次移除。")
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: max(82, 82 * fontScale * 0.95)), spacing: 6, alignment: .leading)],
                alignment: .leading,
                spacing: 6
            ) {
                ForEach(PracticeAreaStore.all, id: \.self) { area in
                    Button {
                        if practiceAreas.contains(area) {
                            practiceAreas.remove(area)
                        } else {
                            practiceAreas.insert(area)
                        }
                    } label: {
                        Text(area)
                            .scaledFont(size: 10)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(practiceAreas.contains(area) ? Theme.accent.opacity(0.18) : Theme.panelAlt)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(practiceAreas.contains(area) ? Theme.accent.opacity(0.4) : Theme.border, lineWidth: 1)
                            )
                            .foregroundStyle(practiceAreas.contains(area) ? Theme.accent : Theme.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if !practiceAreas.isEmpty {
                Text("已选：\(practiceAreas.sorted().joined(separator: "、"))")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    private func pickAvatar() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url, let image = NSImage(contentsOf: url) {
            if ProfileStore.saveAvatar(image) {
                avatar = image
                app.showToast("头像已更新")
            }
        }
    }

    private func save() {
        app.settings.lawyerName = lawyerName.trimmingCharacters(in: .whitespacesAndNewlines)
        app.settings.firmName = firmName.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(phone.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "profile.phone")
        UserDefaults.standard.set(wechat.trimmingCharacters(in: .whitespacesAndNewlines), forKey: "profile.wechat")
        PracticeAreaStore.save(practiceAreas)
        app.saveSettings()
        dismiss()
    }
}
