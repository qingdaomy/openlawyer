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

    private var logoAsset: String? {
        switch name {
        case "抖音": return "PlatformDouyin"
        case "视频号": return "PlatformChannels"
        case "小红书": return "PlatformXiaohongshu"
        case "快手": return "PlatformKuaishou"
        default: return nil
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(bound ? tint.opacity(0.16) : Theme.panelAlt)
                    .frame(width: 44, height: 44)
                    .overlay(
                        Group {
                            if let logoAsset {
                                Image(logoAsset)
                                    .resizable()
                                    .interpolation(.high)
                                    .scaledToFit()
                                    .frame(width: 28, height: 28)
                                    .opacity(bound ? 1 : 0.6)
                            } else {
                                Image(systemName: symbol)
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(bound ? tint : Theme.muted)
                            }
                        }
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
    @State private var elapsed = 0
    @State private var statusTask: Task<Void, Never>?
    @State private var cookie = ""
    @State private var showCookie = false
    @State private var bridgeStatus = ""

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

            VStack(alignment: .leading, spacing: 9) {
                Text("推荐：浏览器接管登录")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("1. 打开创作者中心，在 Edge 里完成扫码/登录。\n2. 回到这里点「检测登录」，成功后自动接管。")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(3)
                HStack(spacing: 8) {
                    Button("打开创作者中心") {
                        if let url = URL(string: "https://creator.douyin.com/creator-micro/content/upload") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(GhostButtonStyle())

                    Button("检测登录") {
                        detectBridge()
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    if !bridgeStatus.isEmpty {
                        Text(bridgeStatus)
                            .font(.system(size: 10))
                            .foregroundStyle(bridgeStatus.contains("已接管") ? Theme.green : Theme.amber)
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.accent.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.accent.opacity(0.2), lineWidth: 1)
            )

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

                Text(displayStatus)
                    .font(.system(size: 11))
                    .foregroundStyle(status.contains("失败") ? Theme.red : Theme.secondary)
                    .lineSpacing(3)

                HStack(spacing: 8) {
                    if working {
                        ProgressView().controlSize(.small)
                    }

                    if qrImage != nil && working {
                        Button("检查登录状态") { checkLogin() }
                            .buttonStyle(GhostButtonStyle())
                    }

                    Spacer()

                    if working {
                        Button("取消") {
                            statusTask?.cancel()
                            working = false
                            dismiss()
                        }
                        .buttonStyle(GhostButtonStyle())
                    } else {
                        Button(qrImage == nil ? "生成登录二维码" : "重新生成二维码") {
                            start()
                        }
                        .buttonStyle(PrimaryButtonStyle())
                    }
                }

                DisclosureGroup("扫码不好用？导入 Cookie", isExpanded: $showCookie) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("在已登录抖音的浏览器中打开开发者工具 → Network → 任意请求 → 复制完整的 cookie 请求头，粘贴到这里。")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.muted)
                            .lineSpacing(3)

                        TextEditor(text: $cookie)
                            .font(.mono(9))
                            .frame(height: 70)
                            .padding(6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Theme.bg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(Theme.border, lineWidth: 1)
                            )

                        HStack {
                            Spacer()
                            Button("导入并验证") {
                                Task {
                                    do {
                                        let nickname = try DouyinCLI.importCookie(cookie)
                                        SocialBindingStore.set(SocialBinding(platform: "douyin", handle: nickname))
                                        onChange()
                                        dismiss()
                                    } catch {
                                        status = "导入失败：\(error.localizedDescription)"
                                    }
                                }
                            }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)

                Text("CLI：\(DouyinCLI.rootURL()?.path ?? "未安装")")
                    .font(.mono(8))
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
        }
        .padding(22)
        .frame(width: 520)
        .background(Theme.bg)
        .onDisappear { statusTask?.cancel() }
    }

    private var displayStatus: String {
        if qrImage != nil && working {
            return "等待扫码确认… \(elapsed)s / 240s\n请在抖音 App 中点击「确认登录」。"
        }
        if status.isEmpty {
            return "用抖音 App 扫描二维码。登录成功后会自动保存会话，并把抖音标记为已绑定。"
        }
        return status
    }

    private func detectBridge() {
        bridgeStatus = "正在检测…"
        Task {
            let session = await PlatformSessionChecker.check(.douyin)
            if session.loggedIn {
                if SocialBindingStore.all()["douyin"] == nil {
                    SocialBindingStore.set(SocialBinding(
                        platform: "douyin",
                        handle: "网页登录 · 浏览器会话"
                    ))
                }
                bridgeStatus = "已检测到抖音登录"
                onChange()
                return
            }
            if let account = await DouyinBridge.account() {
                SocialBindingStore.set(SocialBinding(
                    platform: "douyin",
                    handle: "网页登录 · \(account.suffix(6))"
                ))
                bridgeStatus = "已接管 · \(account.suffix(6))"
                onChange()
                return
            }
            if session.reason == "browser_unavailable" {
                bridgeStatus = "未检测到浏览器。请先启动 Edge 并打开抖音创作者中心。"
            } else {
                bridgeStatus = "未检测到登录。请在 Edge 的抖音创作者中心完成登录后重试。"
            }
        }
    }

    private func start() {
        guard !working else { return }
        working = true
        elapsed = 0
        status = "正在生成二维码…"
        qrImage = nil

        statusTask?.cancel()
        statusTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                elapsed += 1
                if elapsed >= 260 { break }
            }
        }

        Task {
            do {
                let url = try DouyinCLI.loginQR()
                qrImage = NSImage(contentsOf: url)
                status = "请用抖音 App 扫码。二维码约 4 分钟有效，扫码后会自动完成登录。"
                let nickname = try await DouyinCLI.loginAndWait()
                statusTask?.cancel()
                SocialBindingStore.set(SocialBinding(platform: "douyin", handle: nickname))
                onChange()
                dismiss()
            } catch {
                statusTask?.cancel()
                status = "登录失败：\(error.localizedDescription)\nCLI 日志：\(DouyinCLI.logURL().path)"
                working = false
                qrImage = nil
            }
        }
    }

    private func checkLogin() {
        Task {
            if let profile = try? DouyinCLI.me(),
               let nickname = profile["nickname"] as? String {
                statusTask?.cancel()
                SocialBindingStore.set(SocialBinding(platform: "douyin", handle: nickname))
                onChange()
                dismiss()
            } else {
                status = "还没有确认登录。请在抖音 App 里点击「确认登录」，或重新生成二维码。"
            }
        }
    }
}
