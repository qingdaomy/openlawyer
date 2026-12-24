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
                                    .scaledFont(size: 18, weight: .medium)
                                    .foregroundStyle(bound ? tint : Theme.muted)
                            }
                        }
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(bound ? tint.opacity(0.35) : Theme.border, lineWidth: 1)
                    )

                Text(name)
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundStyle(bound ? Theme.text : Theme.secondary)

                Text(bound ? "已绑定" : (enabled ? "未绑定" : "即将支持"))
                    .scaledMono(8)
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
    @State private var opening = false

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(existing == nil ? "绑定抖音" : "抖音已绑定")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("浏览器会话 · 独立账号 · 本地优先")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            PlatformTutorialCard(platform: .douyin) {
                HStack(spacing: 8) {
                    Button(opening ? "正在打开…" : "打开创作者中心") {
                        openCreator()
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(opening)

                    Button("检测登录") {
                        detectBridge()
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    if !bridgeStatus.isEmpty {
                        Text(bridgeStatus)
                            .scaledFont(size: 10)
                            .foregroundStyle(
                                bridgeStatus.contains("已接管") || bridgeStatus.contains("已检测到")
                                    ? Theme.green
                                    : Theme.amber
                            )
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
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
                            .scaledFont(size: 26, weight: .semibold)
                            .foregroundStyle(.white)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text("抖音")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    if let existing {
                        Text("已绑定 · @\(existing.handle)")
                            .scaledFont(size: 11)
                            .foregroundStyle(Theme.green)
                    } else {
                        Text("浏览器会话登录后即可用于发布、评论管理与平台数据采集")
                            .scaledFont(size: 11)
                            .foregroundStyle(Theme.secondary)
                    }
                }
                Spacer()
            }

            if let existing {
                Text("绑定时间：\(existing.boundAt.formatted(date: .abbreviated, time: .shortened))")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)

                Text("解绑只会移除本机的绑定标记，不会退出抖音账号；重新登录会生成新的扫码会话。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)

                HStack {
                    Button("重新登录") {
                        openCreator()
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
            } else if DouyinCLI.rootURL() == nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text("使用上方「打开创作者中心 → 检测登录」完成浏览器会话登录即可。")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.secondary)
                        .lineSpacing(3)
                    Text("发布视频与平台数据采集都使用同一浏览器会话，不需要额外安装本地 CLI 或扫码登录。登录态保存在本机独立配置目录，关闭窗口后下次自动恢复。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(3)
                    Button("检测浏览器登录") { detectBridge() }
                        .buttonStyle(PrimaryButtonStyle())
                    if !bridgeStatus.isEmpty {
                        Text(bridgeStatus)
                            .scaledFont(size: 10)
                            .foregroundStyle(bridgeStatus.contains("已检测到") ? Theme.green : Theme.amber)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.panelAlt)
                )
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
                    .scaledFont(size: 11)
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
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
                            .lineSpacing(3)

                        TextEditor(text: $cookie)
                            .scaledMono(9)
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
                .scaledFont(size: 11)
                .foregroundStyle(Theme.secondary)

                Text("CLI（扫码可选）：\(DouyinCLI.rootURL()?.path ?? "未安装")")
                    .scaledMono(8)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            }
        }
        .padding(22)
        }
        .frame(width: 560)
        .frame(maxHeight: 780)
        .background(Theme.bg)
        .onDisappear { statusTask?.cancel() }
    }

    private var displayStatus: String {
        if qrImage != nil && working {
            return "等待扫码确认… \(elapsed)s / 240s\n请在抖音 App 中点击「确认登录」。"
        }
        if status.isEmpty {
            return "点上方「打开创作者中心」使用专用浏览器会话登录，或直接用抖音 App 扫描二维码。"
        }
        return status
    }

    private func openCreator() {
        guard !opening else { return }
        opening = true
        bridgeStatus = "正在打开专用浏览器会话…"
        Task {
            let result = await PlatformAdapter.open(.douyin)
            await MainActor.run {
                opening = false
                bridgeStatus = result.ok ? "已打开浏览器窗口，请完成抖音登录后点「检测登录」" : result.message
            }
        }
    }

    private func detectBridge() {
        bridgeStatus = "正在检测…"
        Task {
            let session = await PlatformSessionChecker.check(.douyin, interactive: true)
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
            switch session.reason {
            case "browser_unavailable", "browser_not_running":
                bridgeStatus = "浏览器会话未启动，请先点「打开创作者中心」"
            case "browser_not_installed":
                bridgeStatus = "未检测到可用浏览器，请先安装 Edge 或 Chrome"
            case "environment_not_ready":
                bridgeStatus = "采集环境准备失败，请稍后重试"
            case "login_required":
                bridgeStatus = "未检测到登录，请在打开的浏览器窗口完成抖音登录后重试"
            default:
                bridgeStatus = "未检测到登录，请在浏览器窗口完成抖音登录后重试"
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
