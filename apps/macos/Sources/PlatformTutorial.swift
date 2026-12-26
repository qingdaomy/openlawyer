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
                summary: "抖音使用 OpenLawyer 内置浏览器登录；评论管理、自动回复、回复草稿与平台数据采集已预置，无需安装浏览器插件或运行终端命令。",
                steps: [],
                tips: [],
                plugin: PlatformPluginInfo(
                    title: "问题排查",
                    summary: "",
                    steps: [],
                    note: "问题排查：① 提示未连接：请确认已在内置浏览器登录抖音，重新点击「打开创作者中心」会自动重连。② 登录失效：重新点击「打开创作者中心」扫码登录后再点「检测登录」。③ 评论能力无响应：保持内置浏览器窗口或后台页面打开，稍候重试；仍无效时重新打开创作者中心。④ OpenLawyer 不保存抖音账号密码，只在本机保存内置浏览器会话。"
                )
            )
        case .wechat:
            return PlatformTutorialInfo(
                summary: "点击「打开创作者中心」自动启动 OpenLawyer 内置浏览器窗口登录微信视频号助手；发布与内容板块「采集数据」共用同一浏览器会话。",
                steps: [
                    "点击下方「打开创作者中心」，在自动打开的内置浏览器窗口中进入视频号助手（channels.weixin.qq.com），用微信扫码并在手机端确认登录。",
                    "确认进入视频号助手后台，能看到内容管理/发表动态入口；保持登录状态。",
                    "回到这里点「检测浏览器」，确认显示已登录后填写账号昵称并点「我已在浏览器登录，标记绑定」。内容板块「平台数据 → 采集数据」会使用同一会话读取作品指标。",
                    "发布时在成片审片通过后选择「视频号」，预览标题、封面和视频后人工确认提交；登录态保存在本机独立配置目录，失效时重新打开创作者中心扫码即可。"
                ],
                tips: [
                    "若微信账号尚未开通视频号或创作者身份，请先在手机微信中完成开通与实名。",
                    "视频号发布有时需要在手机端再次确认，属于平台安全验证，OpenLawyer 不会绕过。",
                    "本机不保存微信密码，只保存绑定标记与内置浏览器会话；会话目录位于本机应用支持目录，后台检测不会主动弹窗。"
                ]
            )
        case .xiaohongshu:
            return PlatformTutorialInfo(
                summary: "点击「打开创作者中心」自动启动 OpenLawyer 内置浏览器窗口登录小红书创作服务平台；发布与「采集数据」共用同一浏览器会话，所有发布动作先预览后确认。",
                steps: [
                    "点击下方「打开创作者中心」，在自动打开的内置浏览器窗口中进入小红书创作服务平台（creator.xiaohongshu.com），用小红书 App 扫码或手机号验证码登录。",
                    "登录后确认进入创作服务平台首页/发布笔记页面；建议提前完成实名认证，避免发布时被限制。",
                    "回到这里点「检测浏览器」，确认已进入创作者后台后，填写账号昵称并标记绑定。",
                    "发布时选择「小红书」，检查标题、话题、封面与视频；如平台弹出滑块/验证码，请在内置浏览器窗口中人工完成后重新检测。"
                ],
                tips: [
                    "小红书对发布频率和内容审核较敏感，建议控制发布节奏并先预览确认。",
                    "不保存账号密码；遇到安全验证请在浏览器中亲自完成。",
                    "登录失效时重新打开创作者中心登录，再回来检测浏览器。"
                ]
            )
        case .kuaishou:
            return PlatformTutorialInfo(
                summary: "点击「打开创作者中心」自动启动 OpenLawyer 内置浏览器窗口登录快手创作者服务平台；发布与「采集数据」共用同一浏览器会话，登录与验证始终在本机浏览器完成。",
                steps: [
                    "点击下方「打开创作者中心」，在自动打开的内置浏览器窗口中进入快手创作者服务平台（cp.kuaishou.com），用快手 App 扫码或手机号验证码登录。",
                    "登录后确认能进入「发布视频」页面并看到自己的创作者账号；首次使用可能需要在手机端完成创作者认证。",
                    "回到这里点「检测浏览器」，确认已进入创作者后台后，填写账号昵称并点「我已在浏览器登录，标记绑定」。",
                    "发布时选择「快手」，预览视频与文案后人工确认提交；出现短信/滑块验证时请在内置浏览器窗口中完成后再检测。"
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
                Text(platform == .douyin ? "内置浏览器预置" : "内置浏览器登录")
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

            if !info.steps.isEmpty {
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
            }

            if let plugin = info.plugin {
                Divider().overlay(Theme.border.opacity(0.7))
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: plugin.title.contains("排查") ? "exclamationmark.triangle.fill" : "puzzlepiece.extension.fill")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.amber)
                        Text(plugin.title)
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.text)
                    }
                    if !plugin.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(plugin.summary)
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.secondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !plugin.steps.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(plugin.steps.enumerated()), id: \.offset) { index, step in
                                HStack(alignment: .top, spacing: 7) {
                                    Text("步骤\(index + 1)")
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
                    }
                    if !plugin.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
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
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.panelAlt.opacity(0.75))
                )
            }

            if !info.tips.isEmpty {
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
