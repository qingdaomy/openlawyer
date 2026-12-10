import SwiftUI
import AppKit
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
    @State private var qrImage: NSImage?
    @State private var status = ""
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(existing == nil ? "绑定抖音" : "抖音已绑定")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("新媒体发布 · 独立账号 · 本地 CLI")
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
                    .frame(width: 64, height: 64)
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 26, weight: .semibold))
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
                        Text("扫码登录后即可用于发布与评论管理")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.secondary)
                    }
                }
                Spacer()
            }

            if let existing {
                Text("绑定时间：\(existing.boundAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted)

                Text("解绑只会移除本机的绑定标记，不会退出抖音账号；重新登录会生成新的扫码会话。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)

                HStack {
                    Button("重新登录") {
                        SocialBindingStore.remove("douyin")
                        onChange()
                        start()
                    }
                    .buttonStyle(GhostButtonStyle())

                    Spacer()

                    Button("解绑") {
                        SocialBindingStore.remove("douyin")
                        onChange()
                        dismiss()
                    }
                    .buttonStyle(DangerButtonStyle())
                }
            } else {
                if let qrImage {
                    HStack {
                        Spacer()
                        Image(nsImage: qrImage)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 220, height: 220)
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(.white)
                            )
                        Spacer()
                    }
                }

                Text(status.isEmpty ? "用抖音 App 扫描二维码。登录成功后会自动保存会话，并把抖音标记为已绑定。" : status)
                    .font(.system(size: 11))
                    .foregroundStyle(status.contains("失败") ? Theme.red : Theme.secondary)
                    .lineSpacing(3)

                HStack {
                    if working {
                        ProgressView().controlSize(.small)
                    }
                    Spacer()
                    Button(qrImage == nil ? "生成登录二维码" : "重新生成二维码") {
                        start()
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(working)
                }

                Text("CLI：\(DouyinCLI.rootURL()?.path ?? "未安装")")
                    .font(.mono(8))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
        }
        .padding(22)
        .frame(width: 520)
        .background(Theme.bg)
    }

    private func start() {
        guard !working else { return }
        working = true
        status = "正在生成二维码…"
        qrImage = nil

        Task {
            do {
                let url = try DouyinCLI.loginQR()
                qrImage = NSImage(contentsOf: url)
                status = "请用抖音 App 扫码。二维码约 4 分钟有效，扫码后会自动完成登录。"
                let nickname = try await DouyinCLI.loginAndWait()
                SocialBindingStore.set(SocialBinding(platform: "douyin", handle: nickname))
                onChange()
                dismiss()
            } catch {
                status = "登录失败：\(error.localizedDescription)"
                working = false
                qrImage = nil
            }
        }
    }
}
