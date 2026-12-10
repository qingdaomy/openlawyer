import SwiftUI
import AppKit

struct PairingSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("绑定手机")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("用手机扫码建立与这台 Mac 的绑定")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            if let qr = app.hubQR {
                Image(nsImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 240, height: 240)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(.white)
                    )
            } else {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Theme.panel)
                    .frame(width: 240, height: 240)
                    .overlay(
                        Text("Hub 未运行")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.muted)
                    )
            }

            VStack(alignment: .leading, spacing: 8) {
                step("1", "手机安装 Tailscale，并登录与 Mac 相同的账号")
                step("2", "打开 OpenLawyer → 设置 → 连接 Hub")
                step("3", "点「扫码连接」，扫描上方二维码")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 5) {
                Text(app.hubURL)
                    .font(.mono(10))
                    .foregroundStyle(Theme.secondary)
                    .textSelection(.enabled)
                Text("令牌 \(app.hubToken.prefix(12))…")
                    .font(.mono(9))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.panel)
            )

            HStack(spacing: 8) {
                Button("复制地址") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(app.hubURL, forType: .string)
                    app.showToast("地址已复制")
                }
                .buttonStyle(GhostButtonStyle())

                Button("复制令牌") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(app.hubToken, forType: .string)
                    app.showToast("令牌已复制")
                }
                .buttonStyle(GhostButtonStyle())

                Spacer()

                Button("使用 Tailscale 地址") {
                    app.useTailscaleAddress()
                }
                .buttonStyle(GhostButtonStyle())
            }

            Text("如果扫码后连不上：确认 Mac 防火墙已允许 OpenLawyer，且两端 Tailscale 都在线。")
                .font(.system(size: 9.5))
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(22)
        .frame(width: 460)
        .background(Theme.bg)
    }

    private func step(_ index: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(index)
                .font(.mono(9))
                .foregroundStyle(Theme.accent)
                .frame(width: 16, height: 16)
                .background(Circle().fill(Theme.accent.opacity(0.14)))
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
                .lineSpacing(3)
        }
    }
}
