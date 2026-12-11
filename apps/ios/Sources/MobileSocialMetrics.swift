import SwiftUI
import OpenLawyerCore

struct MobileSocialMetrics: View {
    @EnvironmentObject var state: MobileState

    private var latest: HubMetricSnapshot? { state.socialMetrics?.latest }

    private var totalPlays: Int {
        latest?.items.reduce(0) { $0 + $1.stats.play_count } ?? 0
    }
    private var totalComments: Int {
        latest?.items.reduce(0) { $0 + $1.stats.comment_count } ?? 0
    }
    private var totalLikes: Int {
        latest?.items.reduce(0) { $0 + $1.stats.digg_count } ?? 0
    }
    private var playDelta: Int {
        guard let latest, let previous = state.socialMetrics?.previous else { return 0 }
        let old = previous.items.reduce(0) { $0 + $1.stats.play_count }
        return totalPlays - old
    }

    private var platforms: [SocialBinding] {
        state.socialMetrics?.platforms ?? []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 9) {
                    MStat(value: "\(totalPlays)", label: "播放", symbol: "play.rectangle", tint: MTheme.accent)
                    MStat(value: "\(totalComments)", label: "评论", symbol: "bubble.left", tint: MTheme.teal)
                    MStat(value: "\(totalLikes)", label: "点赞", symbol: "heart", tint: MTheme.red)
                }

                HStack {
                    Text("抖音数据")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MTheme.text)
                    if let latest {
                        Text(Date(timeIntervalSince1970: latest.ts / 1000).formatted(date: .omitted, time: .shortened))
                            .font(.mono(9))
                            .foregroundStyle(MTheme.muted)
                    }
                    Spacer()
                    if playDelta != 0 {
                        Text(playDelta > 0 ? "+\(playDelta) 播放" : "\(playDelta) 播放")
                            .font(.mono(9))
                            .foregroundStyle(playDelta > 0 ? MTheme.green : MTheme.amber)
                    }
                }
                .padding(.top, 2)

                if let latest, !latest.items.isEmpty {
                    ForEach(latest.items) { item in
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

                Text("平台账号")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                    .padding(.top, 2)

                VStack(spacing: 8) {
                    platformRow("抖音", symbol: "music.note", tint: MTheme.green,
                                bound: platforms.contains { $0.platform == "douyin" })
                    platformRow("视频号", symbol: "play.rectangle", tint: MTheme.green,
                                bound: platforms.contains { $0.platform == "wechat" })
                    platformRow("小红书", symbol: "book.closed", tint: MTheme.red,
                                bound: platforms.contains { $0.platform == "xiaohongshu" })
                    platformRow("快手", symbol: "bolt", tint: MTheme.amber,
                                bound: platforms.contains { $0.platform == "kuaishou" })
                }

                Text("视频号、小红书、快手的数据接口在账号登录后校准；当前展示的明细为抖音采集。")
                    .font(.system(size: 9.5))
                    .foregroundStyle(MTheme.muted)
                    .lineSpacing(3)
            }
            .padding(14)
        }
        .background(MTheme.bg)
        .navigationTitle("新媒体数据")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await state.loadMetrics() }
        .onAppear { Task { await state.loadMetrics() } }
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

    private func platformRow(_ name: String, symbol: String, tint: Color, bound: Bool) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .foregroundStyle(bound ? tint : MTheme.muted)
                .frame(width: 28, height: 28)
                .background(Circle().fill((bound ? tint : MTheme.muted).opacity(0.12)))
            Text(name)
                .font(.system(size: 11.5))
                .foregroundStyle(MTheme.text)
            Spacer()
            Text(bound ? "已绑定" : "未绑定")
                .font(.mono(9))
                .foregroundStyle(bound ? tint : MTheme.muted)
        }
        .mCard(padding: 10)
    }
}
