import Foundation

enum SocialMetricsCollector {
    /// 使用应用内 WKWebView 持久化会话采集平台数据；不启动外部浏览器，不占用鼠标。
    static func collect(interactive: Bool) async -> (ok: Bool, message: String) {
        await BuiltInSocial.collectMetrics()
    }
}
