import SwiftUI
import OpenLawyerCore

private struct MetricPlatform: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let tint: Color
    let metrics: [String]
}

struct MobileSocialMetrics: View {
    @EnvironmentObject var state: MobileState
    @State private var selected = "douyin"

    private let platformsMeta: [MetricPlatform] = [
        MetricPlatform(id: "douyin", name: "抖音", symbol: "music.note",
                       tint: MTheme.green, metrics: ["播放", "评论", "点赞", "收藏", "分享"]),
        MetricPlatform(id: "wechat", name: "视频号", symbol: "play.rectangle",
                       tint: MTheme.green, metrics: ["播放", "推荐", "评论", "点赞", "转发"]),
        MetricPlatform(id: "xiaohongshu", name: "小红书", symbol: "book.closed",
                       tint: MTheme.red, metrics: ["曝光", "阅读", "点赞", "收藏", "评论"]),
        MetricPlatform(id: "kuaishou", name: "快手", symbol: "bolt",
                       tint: MTheme.amber, metrics: ["播放", "点赞", "评论", "分享", "粉丝"])
    ]

    private var current: MetricPlatform {
        platformsMeta.first { $0.id == selected } ?? platformsMeta[0]
    }

    private var snapshot: HubMetricSnapshot? {
        state.socialMetrics?.byPlatform?[selected]
            ?? (selected == "douyin" ? state.socialMetrics?.latest : nil)
    }

    private var platforms: [SocialBinding] {
        state.socialMetrics?.platforms ?? []
    }

    private var bound: Bool {
        platforms.contains { $0.platform == selected }
    }

    private var totalPlays: Int {
        snapshot?.items.reduce(0) { $0 + $1.stats.play_count } ?? 0
    }
    private var totalComments: Int {
        snapshot?.items.reduce(0) { $0 + $1.stats.comment_count } ?? 0
    }
    private var totalLikes: Int {
        snapshot?.items.reduce(0) { $0 + $1.stats.digg_count } ?? 0
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                platformPicker

                if selected == "douyin" {
                    douyinContent
                } else {
                    plannedContent
                }

                platformStatusSection
            }
            .padding(14)
        }
        .background(MTheme.bg)
        .navigationTitle("新媒体数据")
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await state.loadMetrics() }
        .onAppear { Task { await state.loadMetrics() } }
    }

    // MARK: - 平台切换

    private var platformPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(platformsMeta) { platform in
                    Button {
                        selected = platform.id
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: platform.symbol)
                            Text(platform.name)
                            if platform.id != "douyin" {
                                Text(isBound(platform.id) ? "待采集" : "待登录")
                                    .font(.mono(7))
                                    .opacity(0.75)
                            }
                        }
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            Capsule().fill(selected == platform.id ? platform.tint.opacity(0.16) : MTheme.panel)
                        )
                        .overlay(
                            Capsule().stroke(
                                selected == platform.id ? platform.tint.opacity(0.45) : MTheme.border,
                                lineWidth: 1
                            )
                        )
                        .foregroundStyle(selected == platform.id ? MTheme.text : MTheme.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - 抖音

    private var douyinContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                MStat(value: "\(totalPlays)", label: "播放", symbol: "play.rectangle", tint: MTheme.accent)
                MStat(value: "\(totalComments)", label: "评论", symbol: "bubble.left", tint: MTheme.teal)
                MStat(value: "\(totalLikes)", label: "点赞", symbol: "heart", tint: MTheme.red)
            }

            HStack {
                Text("抖音作品")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                if let snapshot {
                    Text(Date(timeIntervalSince1970: snapshot.ts / 1000).formatted(date: .omitted, time: .shortened))
                        .font(.mono(9))
                        .foregroundStyle(MTheme.muted)
                }
                Spacer()
            }

            if let snapshot, !snapshot.items.isEmpty {
                ForEach(snapshot.items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.desc.isEmpty ? item.aweme_id : item.desc)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(MTheme.text)
                            .lineLimit(2)
                        Text(Date(timeIntervalSince1970: item.create_time).formatted(date: .abbreviated, time: .shortened))
                            .font(.mono(8))
                            .foregroundStyle(MTheme.muted)
                        HStack(spacing: 14) {
                            metric("播放", item.stats.play_count)
                            metric("评论", item.stats.comment_count)
                            metric("点赞", item.stats.digg_count)
                            metric("收藏", item.stats.collect_count)
                            metric("分享", item.stats.share_count)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()
                }
            } else {
                Text("还没有采集到抖音数据。Mac 每小时采集一次，稍后下拉刷新。")
                    .font(.system(size: 11))
                    .foregroundStyle(MTheme.muted)
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .mCard()
            }
        }
    }

    // MARK: - 其他平台预留

    private var plannedContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: current.symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(current.tint)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(current.tint.opacity(0.13)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(current.name)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MTheme.text)
                    Text(bound ? "发布已接入 · 数据待采集" : "发布已接入 · 等待你登录验证")
                        .font(.mono(9))
                        .foregroundStyle(bound ? MTheme.amber : MTheme.accent)
                }
                Spacer()
                Text(bound ? "待采集" : "待登录")
                    .font(.mono(8))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill((bound ? MTheme.amber : MTheme.accent).opacity(0.12)))
                    .foregroundStyle(bound ? MTheme.amber : MTheme.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mCard()

            HStack(spacing: 10) {
                capability("发布", bound ? "已接入 · 待首次发布验证" : "已接入 · 待登录验证", tint: bound ? MTheme.amber : MTheme.green)
                capability("数据", "待接入", tint: MTheme.muted)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("计划展示的指标")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92))], spacing: 8) {
                    ForEach(current.metrics, id: \.self) { item in
                        HStack(spacing: 5) {
                            Circle().fill(current.tint).frame(width: 5, height: 5)
                            Text(item)
                                .font(.system(size: 10.5))
                                .foregroundStyle(MTheme.secondary)
                            Spacer()
                            Text("--")
                                .font(.mono(9))
                                .foregroundStyle(MTheme.muted)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .background(MTheme.panelAlt)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
            }
            .mCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("接入流程")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                step(1, "在 Mac 设置 → 发布平台完成\(current.name)扫码登录")
                step(2, "首次发布后校准作品列表与字段映射")
                step(3, "Mac 每小时采集，手机通过 Hub 自动同步")
                if !bound {
                    Text("当前还没有绑定\(current.name)账号。")
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.amber)
                        .padding(.top, 2)
                }
            }
            .mCard()

            Text("这里不是假数据：没有采集到之前显示 --，不会用演示数字填充。")
                .font(.system(size: 9.5))
                .foregroundStyle(MTheme.muted)
        }
    }

    private func capability(_ label: String, _ value: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.mono(9))
                .foregroundStyle(MTheme.muted)
            Text(value)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(tint)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(MTheme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func step(_ index: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Text("\(index)")
                .font(.mono(8))
                .foregroundStyle(current.tint)
                .frame(width: 16, height: 16)
                .background(Circle().fill(current.tint.opacity(0.12)))
            Text(text)
                .font(.system(size: 10.5))
                .foregroundStyle(MTheme.secondary)
        }
    }

    // MARK: - 平台状态

    private var platformStatusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("平台账号")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MTheme.text)
                .padding(.top, 2)

            ForEach(platformsMeta) { platform in
                Button {
                    selected = platform.id
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: platform.symbol)
                            .font(.system(size: 12))
                            .foregroundStyle(isBound(platform.id) ? platform.tint : MTheme.muted)
                            .frame(width: 28, height: 28)
                            .background(Circle().fill((isBound(platform.id) ? platform.tint : MTheme.muted).opacity(0.12)))
                        Text(platform.name)
                            .font(.system(size: 11.5))
                            .foregroundStyle(MTheme.text)
                        Spacer()
                        Text(platform.id == "douyin" ? "数据已接入" : (isBound(platform.id) ? "发布已接 · 数据待接" : "待登录验证"))
                            .font(.mono(9))
                            .foregroundStyle(platform.id == "douyin" ? MTheme.green : (isBound(platform.id) ? MTheme.amber : MTheme.accent))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(MTheme.muted)
                    }
                    .mCard(padding: 10)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func isBound(_ id: String) -> Bool {
        platforms.contains { $0.platform == id }
    }

    private func metric(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("\(value)")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(MTheme.text)
            Text(label)
                .font(.mono(8))
                .foregroundStyle(MTheme.muted)
        }
    }
}
