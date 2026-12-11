import Foundation
import OpenLawyerCore

enum SocialMetricsStore {
    static func load() -> [String: HubMetricSnapshot] {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let url = base.appendingPathComponent("OpenLawyer/social-metrics.json")
        guard let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(SocialMetricsFile.self, from: data) else {
            return [:]
        }
        return file.platforms
    }
}
