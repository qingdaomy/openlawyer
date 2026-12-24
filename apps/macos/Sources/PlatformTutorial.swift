import SwiftUI

struct PlatformPluginInfo {
    let title: String
    let summary: String
    let steps: [String]
    let note: String
}

struct PlatformTutorialInfo {
    let summary: String
    let steps: [String]
    let tips: [String]
    let plugin: PlatformPluginInfo?

    init(summary: String, steps: [String], tips: [String], plugin: PlatformPluginInfo? = nil) {
        self.summary = summary
        self.steps = steps
        self.tips = tips
        self.plugin = plugin
    }
}

extension PlatformTarget {
    /// 四个平台的浏览器接管接入教程。
    var tutorial: PlatformTutorialInfo {
        switch self {
        case .douyin:
            return PlatformTutorialInfo(
                summary: "抖音接入分为两条通道：① 点击「打开创作者中心」自动启动 OpenLawyer 专用浏览器会话（默认 Edge，未安装自动用 Chrome 等）并登录创作者中心，用于发布视频和浏览器会话采集平台数据；② 评论管理、自动回复等网页端能力需要安装第三方「篡改猴 Tampermonkey」浏览器插件并启用 Bridge 油猴脚本。OpenLawyer 不保存账号密码。",
                steps: [
                    "点击下方「打开创作者中心」，OpenLawyer 会自动启动专用浏览器窗口（独立配置目录，默认 Edge）并打开抖音创作者中心；用抖音 App 扫码或手机号验证码登录，建议使用已完成实名、可正常发布作品的官方授权账号。",
                    "登录后确认顶部显示创作者账号、能进入「发布视频」页面；保持这个 Edge 窗口打开，不要退出登录。",
                    "回到这里点「检测登录」，提示「已检测到抖音登录 / 已接管」即接入成功。内容板块「平台数据 → 采集数据」也会使用同一浏览器会话读取作品与指标；发布时必须经你预览并确认后才会提交。",
                    "登录状态保存在本机独立浏览器配置目录，关闭窗口后下次会自动恢复；如果提示未登录或登录失效，再点「打开创作者中心」重新登录并点一次「检测登录」。",
                    "如需评论管理/自动回复，请继续完成下方「第三方浏览器插件」步骤；仅发布视频或采集平台数据可以不装插件。"
                ],
                tips: [
                    "OpenLawyer 不保存抖音账号密码，只在本机保存绑定标记与浏览器会话。",
                    "解绑只移除本机绑定标记，不会退出你的抖音账号；重新登录会生成新的会话。登录态保存在本机专用浏览器配置目录。",
                    "首次发布建议先用一条测试作品确认账号权限与发布流程。",
                    "第三方插件由你自行从浏览器扩展商店安装并审核权限；插件脚本只在本机浏览器中运行，关闭抖音页面或 Bridge 服务后即停止工作。"
                ],
                plugin: PlatformPluginInfo(
                    title: "第三方浏览器插件（Tampermonkey + Bridge 油猴脚本）",
                    summary: "用于抖音评论拉取、自动回复、回复草稿等网页端接口能力。插件和脚本不随安装包自动装入浏览器，需要律师手动安装一次；视频发布本身不依赖该插件。",
                    steps: [
                        "在 Edge 加载项商店或 Chrome 应用商店搜索并安装「篡改猴 Tampermonkey」扩展；安装后刷新已打开的抖音页面。",
                        "打开浏览器的扩展管理页（Edge：edge://extensions；Chrome：chrome://extensions），进入 Tampermonkey 详情，开启「允许访问文件网址 / 允许访问文件 URL」，并确认已允许用户脚本。",
                        "启动本机 Bridge 服务：打开「终端」，进入 OpenLawyer 仓库 tools 目录；若 douyin-comment-cli 目录不存在，先执行 bash install-douyin-comment-cli.sh 自动下载安装。然后进入 douyin-comment-cli，依次执行 npm install、cp config.example.json config.json，在 config.json 中填写 bridge.token（任意一串足够长的随机字符），再执行 node server.js；看到监听 127.0.0.1:19422 即成功。",
                        "回到 Tampermonkey 管理面板，新建脚本并粘贴仓库文件 tools/douyin-comment-cli/scripts/douyin.user.js 的全部内容，把脚本顶部 CONFIG.token 改成与 config.json 中 bridge.token 一致，保存并启用（脚本名显示为 Bridge: Douyin）。",
                        "在 Edge/Chrome 中打开并登录 https://www.douyin.com，保持页面不关闭；按 F12 打开 Console，看到 [Bridge] ✓ Registered with Bridge Server 表示插件已连上本机 Bridge。",
                        "在终端执行 node cli.js my，能返回抖音昵称即接入成功。之后回到 OpenLawyer 点「检测登录」即可识别。"
                    ],
                    note: "排错：提示 Unauthorized 说明两处 token 不一致；提示未连接请检查 Tampermonkey 的「用户连接」是否允许 127.0.0.1 和 localhost，以及是否已打开并登录 douyin.com；脚本升级后需在 Tampermonkey 中更新脚本。"
                )
            )
        case .wechat:
            return PlatformTutorialInfo(
                summary: "点击「打开创作者中心」自动启动 OpenLawyer 专用浏览器窗口（默认 Edge，未安装自动用 Chrome 等）登录微信视频号助手；发布与内容板块「采集数据」共用同一浏览器会话。",
                steps: [
                    "点击下方「打开创作者中心」，在自动打开的专用浏览器窗口中进入视频号助手（channels.weixin.qq.com），用微信扫码并在手机端确认登录。",
                    "确认进入视频号助手后台，能看到内容管理/发表动态入口；保持登录状态。",
                    "回到这里点「检测浏览器」，确认显示已登录后填写账号昵称并点「我已在浏览器登录，标记绑定」。内容板块「平台数据 → 采集数据」会使用同一会话读取作品指标。",
                    "发布时在成片审片通过后选择「视频号」，预览标题、封面和视频后人工确认提交；登录态保存在本机独立配置目录，失效时重新打开创作者中心扫码即可。"
                ],
                tips: [
                    "若微信账号尚未开通视频号或创作者身份，请先在手机微信中完成开通与实名。",
                    "视频号发布有时需要在手机端再次确认，属于平台安全验证，OpenLawyer 不会绕过。",
                    "本机不保存微信密码，只保存绑定标记与专用浏览器会话；会话目录位于本机应用支持目录，后台检测不会主动弹窗。"
                ]
            )
        case .xiaohongshu:
            return PlatformTutorialInfo(
                summary: "点击「打开创作者中心」自动启动 OpenLawyer 专用浏览器窗口（默认 Edge，未安装自动用 Chrome 等）登录小红书创作服务平台；发布与「采集数据」共用同一浏览器会话，所有发布动作先预览后确认。",
                steps: [
                    "点击下方「打开创作者中心」，在自动打开的专用浏览器窗口中进入小红书创作服务平台（creator.xiaohongshu.com），用小红书 App 扫码或手机号验证码登录。",
                    "登录后确认进入创作服务平台首页/发布笔记页面；建议提前完成实名认证，避免发布时被限制。",
                    "回到这里点「检测浏览器」，确认已进入创作者后台后，填写账号昵称并标记绑定。",
                    "发布时选择「小红书」，检查标题、话题、封面与视频；如平台弹出滑块/验证码，请在专用浏览器窗口中人工完成后重新检测。"
                ],
                tips: [
                    "小红书对发布频率和内容审核较敏感，建议控制发布节奏并先预览确认。",
                    "不保存账号密码；遇到安全验证请在浏览器中亲自完成。",
                    "登录失效时重新打开创作者中心登录，再回来检测浏览器。"
                ]
            )
        case .kuaishou:
            return PlatformTutorialInfo(
                summary: "点击「打开创作者中心」自动启动 OpenLawyer 专用浏览器窗口（默认 Edge，未安装自动用 Chrome 等）登录快手创作者服务平台；发布与「采集数据」共用同一浏览器会话，登录与验证始终在本机浏览器完成。",
                steps: [
                    "点击下方「打开创作者中心」，在自动打开的专用浏览器窗口中进入快手创作者服务平台（cp.kuaishou.com），用快手 App 扫码或手机号验证码登录。",
                    "登录后确认能进入「发布视频」页面并看到自己的创作者账号；首次使用可能需要在手机端完成创作者认证。",
                    "回到这里点「检测浏览器」，确认已进入创作者后台后，填写账号昵称并点「我已在浏览器登录，标记绑定」。",
                    "发布时选择「快手」，预览视频与文案后人工确认提交；出现短信/滑块验证时请在专用浏览器窗口中完成后再检测。"
                ],
                tips: [
                    "本机不保存快手账号密码，只保存绑定标记与浏览器会话。",
                    "若绑定后长期未使用，浏览器会话可能过期，重新登录并在 OpenLawyer 中点一次检测即可。",
                    "所有发布动作都需要你最终确认，不会自动对外发布。"
                ]
            )
        }
    }
}

/// 平台接入教程卡片（四个平台共用同一套排版，内容按平台不同）。
struct PlatformTutorialCard: View {
    let platform: PlatformTarget
    private let actions: AnyView?

    init(platform: PlatformTarget) {
        self.platform = platform
        self.actions = nil
    }

    init<V: View>(platform: PlatformTarget, @ViewBuilder actions: () -> V) {
        self.platform = platform
        self.actions = AnyView(actions())
    }

    private var info: PlatformTutorialInfo { platform.tutorial }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "graduationcap.fill")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(platform.tint)
                Text("\(platform.name)接入教程")
                    .scaledFont(size: 12.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text(platform == .douyin ? "浏览器接管 + 三方插件" : "浏览器接管登录")
                    .scaledMono(8.5)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(platform.tint.opacity(0.14)))
                    .foregroundStyle(platform.tint)
                Spacer()
            }
            Text(info.summary)
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(info.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(index + 1)")
                            .scaledFont(size: 10, weight: .bold, design: .rounded)
                            .foregroundStyle(platform.tint)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(platform.tint.opacity(0.14)))
                        Text(step)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.text.opacity(0.88))
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if let plugin = info.plugin {
                Divider().overlay(Theme.border.opacity(0.7))
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "puzzlepiece.extension.fill")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.amber)
                        Text(plugin.title)
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.text)
                    }
                    Text(plugin.summary)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(plugin.steps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .top, spacing: 7) {
                                Text("插件\(index + 1)")
                                    .scaledMono(8)
                                    .foregroundStyle(Theme.amber)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Theme.amber.opacity(0.14)))
                                Text(step)
                                    .scaledFont(size: 10)
                                    .foregroundStyle(Theme.text.opacity(0.88))
                                    .lineSpacing(3)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .scaledFont(size: 8.5)
                            .foregroundStyle(Theme.amber)
                            .padding(.top, 2)
                        Text(plugin.note)
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.panelAlt.opacity(0.75))
                )
            }

            Divider().overlay(Theme.border.opacity(0.7))

            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(info.tips.enumerated()), id: \.offset) { _, tip in
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .scaledFont(size: 8.5)
                            .foregroundStyle(Theme.muted)
                            .padding(.top, 2)
                        Text(tip)
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if let actions {
                actions
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(platform.tint.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(platform.tint.opacity(0.22), lineWidth: 1)
        )
    }
}
