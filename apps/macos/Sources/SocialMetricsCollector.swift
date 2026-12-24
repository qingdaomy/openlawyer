import Foundation

enum SocialMetricsCollector {
    /// Runs the browser-session collector. `interactive == false` only connects to
    /// an already-running OpenLawyer browser session and never opens a window.
    static func collect(interactive: Bool) -> (ok: Bool, message: String) {
        var args = ["--browser", PlatformBrowserSettings.browserKey]
        if !interactive { args.append("--no-launch") }
        let result = Toolbox.runPublisherScript("collect-social.mjs", arguments: args, timeout: 300)
        let text = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if let json = PlatformAdapter.lastJSON(result.output) {
            let ok = json["ok"] as? Bool ?? false
            if let message = json["message"] as? String, !message.isEmpty {
                return (ok, message)
            }
            if let error = json["error"] as? String {
                switch error {
                case "browser_not_running": return (false, "浏览器会话未启动，请先点「打开创作者中心」登录后再采集")
                case "browser_not_installed": return (false, "未检测到可用浏览器，请先安装 Edge 或 Chrome")
                default: return (false, "采集失败：\(error)")
                }
            }
        }
        if result.status == 2 {
            return (false, text.isEmpty ? "准备浏览器采集环境失败" : text)
        }
        if text.isEmpty {
            return (false, "采集失败（退出码 \(result.status)）")
        }
        return (result.status == 0, text)
    }
}
