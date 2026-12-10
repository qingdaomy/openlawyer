import SwiftUI
import OpenLawyerCore

struct PlatformTile: View {
    let name: String
    let symbol: String
    let tint: Color
    let bound: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(bound ? tint.opacity(0.16) : Theme.panelAlt)
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: symbol)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(bound ? tint : Theme.muted)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(bound ? tint.opacity(0.35) : Theme.border, lineWidth: 1)
                    )

                Text(name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(bound ? Theme.text : Theme.secondary)

                Text(bound ? "已绑定" : (enabled ? "未绑定" : "即将支持"))
                    .font(.mono(8))
                    .foregroundStyle(bound ? tint : Theme.muted)
            }
            .frame(width: 88, height: 96)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.panelAlt.opacity(bound ? 0.75 : 0.35))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(bound ? tint.opacity(0.25) : Theme.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled && !bound)
    }
}

struct DouyinBindSheet: View {
    let existing: SocialBinding?
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var handle: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(existing == nil ? "绑定抖音" : "抖音已绑定")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("新媒体发布 · 独立账号")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x25F4EE), Color(hex: 0xFE2C55)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 72, height: 72)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.white)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text("抖音")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    if let existing {
                        Text("已绑定 · @\(existing.handle)")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.green)
                    } else {
                        Text("未绑定 · 点击绑定后可用于发布与评论管理")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondary)
                    }
                }
                Spacer()
            }

            if existing == nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("接入抖音 CLI 后，这里会显示扫码登录二维码。当前为演示绑定，仅用于验证状态展示，不会真正发布内容。")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(3)

                    LabeledInput(label: "账号昵称（可选）", text: $handle, placeholder: "例如：王律师说法")
                }

                HStack {
                    Spacer()
                    Button("演示绑定") {
                        SocialBindingStore.set(SocialBinding(
                            platform: "douyin",
                            handle: handle.isEmpty ? "演示账号" : handle
                        ))
                        onChange()
                        dismiss()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            } else {
                HStack {
                    Spacer()
                    Button("解绑") {
                        SocialBindingStore.remove("douyin")
                        onChange()
                        dismiss()
                    }
                    .buttonStyle(DangerButtonStyle())
                }
            }
        }
        .padding(22)
        .frame(width: 480)
        .background(Theme.bg)
    }
}
