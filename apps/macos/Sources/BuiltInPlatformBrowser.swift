import Foundation
import AppKit
import WebKit
import OpenLawyerCore

/// 抖音、视频号、小红书、快手的应用内浏览器会话：首次登录在可见内置窗口中完成，后续检测与数据采集在隐藏内置页面里自动执行，不占用鼠标/键盘。
@MainActor
enum BuiltInSocial {
    private struct Config {
        let target: PlatformTarget
        let name: String
        let creatorURL: String
        let collectURL: String
        let captureMatch: String
        let loginHints: [String]
        let sessionCookies: [String]
        let cookieDomain: String
        let requireCreatorUI: Bool
    }

    private static func config(for target: PlatformTarget) -> Config {
        switch target {
        case .douyin:
            return Config(
                target: .douyin, name: "抖音",
                creatorURL: "https://creator.douyin.com/creator-micro/content/upload",
                collectURL: "https://creator.douyin.com/creator-micro/content/manage",
                captureMatch: "work_list",
                loginHints: ["扫码登录", "登录后发布", "验证码登录"],
                sessionCookies: ["sessionid", "sessionid_ss", "sid_tt", "passport_csrf_token"],
                cookieDomain: "douyin.com",
                requireCreatorUI: false
            )
        case .wechat:
            return Config(
                target: .wechat, name: "视频号",
                creatorURL: "https://channels.weixin.qq.com/platform/post/create",
                collectURL: "https://channels.weixin.qq.com/platform/post/list",
                captureMatch: "post/post_list",
                loginHints: ["微信扫码登录", "扫码登录"],
                sessionCookies: ["sessionid"],
                cookieDomain: "weixin.qq.com",
                requireCreatorUI: true
            )
        case .xiaohongshu:
            return Config(
                target: .xiaohongshu, name: "小红书",
                creatorURL: "https://creator.xiaohongshu.com/publish/publish?source=official",
                collectURL: "https://creator.xiaohongshu.com/new/note-manager",
                captureMatch: "/api/galaxy/v2/creator/note/user/posted",
                loginHints: ["扫码登录", "登录后发布", "手机号登录"],
                sessionCookies: ["web_session"],
                cookieDomain: "xiaohongshu.com",
                requireCreatorUI: true
            )
        case .kuaishou:
            return Config(
                target: .kuaishou, name: "快手",
                creatorURL: "https://cp.kuaishou.com/article/publish/video",
                collectURL: "https://cp.kuaishou.com/article/manage/video",
                captureMatch: "/photo/list",
                loginHints: ["扫码登录", "手机号登录", "验证码登录", "立即登录", "登录后查看"],
                sessionCookies: ["kuaishou.web.cp.api_st", "kuaishou.web.cp.api_ph"],
                cookieDomain: "kuaishou.com",
                requireCreatorUI: true
            )
        }
    }

    static func openLogin(_ target: PlatformTarget) -> (ok: Bool, message: String) {
        let browserTarget: BuiltInBrowserTarget
        switch target {
        case .douyin: browserTarget = .douyin
        case .wechat: browserTarget = .wechat
        case .xiaohongshu: browserTarget = .xiaohongshu
        case .kuaishou: browserTarget = .kuaishou
        }
        BuiltInTabbedBrowserController.shared.open(browserTarget)
        return (true, "已在内置浏览器窗口中切换到「\(target.name)」标签页，请完成登录后点「检测浏览器」")
    }

    static func checkLogin(_ target: PlatformTarget, interactive: Bool = false) async -> PlatformSession {
        let cfg = config(for: target)
        let page = BuiltInWebPage(visible: false, title: "\(target.name)登录检测")
        defer { page.close() }
        do {
            guard let url = URL(string: cfg.creatorURL) else {
                return PlatformSession(platform: target, loggedIn: false, reason: "invalid_url", url: "", checkedAt: Date())
            }
            try await page.load(url, timeout: interactive ? 40 : 18)
            try? await Task.sleep(nanoseconds: interactive ? 2_200_000_000 : 900_000_000)
            var currentURL = page.currentURL
            var body = await page.bodyText()
            var cookies = await page.allCookies()
            func siteCookieNames(_ list: [HTTPCookie]) -> Set<String> {
                let domain = cfg.cookieDomain.lowercased()
                return Set(list.filter { cookie in
                    let d = cookie.domain.lowercased()
                    return d == domain || d.hasSuffix("." + domain) || d.hasSuffix(domain)
                }.map(\.name))
            }
            var cookieNames = siteCookieNames(cookies)
            var hasSessionCookie = cfg.sessionCookies.contains { cookieNames.contains($0) }
            var looksLoggedOut = isLoggedOut(url: currentURL, body: body, hints: cfg.loginHints)
            var fileCount = await fileInputCount(page)
            if cfg.requireCreatorUI, !looksLoggedOut, fileCount == 0 {
                // 等待创作者后台 SPA 渲染出上传控件（与既有浏览器检测保持一致）。
                let deadline = Date().addingTimeInterval(interactive ? 7 : 4)
                while Date() < deadline, !looksLoggedOut {
                    try? await Task.sleep(nanoseconds: 700_000_000)
                    currentURL = page.currentURL
                    body = await page.bodyText()
                    cookies = await page.allCookies()
                    cookieNames = siteCookieNames(cookies)
                    hasSessionCookie = cfg.sessionCookies.contains { cookieNames.contains($0) }
                    looksLoggedOut = isLoggedOut(url: currentURL, body: body, hints: cfg.loginHints)
                    fileCount = await fileInputCount(page)
                    if fileCount > 0 { break }
                }
            }
            let loggedIn = !looksLoggedOut && hasSessionCookie && (!cfg.requireCreatorUI || fileCount > 0)
            let reason = loggedIn ? "ok" : (looksLoggedOut ? "login_required" : "creator_ui_not_ready")
            await page.persistSessionCookies()
            if target == .douyin, loggedIn {
                BuiltInBrowserController.shared.reloadDouyinBridgePage()
            }
            return PlatformSession(
                platform: target,
                loggedIn: loggedIn,
                reason: reason,
                url: currentURL,
                checkedAt: Date()
            )
        } catch {
            return PlatformSession(
                platform: target,
                loggedIn: false,
                reason: "browser_unavailable",
                url: "",
                checkedAt: Date()
            )
        }
    }

    private static func isLoggedOut(url: String, body: String, hints: [String]) -> Bool {
        if url.contains("/login") || url.contains("login.html") || url.contains("passport.") { return true }
        if hints.contains(where: { body.contains($0) }) { return true }
        if body.contains("扫码登录") { return true }
        return false
    }

    private static func fileInputCount(_ page: BuiltInWebPage) async -> Int {
        let script = """
        (function(){
          const count = (doc, depth) => {
            if (!doc || depth > 2) return 0;
            let n = doc.querySelectorAll('input[type="file"]').length;
            try {
              for (const frame of doc.querySelectorAll('iframe')) {
                try { if (frame.contentDocument) n += count(frame.contentDocument, depth + 1); } catch(e) {}
              }
            } catch(e) {}
            return n;
          };
          return count(document, 0);
        })()
        """
        let value = try? await page.evaluate(script)
        return (value as? NSNumber)?.intValue ?? 0
    }

    // MARK: 数据采集

    static func collectMetrics() async -> (ok: Bool, message: String) {
        let now = Date().timeIntervalSince1970 * 1000
        var socialUpdates: [String: [HubMetricItem]] = [:]
        var details: [String: Any] = [:]
        var updated: [String] = []
        var failed: [String] = []

        for target in [PlatformTarget.xiaohongshu, .wechat, .kuaishou] {
            let cfg = config(for: target)
            let result = await collectByResponse(cfg)
            if let items = result.items {
                socialUpdates[target.rawValue] = items
                updated.append("\(cfg.name) \(items.count) 条")
                details[target.rawValue] = ["ok": true, "count": items.count]
            } else {
                failed.append("\(cfg.name)（\(result.error)）")
                details[target.rawValue] = ["ok": false, "error": result.error]
            }
        }

        let douyinResult = await collectDouyin()
        var douyinSuccess = false
        if let items = douyinResult.items {
            douyinSuccess = true
            updated.append("抖音 \(items.count) 条")
            details["douyin"] = ["ok": true, "count": items.count]
        } else {
            failed.append("抖音（\(douyinResult.error)）")
            details["douyin"] = ["ok": false, "error": douyinResult.error]
        }

        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let root = base.appendingPathComponent("OpenLawyer", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let socialURL = root.appendingPathComponent("social-metrics.json")
        let douyinURL = root.appendingPathComponent("douyin-metrics.json")

        if !socialUpdates.isEmpty {
            var platforms: [String: HubMetricSnapshot] = [:]
            if let data = try? Data(contentsOf: socialURL),
               let file = try? JSONDecoder().decode(SocialMetricsFile.self, from: data) {
                platforms = file.platforms
            }
            for (key, items) in socialUpdates {
                platforms[key] = HubMetricSnapshot(ts: now, items: items)
            }
            let file = SocialMetricsFile(updatedAt: now, platforms: platforms)
            if let data = try? JSONEncoder().encode(file) {
                try? data.write(to: socialURL, options: .atomic)
            }
        }
        if douyinSuccess, let items = douyinResult.items {
            var file = DouyinMetricsFile(snapshots: [])
            if let data = try? Data(contentsOf: douyinURL),
               let existing = try? JSONDecoder().decode(DouyinMetricsFile.self, from: data) {
                file = existing
            }
            let statsItems = items.map { item in
                DouyinVideoStat(
                    aweme_id: item.aweme_id,
                    desc: item.desc,
                    create_time: item.create_time,
                    stats: DouyinStats(
                        play_count: item.stats.play_count,
                        comment_count: item.stats.comment_count,
                        digg_count: item.stats.digg_count,
                        share_count: item.stats.share_count,
                        collect_count: item.stats.collect_count
                    )
                )
            }
            file.snapshots.append(DouyinSnapshot(ts: now, items: statsItems))
            if file.snapshots.count > 24 * 7 {
                file.snapshots = Array(file.snapshots.suffix(24 * 7))
            }
            if let data = try? JSONEncoder().encode(file) {
                try? data.write(to: douyinURL, options: .atomic)
            }
        }

        let message: String
        if !updated.isEmpty {
            message = "采集完成（内置浏览器）：\(updated.joined(separator: "、"))" + (failed.isEmpty ? "" : "；未更新：\(failed.joined(separator: "、"))（已保留旧数据）")
        } else {
            message = "未读取到新数据：\(failed.joined(separator: "、"))。请先在内置浏览器中登录对应平台创作者中心后重试。"
        }
        return (true, message)
    }

    private static func captureUserScript(matches: [String]) -> WKUserScript {
        let patternsJSON: String = {
            if let data = try? JSONSerialization.data(withJSONObject: matches),
               let text = String(data: data, encoding: .utf8) { return text }
            return "[]"
        }()
        let source = """
        (function(){
          if (window.__olCaptureInstalled) return;
          window.__olCaptureInstalled = true;
          let host = window;
          try { if (window.top && window.top !== window) host = window.top; } catch(e) { host = window; }
          try {
            if (!host.__olCaptured) host.__olCaptured = {};
            if (!host.__olUrls) host.__olUrls = [];
          } catch(e) {}
          const matches = \(patternsJSON);
          const store = (url, body) => { try { host.__olCaptured[url] = body; } catch(e) {} };
          const pushUrl = (url) => { try { if (url && !host.__olUrls.includes(url)) host.__olUrls.push(url); } catch(e) {} };
          const origFetch = window.fetch;
          if (origFetch) {
            window.fetch = async function(...args) {
              const res = await origFetch.apply(this, args);
              try {
                const url = typeof args[0] === 'string' ? args[0] : ((args[0] && args[0].url) || '');
                pushUrl(url);
                if (matches.some(m => url.includes(m))) {
                  res.clone().json().then(data => store(url, data)).catch(()=>{});
                }
              } catch(e) {}
              return res;
            };
          }
          const origOpen = XMLHttpRequest.prototype.open;
          const origSend = XMLHttpRequest.prototype.send;
          XMLHttpRequest.prototype.open = function(method, url) { this.__olUrl = url; pushUrl(url); return origOpen.apply(this, arguments); };
          XMLHttpRequest.prototype.send = function() {
            this.addEventListener('load', function() {
              try {
                const url = String(this.__olUrl || '');
                if (!matches.some(m => url.includes(m))) return;
                let body;
                try { body = (this.responseType && this.responseType !== 'text') ? this.response : this.responseText; } catch(e) { body = this.responseText; }
                if (typeof body === 'string') { try { body = JSON.parse(body); } catch(e) {} }
                store(url, body);
              } catch(e) {}
            });
            return origSend.apply(this, arguments);
          };
        })();
        """
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false)
    }

    private static func collectByResponse(_ cfg: Config) async -> (items: [HubMetricItem]?, error: String) {
        let page = BuiltInWebPage(visible: false, title: "\(cfg.name)数据采集", userScripts: [captureUserScript(matches: [cfg.captureMatch])])
        defer { page.close() }
        do {
            guard let url = URL(string: cfg.collectURL) else { return (nil, "页面地址格式不正确") }
            try await page.load(url, timeout: 45)
            let started = Date()
            var checkedLogout = false
            var captured: Any?
            while Date().timeIntervalSince(started) < 8, captured == nil {
                try? await Task.sleep(nanoseconds: 500_000_000)
                if !checkedLogout, Date().timeIntervalSince(started) >= 1.5 {
                    checkedLogout = true
                    let body = await page.bodyText()
                    if isLoggedOut(url: page.currentURL, body: body, hints: cfg.loginHints) {
                        return (nil, "需要先登录")
                    }
                }
                let raw = await page.evaluateString("JSON.stringify(window.__olCaptured || {})")
                if let data = raw.data(using: .utf8),
                   let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let key = dict.keys.first(where: { $0.contains(cfg.captureMatch) }) {
                    captured = dict[key]
                }
            }
            if captured == nil {
                let body = await page.bodyText()
                let urlsRaw = await page.evaluateString("JSON.stringify(window.__olUrls || [])")
                if isLoggedOut(url: page.currentURL, body: body, hints: cfg.loginHints) {
                    return (nil, "需要先登录")
                }
                return (nil, "未获取到作品接口数据（可能需要登录或平台页面结构变化）")
            }
            guard let items = parseMetrics(cfg.target, body: captured) else {
                let raw = String(data: (try? JSONSerialization.data(withJSONObject: captured, options: [])) ?? Data(), encoding: .utf8) ?? ""
                return (nil, "作品接口返回结构无法识别")
            }
            await page.persistSessionCookies()
            return (items, "")
        } catch {
            return (nil, "页面读取失败：\(error.localizedDescription)")
        }
    }

    private static func collectDouyin() async -> (items: [HubMetricItem]?, error: String) {
        let page = BuiltInWebPage(visible: false, title: "抖音数据采集")
        defer { page.close() }
        do {
            guard let url = URL(string: "https://creator.douyin.com/creator-micro/content/manage") else { return (nil, "页面地址格式不正确") }
            do {
                try await page.load(url, timeout: 45)
            } catch {
                throw error
            }
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            let body = await page.bodyText()
            if isLoggedOut(url: page.currentURL, body: body, hints: ["扫码登录", "验证码登录", "手机号登录", "登录后发布"]) {
                return (nil, "需要先登录")
            }
            let script = """
            const res = await fetch('https://creator.douyin.com/janus/douyin/creator/pc/work_list?status=0&count=12&max_cursor=0&scene=star_atlas&device_platform=android&aid=1128', { credentials: 'include' });
            const text = await res.text();
            return { ok: res.ok, status: res.status, text: text };
            """
            let result = try await page.callAsyncJavaScript(script, arguments: [:])
            guard let dict = result as? [String: Any], let ok = dict["ok"] as? Bool, ok, let text = dict["text"] as? String,
                  let data = text.data(using: .utf8) else {
                let status = (result as? [String: Any])?["status"] as? Int ?? 0
                return (nil, "作品接口返回异常（\(status)）")
            }
            let json = try? JSONSerialization.jsonObject(with: data)
            if let root = json as? [String: Any], let code = root["status_code"] as? Int, code != 0 {
                return (nil, "抖音接口错误 \(code)")
            }
            guard let items = parseMetrics(.douyin, body: json) else {
                return (nil, "抖音作品接口结构无法识别")
            }
            await page.persistSessionCookies()
            return (items, "")
        } catch {
            return (nil, "页面读取失败：\(error.localizedDescription)")
        }
    }

    // MARK: 解析（与 social-parsers.mjs 保持一致）

    private static func num(_ value: Any?) -> Int {
        if let n = value as? NSNumber { return Int(n.doubleValue) }
        if let s = value as? String, let d = Double(s) { return Int(d) }
        return 0
    }

    private static func numDouble(_ value: Any?) -> Double {
        if let n = value as? NSNumber { return n.doubleValue }
        if let s = value as? String, let d = Double(s) { return d }
        return 0
    }

    private static func text(_ value: Any?) -> String {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        if let v = value, !(v is NSNull) { return String(describing: v) }
        return ""
    }

    private static func parseMetrics(_ target: PlatformTarget, body: Any?) -> [HubMetricItem]? {
        guard let root = body as? [String: Any] else { return nil }
        let data = root["data"] as? [String: Any]
        switch target {
        case .xiaohongshu:
            guard let notes = data?["notes"] as? [[String: Any]] else { return nil }
            return notes.map { note in
                HubMetricItem(
                    aweme_id: text(note["id"]),
                    desc: text(note["display_title"]),
                    create_time: Double(num(note["visible_time"]) * 1000),
                    stats: HubMetricStats(
                        play_count: num(note["view_count"]),
                        comment_count: num(note["comments_count"]),
                        digg_count: num(note["likes"]),
                        share_count: num(note["shared_count"]),
                        collect_count: num(note["collected_count"])
                    )
                )
            }
        case .wechat:
            guard let list = data?["list"] as? [[String: Any]] else { return nil }
            return list.map { item in
                let descObj = item["desc"] as? [String: Any]
                let shortTitleArr = descObj?["shortTitle"] as? [[String: Any]]
                let shortTitle = shortTitleArr?.first?["shortTitle"] as? String
                let description = (descObj?["description"] as? String) ?? shortTitle ?? ""
                let firstLine = description.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return HubMetricItem(
                    aweme_id: text(item["objectId"]),
                    desc: firstLine,
                    create_time: Double(num(item["createTime"]) * 1000),
                    stats: HubMetricStats(
                        play_count: num(item["readCount"]),
                        comment_count: num(item["commentCount"]),
                        digg_count: num(item["likeCount"]),
                        share_count: num(item["forwardCount"]),
                        collect_count: num(item["favCount"])
                    )
                )
            }
        case .kuaishou:
            let list = (data?["list"] as? [[String: Any]]) ?? (data?["photoList"] as? [[String: Any]])
            guard let list else { return nil }
            return list.map { item in
                let rawTime: Any = item["createTime"] ?? item["timestamp"] ?? 0
                let rawText = text(rawTime)
                let time = rawText.count > 10 ? num(rawTime) : num(rawTime) * 1000
                let desc = (item["caption"] as? String) ?? (item["desc"] as? String) ?? (item["title"] as? String) ?? ""
                return HubMetricItem(
                    aweme_id: text(item["photoId"] ?? item["id"]),
                    desc: desc,
                    create_time: Double(time),
                    stats: HubMetricStats(
                        play_count: num(item["viewCount"] ?? item["playCount"]),
                        comment_count: num(item["commentCount"]),
                        digg_count: num(item["likeCount"]),
                        share_count: num(item["shareCount"]),
                        collect_count: num(item["collectCount"])
                    )
                )
            }
        case .douyin:
            guard let list = root["aweme_list"] as? [[String: Any]] else { return nil }
            return list.map { item in
                let stats = item["statistics"] as? [String: Any]
                return HubMetricItem(
                    aweme_id: text(item["aweme_id"]),
                    desc: text(item["desc"]),
                    create_time: numDouble(item["create_time"]),
                    stats: HubMetricStats(
                        play_count: num(stats?["play_count"]),
                        comment_count: num(stats?["comment_count"]),
                        digg_count: num(stats?["digg_count"]),
                        share_count: num(stats?["forward_count"] ?? stats?["share_count"]),
                        collect_count: num(stats?["collect_count"])
                    )
                )
            }
        }
    }
}
