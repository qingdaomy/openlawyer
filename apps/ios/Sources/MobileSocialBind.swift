import SwiftUI
import OpenLawyerCore

struct MobilePlatformTile: View {
    let name: String
    let symbol: String
    let tint: Color
    let bound: Bool
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(bound ? tint.opacity(0.16) : MTheme.panelAlt)
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: symbol)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(bound ? tint : MTheme.muted)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(bound ? tint.opacity(0.3) : MTheme.border, lineWidth: 1)
                    )

                Text(name)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(bound ? MTheme.text : MTheme.secondary)

                Text(bound ? "已绑定" : (enabled ? "未绑定" : "即将支持"))
                    .font(.mono(8))
                    .foregroundStyle(bound ? tint : MTheme.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(MTheme.panelAlt.opacity(bound ? 0.75 : 0.35))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(bound ? tint.opacity(0.25) : MTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled && !bound)
    }
}

struct MobileDouyinBindSheet: View {
    let existing: SocialBinding?
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var handle = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(hex: 0x25F4EE), Color(hex: 0xFE2C55)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 54, height: 54)
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(.white)
                            )

                        VStack(alignment: .leading, spacing: 3) {
                            Text("抖音")
                                .font(.system(size: 14, weight: .semibold))
                            if let existing {
                                Text("已绑定 · @\(existing.handle)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(MTheme.green)
                            } else {
                                Text("未绑定")
                                    .font(.system(size: 11))
                                    .foregroundStyle(MTheme.secondary)
                            }
                        }
                    }
                }
                .listRowBackground(MTheme.panel)

                if let existing {
                    Section {
                        Text("绑定时间：\(existing.boundAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.secondary)
                        Button("解绑抖音", role: .destructive) {
                            SocialBindingStore.remove("douyin")
                            onChange()
                            dismiss()
                        }
                    }
                    .listRowBackground(MTheme.panel)
                } else {
                    Section {
                        TextField("账号昵称（可选）", text: $handle)
                    } footer: {
                        Text("接入抖音 CLI 后，这里会显示扫码登录二维码。当前为演示绑定，仅用于验证状态展示，不会真正发布内容。")
                            .font(.system(size: 10))
                    }
                    .listRowBackground(MTheme.panel)

                    Section {
                        Button("演示绑定") {
                            SocialBindingStore.set(SocialBinding(
                                platform: "douyin",
                                handle: handle.isEmpty ? "演示账号" : handle
                            ))
                            onChange()
                            dismiss()
                        }
                    }
                    .listRowBackground(MTheme.panel)
                }
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle(existing == nil ? "绑定抖音" : "抖音已绑定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
