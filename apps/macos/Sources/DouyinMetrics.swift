import Foundation

struct DouyinStats: Codable {
    var play_count: Int
    var comment_count: Int
    var digg_count: Int
    var share_count: Int
    var collect_count: Int
}

struct DouyinVideoStat: Codable, Identifiable {
    var aweme_id: String
    var desc: String
    var create_time: Double
    var stats: DouyinStats

    var id: String { aweme_id }
}

struct DouyinSnapshot: Codable {
    var ts: Double
    var items: [DouyinVideoStat]
}

struct DouyinMetricsFile: Codable {
    var snapshots: [DouyinSnapshot]
}

struct DouyinMetricsSummary {
    let latest: DouyinSnapshot
    let previous: DouyinSnapshot?

    var totalPlays: Int { latest.items.reduce(0) { $0 + $1.stats.play_count } }
    var totalComments: Int { latest.items.reduce(0) { $0 + $1.stats.comment_count } }
    var totalLikes: Int { latest.items.reduce(0) { $0 + $1.stats.digg_count } }

    var playDelta: Int {
        guard let previous else { return 0 }
        let old = previous.items.reduce(0) { $0 + $1.stats.play_count }
        return totalPlays - old
    }

    var topVideo: DouyinVideoStat? {
        latest.items.max { $0.stats.play_count < $1.stats.play_count }
    }

    var updatedAt: Date {
        Date(timeIntervalSince1970: latest.ts / 1000)
    }
}

enum DouyinMetricsStore {
    static func load() -> DouyinMetricsSummary? {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let url = base.appendingPathComponent("OpenLawyer/douyin-metrics.json")

        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(DouyinMetricsFile.self, from: data),
              let latest = file.snapshots.last else {
            return nil
        }

        return DouyinMetricsSummary(latest: latest, previous: file.snapshots.dropLast().last)
    }
}
