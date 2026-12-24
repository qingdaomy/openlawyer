import SwiftUI
import AppKit
import UniformTypeIdentifiers
import OpenLawyerCore

enum PlatformTarget: String, CaseIterable, Identifiable, Codable {
    case douyin
    case wechat
    case xiaohongshu
    case kuaishou

    var id: String { rawValue }

    var name: String {
        switch self {
        case .douyin: return "抖音"
        case .wechat: return "视频号"
        case .xiaohongshu: return "小红书"
        case .kuaishou: return "快手"
        }
    }

    var symbol: String {
        switch self {
        case .douyin: return "music.note"
        case .wechat: return "play.rectangle"
        case .xiaohongshu: return "book.closed"
        case .kuaishou: return "bolt"
        }
    }

    var tint: Color {
        switch self {
        case .douyin: return Theme.green
        case .wechat: return Theme.green
        case .xiaohongshu: return Theme.red
        case .kuaishou: return Theme.amber
        }
    }

    var creatorURL: String {
        switch self {
        case .douyin: return "https://creator.douyin.com/creator-micro/content/upload"
        case .wechat: return "https://channels.weixin.qq.com/platform/post/create"
        case .xiaohongshu: return "https://creator.xiaohongshu.com/publish/publish?source=official"
        case .kuaishou: return "https://cp.kuaishou.com/article/publish/video"
        }
    }

    var adapterKey: String? {
        switch self {
        case .wechat: return "wechat"
        case .xiaohongshu: return "xiaohongshu"
        case .kuaishou: return "kuaishou"
        case .douyin: return "douyin"
        }
    }
}

extension PlatformTarget {
    var logoAsset: String {
        switch self {
        case .douyin: return "PlatformDouyin"
        case .wechat: return "PlatformChannels"
        case .xiaohongshu: return "PlatformXiaohongshu"
        case .kuaishou: return "PlatformKuaishou"
        }
    }
}

struct PlatformLogo: View {
    let platform: PlatformTarget
    var size: CGFloat = 24

    var body: some View {
        Image(platform.logoAsset)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}

enum PlatformBrowserSettings {
    static let options: [(String, String)] = [
        ("system", "跟随系统默认浏览器"),
        ("edge", "Microsoft Edge"),
        ("chrome", "Google Chrome"),
        ("brave", "Brave"),
        ("arc", "Arc"),
        ("chromium", "Chromium"),
        ("vivaldi", "Vivaldi"),
        ("opera", "Opera")
    ]

    static var browserKey: String {
        let value = UserDefaults.standard.string(forKey: "openlawyer.platform_browser") ?? "system"
        return value.isEmpty ? "system" : value
    }

    static func set(_ value: String) {
        UserDefaults.standard.set(value, forKey: "openlawyer.platform_browser")
    }

    static var label: String {
        options.first { $0.0 == browserKey }?.1 ?? "浏览器会话"
    }
}

enum PlatformAdapter {
    static func lastJSON(_ output: String) -> [String: Any]? {
        for line in output.components(separatedBy: .newlines).reversed() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("{"),
                  let data = trimmed.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            return json
        }
        return nil
    }

    static func run(arguments: [String], noLaunch: Bool = false, timeout: TimeInterval = 180) -> (code: Int32, output: String) {
        var args = arguments
        if !args.contains("--browser") {
            args += ["--browser", PlatformBrowserSettings.browserKey]
        }
        if noLaunch, !args.contains("--no-launch") {
            args.append("--no-launch")
        }
        let result = Toolbox.runPublisherScript("multi-publish.mjs", arguments: args, timeout: timeout)
        return (result.status, result.output)
    }

    static func open(_ target: PlatformTarget) async -> (ok: Bool, message: String) {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Toolbox.runPublisherScript(
                    "open-platform.mjs",
                    arguments: ["--platform", target.rawValue, "--browser", PlatformBrowserSettings.browserKey],
                    timeout: 120
                )
                let line = result.output.components(separatedBy: .newlines)
                    .last { $0.trimmingCharacters(in: .whitespaces).hasPrefix("{") }
                let json = line.flatMap { $0.data(using: .utf8) }
                    .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
                let ok = result.status == 0 && (json?["ok"] as? Bool ?? false)
                let message = (json?["message"] as? String)
                    ?? (ok ? "已打开浏览器会话" : result.output.trimmingCharacters(in: .whitespacesAndNewlines))
                continuation.resume(returning: (ok, message.isEmpty ? "打开浏览器会话失败" : message))
            }
        }
    }

    static func check(_ target: PlatformTarget, interactive: Bool = true) async -> String {
        guard let key = target.adapterKey else { return "抖音请使用官方授权或浏览器接管登录" }
        let result = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: run(arguments: ["--platform", key, "--check"], noLaunch: !interactive, timeout: 150))
            }
        }
        if let json = lastJSON(result.output) {
            if let loggedIn = json["loggedIn"] as? Bool {
                if loggedIn { return "已登录：\(target.name) 浏览器会话可用" }
                switch json["reason"] as? String ?? "" {
                case "login_required": return "未登录：请在打开的 \(target.name) 浏览器窗口完成登录后重试"
                case "creator_ui_not_ready": return "\(target.name)后台尚未加载完成，请在该浏览器窗口刷新页面后重试"
                case "browser_unavailable", "browser_not_running":
                    return "浏览器会话未启动，请先点「打开创作者中心」完成登录"
                case "browser_not_installed":
                    return json["message"] as? String ?? "未检测到可用浏览器，请先安装 Edge 或 Chrome"
                default:
                    return (json["message"] as? String) ?? "未检测到登录，请在浏览器窗口完成登录后重试"
                }
            }
            if let message = json["message"] as? String, !message.isEmpty { return message }
        }
        let text = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.code != 0 || text.isEmpty {
            return text.isEmpty ? "检测浏览器会话失败" : String(text.prefix(220))
        }
        return "未检测到登录，请在浏览器窗口完成登录后重试"
    }

    static func publishOnly(_ target: PlatformTarget) async -> (ok: Bool, message: String) {
        guard let key = target.adapterKey else {
            return (false, "抖音请走现有发布通道")
        }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = run(arguments: ["--platform", key, "--publish-only"], timeout: 180)
                continuation.resume(returning: (result.code == 0, result.output))
            }
        }
    }

    static func publish(
        _ target: PlatformTarget,
        video: String,
        title: String,
        desc: String,
        confirm: Bool
    ) async -> (ok: Bool, message: String) {
        guard let key = target.adapterKey else {
            return (false, "抖音请走现有发布通道")
        }
        var args = ["--platform", key]
        if !video.isEmpty { args += ["--video", video] }
        if !title.isEmpty { args += ["--title", title] }
        if !desc.isEmpty { args += ["--desc", desc] }
        if confirm { args.append("--confirm") }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let result = run(arguments: args, timeout: 300)
                let ok = result.code == 0
                continuation.resume(returning: (ok, result.output))
            }
        }
    }
}

struct PlatformBindSheet: View {
    let target: PlatformTarget
    @Environment(\.dismiss) private var dismiss

    @State private var status = ""
    @State private var checking = false
    @State private var opening = false
    @State private var manualHandle = ""
    @State private var bound = false

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("绑定\(target.name)")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("与抖音一致：独立浏览器会话 + 人工确认发布")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            PlatformTutorialCard(platform: target) {
                HStack(spacing: 8) {
                    Button(opening ? "正在打开…" : "打开创作者中心") {
                        opening = true
                        status = "正在打开专用浏览器会话…"
                        Task {
                            let result = await PlatformAdapter.open(target)
                            await MainActor.run {
                                opening = false
                                status = result.ok
                                    ? "已打开浏览器窗口，请完成\(target.name)登录后点「检测浏览器」"
                                    : result.message
                            }
                        }
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(opening)

                    Button(checking ? "检测中…" : "检测浏览器") {
                        checking = true
                        Task {
                            let message = await PlatformAdapter.check(target, interactive: true)
                            status = message
                            if message.hasPrefix("已登录") {
                                bound = true
                                if SocialBindingStore.all()[target.rawValue] == nil {
                                    SocialBindingStore.set(SocialBinding(
                                        platform: target.rawValue,
                                        handle: "\(target.name)账号"
                                    ))
                                }
                            }
                            checking = false
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(checking)
                }
            }

            if !status.isEmpty {
                ScrollView {
                    Text(status)
                        .scaledMono(9)
                        .foregroundStyle(status.contains("已登录") ? Theme.green : (status.contains("未登录") || status.contains("未启动") || status.contains("失败") ? Theme.amber : Theme.secondary))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 100)
                .padding(8)
                .background(Theme.panelAlt)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if bound {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.green)
                    Text("已绑定 · 浏览器会话")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.green)
                    Spacer()
                    Button("解除绑定") {
                        SocialBindingStore.remove(target.rawValue)
                        bound = false
                    }
                    .buttonStyle(DangerButtonStyle())
                }
            } else {
                HStack(spacing: 8) {
                    TextField("账号昵称（用于记录）", text: $manualHandle)
                        .textFieldStyle(.roundedBorder)
                    Button("我已在浏览器登录，标记绑定") {
                        SocialBindingStore.set(SocialBinding(
                            platform: target.rawValue,
                            handle: manualHandle.isEmpty ? "\(target.name)账号" : manualHandle
                        ))
                        bound = true
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }

            Text("平台登录与验证在浏览器完成，OpenLawyer 不保存账号密码。")
                .scaledFont(size: 9.5)
                .foregroundStyle(Theme.muted)
        }
        .padding(20)
        }
        .frame(width: 640)
        .frame(maxHeight: 780)
        .background(Theme.bg)
        .onAppear {
            bound = SocialBindingStore.all()[target.rawValue] != nil
        }
    }
}

struct MultiPlatformPublishSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var videoPath = ""
    @State private var title = ""
    @State private var desc = ""
    @State private var selected: Set<PlatformTarget> = [.douyin]
    @State private var status: [PlatformTarget: String] = [:]
    @State private var prepared: Set<PlatformTarget> = []
    @State private var running = false
    @State private var showPicker = false
    @State private var showFinalConfirm = false

    private var bindings: [String: SocialBinding] { SocialBindingStore.all() }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("多平台发布")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("同一份成片，分别填写各平台草稿，确认后再发布")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            HStack(spacing: 8) {
                TextField("成片路径", text: $videoPath)
                    .textFieldStyle(.roundedBorder)
                Button("选择视频") { showPicker = true }
                    .buttonStyle(GhostButtonStyle())
            }

            TextField("标题", text: $title)
                .textFieldStyle(.roundedBorder)
            TextField("简介 / 话题", text: $desc, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...4)

            HStack(spacing: 8) {
                ForEach(PlatformTarget.allCases) { platform in
                    Button {
                        if selected.contains(platform) { selected.remove(platform) }
                        else { selected.insert(platform) }
                    } label: {
                        HStack(spacing: 5) {
                            PlatformLogo(platform: platform, size: 14)
                            Text(platform.name)
                            if bindings[platform.rawValue] == nil {
                                Text("未绑定")
                                    .scaledMono(8)
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        .scaledFont(size: 11, weight: .medium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(selected.contains(platform) ? platform.tint.opacity(0.18) : Theme.panel)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(selected.contains(platform) ? platform.tint.opacity(0.45) : Theme.border, lineWidth: 1)
                        )
                        .foregroundStyle(selected.contains(platform) ? Theme.text : Theme.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !status.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(PlatformTarget.allCases.filter { status[$0] != nil }) { platform in
                            HStack(alignment: .top, spacing: 7) {
                                Text(platform.name)
                                    .scaledMono(9)
                                    .foregroundStyle(platform.tint)
                                    .frame(width: 40, alignment: .leading)
                                Text(status[platform] ?? "")
                                    .scaledMono(8)
                                    .foregroundStyle(Theme.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .padding(9)
                }
                .frame(maxHeight: 160)
                .background(Theme.panelAlt)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack {
                Text("抖音走现有官方/浏览器通道；其他平台默认只填草稿并截图。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button("1. 生成草稿") { prepare() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(running || selected.isEmpty || videoPath.isEmpty)
                Button("2. 确认发布") { showFinalConfirm = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(running || prepared.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 720, height: 540)
        .background(Theme.bg)
        .onAppear {
            if videoPath.isEmpty {
                videoPath = app.messages.last(where: { $0.mediaKind == "video" })?.mediaPath ?? ""
            }
            if title.isEmpty {
                title = "律师普法 · \(Date().formatted(date: .numeric, time: .omitted))"
            }
        }
        .alert("确认发布", isPresented: $showFinalConfirm) {
            Button("取消", role: .cancel) {}
            Button("发布到已准备的平台") { publishPrepared() }
        } message: {
            Text("将发布到：\(prepared.map(\.name).joined(separator: "、"))。这一步会公开作品。")
        }
        .onChange(of: videoPath) { _, _ in prepared = [] }
        .onChange(of: title) { _, _ in prepared = [] }
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: [.movie, .mpeg4Movie],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                videoPath = url.path
            }
        }
    }

    private func prepare() {
        running = true
        status = [:]
        prepared = []
        let targets = Array(selected)
        Task {
            for target in targets {
                if target == .douyin {
                    status[target] = "抖音请使用现有发布流程（官方 OAuth + 浏览器接管）。"
                    continue
                }
                status[target] = "正在检查登录…"
                let session = await PlatformSessionChecker.check(target, interactive: true)
                guard session.loggedIn else {
                    status[target] = "登录失效：请在浏览器重新登录\(target.name)（\(session.reason)）"
                    continue
                }
                status[target] = "正在上传并生成草稿…"
                let result = await PlatformAdapter.publish(
                    target,
                    video: videoPath,
                    title: title,
                    desc: desc,
                    confirm: false
                )
                if result.ok {
                    prepared.insert(target)
                    status[target] = "草稿已生成，等待确认发布。\n\(result.message)"
                } else {
                    status[target] = result.message
                }
            }
            running = false
        }
    }

    private func publishPrepared() {
        guard !prepared.isEmpty else { return }
        running = true
        let targets = Array(prepared)
        Task {
            for target in targets {
                status[target] = "正在发布…"
                let result = await PlatformAdapter.publishOnly(target)
                status[target] = result.ok ? "已发布。\(result.message)" : result.message
            }
            running = false
            let summary = targets.map { "\($0.name)：\(status[$0] ?? "")" }.joined(separator: "\n")
            app.appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "多平台发布已执行：\n\(summary)",
                threadId: "content"
            ))
        }
    }

}
