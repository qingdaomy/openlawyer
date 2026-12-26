import Foundation
import AppKit
import WebKit
import OpenLawyerCore

enum BuiltInBrowserError: LocalizedError {
    case timeout
    case navigationFailed(String)
    case invalidURL
    case javaScriptFailed(String)
    case closed

    var errorDescription: String? {
        switch self {
        case .timeout: return "内置浏览器加载超时"
        case .navigationFailed(let message): return "内置浏览器加载失败：\(message)"
        case .invalidURL: return "地址格式不正确"
        case .javaScriptFailed(let message): return "页面脚本执行失败：\(message)"
        case .closed: return "内置浏览器窗口已关闭"
        }
    }
}

/// 应用内 WKWebView 页面。隐藏模式窗口位于屏幕外且不接收鼠标/键盘事件，不占用律师的鼠标与前台窗口。
@MainActor
final class BuiltInWebPage: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler, NSWindowDelegate {
    let webView: WKWebView
    let window: NSWindow
    let visible: Bool
    var onClose: (() -> Void)?
    private var loadContinuation: CheckedContinuation<Void, Error>?
    private var loadTimeoutWorkItem: DispatchWorkItem?
    private var loadFinished = false

    init(visible: Bool, title: String = "OpenLawyer 内置浏览器", size: NSSize = NSSize(width: 1180, height: 760), userScripts: [WKUserScript] = []) {
        self.visible = visible
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        for script in userScripts {
            configuration.userContentController.addUserScript(script)
        }
        let frame = visible ? NSRect(origin: .zero, size: size) : NSRect(x: -30000, y: -30000, width: 1280, height: 900)
        self.webView = WKWebView(frame: frame, configuration: configuration)
        self.window = NSWindow(
            contentRect: frame,
            styleMask: visible ? [.titled, .closable, .resizable, .miniaturizable] : [.borderless],
            backing: .buffered,
            defer: false
        )
        super.init()
        self.webView.navigationDelegate = self
        self.webView.uiDelegate = self
        self.webView.configuration.userContentController.add(self, name: "openLawyerGM")
        self.webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
        self.webView.autoresizingMask = [.width, .height]
        self.window.contentView = self.webView
        self.window.isReleasedWhenClosed = false
        self.window.delegate = self
        if visible {
            self.window.title = title
            self.window.minSize = NSSize(width: 720, height: 520)
            self.window.center()
        } else {
            self.window.title = title
            self.window.isOpaque = false
            self.window.alphaValue = 0.01
            self.window.ignoresMouseEvents = true
            self.window.hasShadow = false
            self.window.collectionBehavior = [.auxiliary, .ignoresCycle]
            self.window.orderFrontRegardless()
        }
    }

    func showAndActivate() {
        guard visible else { return }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func load(_ url: URL, timeout: TimeInterval = 45) async throws {
        loadFinished = false
        loadTimeoutWorkItem?.cancel()
        if let existing = loadContinuation {
            loadContinuation = nil
            existing.resume(throwing: BuiltInBrowserError.timeout)
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.loadContinuation = continuation
            let work = DispatchWorkItem { [weak self] in
                Task { @MainActor in
                    guard let self, let pending = self.loadContinuation else { return }
                    self.loadContinuation = nil
                    pending.resume(throwing: BuiltInBrowserError.timeout)
                }
            }
            self.loadTimeoutWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: work)
            self.webView.load(URLRequest(url: url))
        }
    }

    func evaluate(_ script: String) async throws -> Any? {
        try await withCheckedThrowingContinuation { continuation in
            webView.evaluateJavaScript(script) { result, error in
                if let error {
                    continuation.resume(throwing: BuiltInBrowserError.javaScriptFailed(error.localizedDescription))
                } else {
                    continuation.resume(returning: result)
                }
            }
        }
    }

    func evaluateString(_ script: String) async -> String {
        let value = try? await evaluate(script)
        if let string = value as? String { return string }
        return ""
    }

    func callAsyncJavaScript(_ body: String, arguments: [String: Any] = [:]) async throws -> Any? {
        try await webView.callAsyncJavaScript(body, arguments: arguments, in: nil, contentWorld: .page)
    }

    var currentURL: String { webView.url?.absoluteString ?? "" }
    var currentTitle: String { webView.title ?? "" }

    func bodyText() async -> String {
        // 视频号等平台把主内容放在同源 iframe 中，需合并主文档与同源子框架可见文本。
        let script = """
        (function(){
          const collect = (doc, depth) => {
            let text = doc && doc.body ? doc.body.innerText : '';
            if (depth > 2 || !doc) return text;
            try {
              for (const frame of doc.querySelectorAll('iframe')) {
                let sub = null;
                try { sub = frame.contentDocument; } catch(e) { sub = null; }
                if (!sub) continue;
                const t = collect(sub, depth + 1);
                if (t) text += '\n' + t;
              }
            } catch(e) {}
            return text;
          };
          return collect(document, 0);
        })()
        """
        let value = try? await evaluate(script)
        return (value as? String) ?? ""
    }

    func allCookies() async -> [HTTPCookie] {
        await withCheckedContinuation { continuation in
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                continuation.resume(returning: cookies)
            }
        }
    }

    func setCookie(_ cookie: HTTPCookie) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            webView.configuration.websiteDataStore.httpCookieStore.setCookie(cookie) {
                continuation.resume()
            }
        }
    }

    /// 把站点签发的会话 Cookie 转为持久 Cookie，关闭应用/重启后仍可自动复用登录态。
    func persistSessionCookies() async {
        let cookies = await allCookies()
        let minimumExpiry = Date().addingTimeInterval(30 * 24 * 3600)
        for cookie in cookies {
            let needsPersist: Bool
            if let expires = cookie.expiresDate {
                needsPersist = expires < minimumExpiry
            } else {
                needsPersist = true
            }
            guard needsPersist, var properties = cookie.properties else { continue }
            properties[.expires] = minimumExpiry
            if let updated = HTTPCookie(properties: properties) {
                await setCookie(updated)
            }
        }
    }

    func waitFor(conditionJavaScript: String, timeout: TimeInterval, interval: TimeInterval = 0.35) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let value = try? await evaluate("Boolean(\(conditionJavaScript))")
            if let bool = value as? Bool, bool { return true }
            if let number = value as? NSNumber, number.boolValue { return true }
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
        return false
    }

    func close() {
        loadTimeoutWorkItem?.cancel()
        if let pending = loadContinuation {
            loadContinuation = nil
            pending.resume(throwing: BuiltInBrowserError.closed)
        }
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "openLawyerGM")
        window.delegate = nil
        window.orderOut(nil)
        window.close()
    }

    // MARK: WKScriptMessageHandler（抖音 Bridge 的 GM_xmlhttpRequest 原生桥）

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "openLawyerGM",
              let body = message.body as? [String: Any],
              let id = body["id"] as? Int,
              let urlString = body["url"] as? String,
              let url = URL(string: urlString) else { return }
        let method = (body["method"] as? String) ?? "GET"
        let headerDict = body["headers"] as? [String: Any] ?? [:]
        let payload = body["data"] as? String
        Task { @MainActor in
            var request = URLRequest(url: url)
            request.httpMethod = method
            request.timeoutInterval = 60
            request.cachePolicy = .reloadIgnoringLocalCacheData
            for (key, value) in headerDict {
                request.setValue(String(describing: value), forHTTPHeaderField: key)
            }
            if let payload, method != "GET", method != "HEAD" {
                request.httpBody = payload.data(using: .utf8)
            }
            let config = URLSessionConfiguration.ephemeral
            config.connectionProxyDictionary = [:]
            config.timeoutIntervalForRequest = 60
            let session = URLSession(configuration: config)
            defer { session.finishTasksAndInvalidate() }
            var status = 0
            var responseText = ""
            do {
                let (data, response) = try await session.data(for: request)
                status = (response as? HTTPURLResponse)?.statusCode ?? 0
                responseText = String(data: data, encoding: .utf8) ?? ""
            } catch {
                status = 0
                responseText = "{\"error\":\"\(error.localizedDescription)\"}"
            }
            let result: [String: Any] = [
                "status": status,
                "responseText": responseText,
                "responseHeaders": [:]
            ]
            guard let jsonData = try? JSONSerialization.data(withJSONObject: result),
                  let json = String(data: jsonData, encoding: .utf8) else { return }
            _ = try? await self.evaluate("if(window.__olGMResolve){window.__olGMResolve(\(id), \(json));}")
        }
    }

    // MARK: WKNavigationDelegate

    private static func isAllowedURL(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        return ["http", "https", "about", "blob", "data"].contains(scheme)
    }

    /// 拦截页面里的 App 协议跳转（bytedance://、bitbrowser:// 等），避免 macOS 弹出系统错误提示。
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, !Self.isAllowedURL(url) {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadTimeoutWorkItem?.cancel()
        if let continuation = loadContinuation {
            loadContinuation = nil
            continuation.resume()
        }
        Task { await persistSessionCookies() }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishLoad(with: error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain, ns.code == NSURLErrorCancelled { return }
        finishLoad(with: error)
    }

    private func finishLoad(with error: Error) {
        loadTimeoutWorkItem?.cancel()
        if let continuation = loadContinuation {
            loadContinuation = nil
            continuation.resume(throwing: BuiltInBrowserError.navigationFailed(error.localizedDescription))
        }
    }

    // MARK: WKUIDelegate

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url, Self.isAllowedURL(url) {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    // MARK: NSWindowDelegate

    func windowWillClose(_ notification: Notification) {
        loadTimeoutWorkItem?.cancel()
        if let pending = loadContinuation {
            loadContinuation = nil
            pending.resume(throwing: BuiltInBrowserError.closed)
        }
        let page = self
        Task { @MainActor in
            await page.persistSessionCookies()
            page.onClose?()
        }
    }
}

/// 管理首次登录的可见内置浏览器窗口。登录态保存在应用内置 WebKit 持久化存储中。
@MainActor
final class BuiltInBrowserController {
    static let shared = BuiltInBrowserController()
    private var douyinBridgePage: BuiltInWebPage?
    private var prewarmPage: BuiltInWebPage?
    private var didPrewarm = false

    var hasVisibleLoginWindow: Bool {
        BuiltInTabbedBrowserController.shared.hasVisibleWindow
    }

    /// 应用启动后预热 WebKit 进程，首次打开内置浏览器可少等待 WebView/网络进程初始化。
    func prewarm() {
        guard !didPrewarm else { return }
        didPrewarm = true
        let page = BuiltInWebPage(visible: false, title: "OpenLawyer WebKit 预热")
        prewarmPage = page
        if let url = URL(string: "about:blank") {
            Task { try? await page.load(url, timeout: 10) }
        }
    }

    /// 抖音内置浏览器预置：自动启动本机 Bridge 服务，并在隐藏内置页面打开已登录抖音会话运行预置 Bridge 脚本。
    func ensureDouyinBridgePage() {
        let scripts = DouyinBridgeRuntime.shared.userScripts()
        if let existing = douyinBridgePage {
            if existing.currentURL.isEmpty, let url = URL(string: "https://www.douyin.com/") {
                Task { try? await existing.load(url) }
            }
            return
        }
        let page = BuiltInWebPage(visible: false, title: "抖音评论 Bridge 后台会话", userScripts: scripts)
        douyinBridgePage = page
        page.onClose = { [weak self] in
            Task { @MainActor in self?.douyinBridgePage = nil }
        }
        if let url = URL(string: "https://www.douyin.com/") {
            Task { try? await page.load(url, timeout: 45) }
        }
    }

    func reloadDouyinBridgePage() {
        ensureDouyinBridgePage()
        guard let page = douyinBridgePage, let url = URL(string: "https://www.douyin.com/") else { return }
        Task { try? await page.load(url, timeout: 45) }
    }

}

// MARK: - 中国裁判文书网（内置浏览器）

@MainActor
enum BuiltInWenshu {
    static let searchURL = "https://wenshu.court.gov.cn/website/wenshu/181217BMTKHNT2W0/index.html"
    private static let resetStorageKeys = ["$listPageSearchItem", "$listparams", "wenshuListInfo", "$isRefreshPage", "$refreshPageTime", "params"]

    static func openLogin() {
        BuiltInTabbedBrowserController.shared.open(.wenshu)
    }

    private static func jsQuote(_ value: String) -> String {
        if let data = try? JSONSerialization.data(withJSONObject: [value], options: []),
           let text = String(data: data, encoding: .utf8), text.count >= 2 {
            return String(text.dropFirst().dropLast())
        }
        return "\"\""
    }

    private static func isLoginURL(_ url: String) -> Bool {
        url.contains("181010CARHS5BS3C") || url.contains("open=login") || url.contains("open=reg")
    }

    private static func looksNeedLogin(body: String) -> Bool {
        let head = String(body.prefix(600))
        if head.range(of: "返回首页\\s*注册", options: .regularExpression) != nil { return true }
        if (body.contains("扫码登录") || body.contains("用户登录") || body.contains("请登录")) && !body.contains("退出") { return true }
        return false
    }

    private static func resolveCause(_ page: BuiltInWebPage, cause: String) async -> (key: String, id: String)? {
        let script = """
        (function(){
          const name = \(jsQuote(cause));
          const dic = window.wenshulist && window.wenshulist.dic;
          if (!dic) return null;
          const map = dic.ayNameKeyMap || {};
          let item = map[name];
          if (!item) {
            const all = Object.values(dic.ayValueMap || {});
            item = all.find(v => v && v.text === name) || all.find(v => v && v.text && (v.text.includes(name) || name.includes(v.text)));
          }
          if (!item || !item.id || item.id === '-1') return null;
          let depth = 0, parent = item.parent;
          while (parent && dic.ayValueMap && dic.ayValueMap[parent]) { depth += 1; parent = dic.ayValueMap[parent].parent; }
          return JSON.stringify({ key: 's' + (11 + depth), id: String(item.id) });
        })()
        """
        guard let raw = try? await page.evaluate(script) as? String,
              let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let key = obj["key"] as? String, let id = obj["id"] as? String else { return nil }
        return (key, id)
    }

    private static func resolveRegion(_ page: BuiltInWebPage, province: String, city: String) async -> [String: String]? {
        let pJSON = jsQuote(province)
        let cJSON = jsQuote(city)
        let script = """
        (function(){
          const provinceName = \(pJSON), cityName = \(cJSON);
          const areas = (window.wenshulist && window.wenshulist.areas) || [];
          const norm = (v) => String(v || '').replace(/[省市]$/g, '');
          const findArea = (name) => areas.find(a => a.dataValue === name || a.title === name || norm(a.dataValue) === norm(name) || norm(a.title) === norm(name));
          let area = provinceName ? findArea(provinceName) : null;
          const getFy = (parentCode) => {
            let list = [];
            try {
              $.WebSite.getData({
                cfg: 'com.lawyee.judge.dc.parse.dto.LoadDicDsoDTO@loadFyByCode',
                param: { parentCode },
                async: false,
                rollback: (data) => { list = (data && data.fy) || []; },
              });
            } catch(e) {}
            return list;
          };
          if (!area && cityName) {
            for (const candidate of areas) {
              const fy = getFy(candidate.fyCode);
              const hit = fy.find(f => (f.name || '').includes(norm(cityName)));
              if (hit) return JSON.stringify({ s33: candidate.dataValue, s39: String(hit.code || ''), s2: hit.name || cityName });
            }
            return JSON.stringify({ s2: cityName });
          }
          if (!area) return null;
          const out = { s33: area.dataValue };
          if (cityName) {
            const fyList = getFy(area.fyCode);
            const hit = fyList.find(f => (f.name || '').includes(cityName) || (f.name || '').includes(norm(cityName)));
            if (hit && hit.code) out.s39 = String(hit.code);
            else out.s2 = cityName;
          }
          return JSON.stringify(out);
        })()
        """
        guard let raw = try? await page.evaluate(script) as? String,
              let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var result: [String: String] = [:]
        for (k, v) in obj { result[k] = String(describing: v) }
        return result
    }

    private static func encodedQuery(_ items: [(String, String?)]) -> String {
        var pairs: [String] = []
        for (key, value) in items {
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { continue }
            let escaped = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
            pairs.append("\(key)=\(escaped)")
        }
        return pairs.joined(separator: "&")
    }

    private static let clearStorageScript: WKUserScript = {
        let keysJSON = "[" + resetStorageKeys.map { "\"\($0)\"" }.joined(separator: ",") + "]"
        let source = "(function(){ try { const keys = \(keysJSON); keys.forEach(k => localStorage.removeItem(k)); } catch(e) {} })();"
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
    }()

    static func search(_ request: CaseSearchRequest) async -> CaseSearchResponse {
        let query = request.query.trimmingCharacters(in: .whitespacesAndNewlines)
        let cause = request.cause?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var province = request.province?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var city = request.city?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let region = request.region?.trimmingCharacters(in: .whitespacesAndNewlines), !region.isEmpty, province.isEmpty, city.isEmpty {
            if region.hasSuffix("省") || region.hasSuffix("自治区") || region.hasSuffix("特别行政区") || ["北京市", "天津市", "上海市", "重庆市"].contains(region) {
                province = region
            } else if region.hasSuffix("市") {
                city = region
            }
        }
        let page = BuiltInWebPage(visible: false, title: "裁判文书网检索", userScripts: [clearStorageScript])
        defer { page.close() }
        do {
            var causeResolved: (key: String, id: String)?
            var regionResolved: [String: String]?
            if !cause.isEmpty || !province.isEmpty || !city.isEmpty {
                try await page.load(URL(string: searchURL)!, timeout: 30)
                try? await Task.sleep(nanoseconds: 1_800_000_000)
                if isLoginURL(page.currentURL) {
                    return CaseSearchResponse(ok: false, count: 0, items: [], needLogin: true, message: "登录状态已失效，请在 设置 → 案例检索 点击「打开登录」，在内置浏览器中完成中国裁判文书网登录后重试", query: nil)
                }
                if !cause.isEmpty {
                    causeResolved = await resolveCause(page, cause: cause)
                }
                if !province.isEmpty || !city.isEmpty {
                    regionResolved = await resolveRegion(page, province: province, city: city)
                }
            }
            var effectiveQuery = query
            if !cause.isEmpty && causeResolved == nil {
                let fallback = cause
                    .replacingOccurrences(of: "类?犯罪$", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "类案件$", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "类案$", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "罪$", with: "", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !fallback.isEmpty {
                    effectiveQuery = [effectiveQuery, fallback].filter { !$0.isEmpty }.joined(separator: " ")
                }
            }
            if (!province.isEmpty || !city.isEmpty), regionResolved == nil {
                return CaseSearchResponse(ok: false, count: 0, items: [], needLogin: false, message: "未能解析地区「\(province.isEmpty ? city : province)」，请填写标准省级或地市名称，例如：山东省、青岛市", query: nil)
            }
            let scopeMap: [(String, String)] = [
                ("全文", "s21"), ("首部", "s22"), ("当事人段", "s53"), ("诉讼记录", "s23"),
                ("事实", "s25"), ("理由", "s26"), ("判决结果", "s27"), ("尾部", "s28"), ("其他", "s54")
            ]
            let scopeKey = scopeMap.first { $0.0 == (request.keywordScope ?? "全文") }?.1 ?? "s21"
            var parts: [(String, String?)] = []
            if !effectiveQuery.isEmpty { parts.append((scopeKey, effectiveQuery)) }
            if !cause.isEmpty, let resolved = causeResolved {
                parts.append(("s16", cause))
                parts.append((resolved.key, resolved.id))
            }
            if province.isEmpty && city.isEmpty, let regionResolved {
                if let s33 = regionResolved["s33"] { parts.append(("s33", s33)) }
                if let s39 = regionResolved["s39"] { parts.append(("s39", s39)) }
                else if let s2 = regionResolved["s2"] { parts.append(("s2", s2)) }
            } else if !province.isEmpty || !city.isEmpty, let regionResolved {
                if let s33 = regionResolved["s33"] { parts.append(("s33", s33)) }
                if let s39 = regionResolved["s39"] { parts.append(("s39", s39)) }
                else if let s2 = regionResolved["s2"] { parts.append(("s2", s2)) }
            }
            parts.append(("s1", request.caseName))
            parts.append(("s7", request.caseNo))
            parts.append(("s2", request.courtName))
            parts.append(("s4", request.courtLevel))
            parts.append(("s8", request.caseType))
            parts.append(("s9", request.procedureType))
            parts.append(("s6", request.documentType))
            parts.append(("cprqStart", request.dateFrom))
            parts.append(("cprqEnd", request.dateTo))
            parts.append(("s44", request.caseLevel))
            parts.append(("s43", request.publicType))
            parts.append(("s18", request.judge))
            parts.append(("s20", request.lawFirm))
            parts.append(("s19", request.lawyer))
            parts.append(("flyj", request.legalBasis))
            let pageId = "ol\(Int(Date().timeIntervalSince1970 * 1000))\(Int.random(in: 0..<100000))"
            guard var components = URLComponents(string: searchURL) else {
                return CaseSearchResponse(ok: false, count: 0, items: [], needLogin: false, message: "检索地址格式错误", query: nil)
            }
            var queryItems: [URLQueryItem] = [URLQueryItem(name: "pageId", value: pageId)]
            for (key, value) in parts {
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { continue }
                queryItems.append(URLQueryItem(name: key, value: value))
            }
            components.queryItems = queryItems
            guard let targetURL = components.url else {
                return CaseSearchResponse(ok: false, count: 0, items: [], needLogin: false, message: "检索条件格式错误", query: nil)
            }
            // 站点旧检索条件由注入脚本在页面加载前清空，避免旧条件叠加。
            try await page.load(targetURL, timeout: 35)
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if isLoginURL(page.currentURL) {
                return CaseSearchResponse(ok: false, count: 0, items: [], needLogin: true, message: "登录状态已失效，请在 设置 → 案例检索 点击「打开登录」，在内置浏览器中完成中国裁判文书网登录后重试", query: nil)
            }
            var sawResults = false
            var sawEmpty = false
            for _ in 0..<12 {
                try? await Task.sleep(nanoseconds: 800_000_000)
                let countValue = try? await page.evaluate("document.querySelectorAll('.LM_list').length")
                let count = (countValue as? NSNumber)?.intValue ?? 0
                if count > 0 { sawResults = true; break }
                let body = await page.bodyText()
                if body.contains("暂无数据") { sawEmpty = true; break }
                let lower = body.lowercased()
                if lower.contains("请登录") || lower.contains("扫码登录") || lower.contains("用户登录") || lower.contains("验证码") {
                    return CaseSearchResponse(ok: false, count: 0, items: [], needLogin: true, message: "中国裁判文书网需要登录或人工验证，请点击「打开登录」在内置浏览器中完成登录后重试", query: nil)
                }
            }
            if !sawResults {
                let body = await page.bodyText()
                let excerpts = body.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                let needLogin = !sawEmpty && (excerpts.contains("登录") || excerpts.contains("验证"))
                return CaseSearchResponse(
                    ok: sawEmpty,
                    count: 0,
                    items: [],
                    needLogin: needLogin,
                    message: sawEmpty ? "中国裁判文书网未检索到相关文书" : (needLogin ? "中国裁判文书网需要登录或人工验证，请点击「打开登录」在内置浏览器中完成登录后重试" : "暂未获取到检索结果（页面状态：\(String(excerpts.prefix(140)))）"),
                    query: nil
                )
            }
            let totalText = await page.evaluateString("(document.querySelector('.con_right') ? document.querySelector('.con_right').innerText : '')")
            var total = 0
            if let regex = try? NSRegularExpression(pattern: "共检索到\\s*(\\d+)\\s*篇"),
               let match = regex.firstMatch(in: totalText, range: NSRange(location: 0, length: (totalText as NSString).length)),
               let range = Range(match.range(at: 1), in: totalText) {
                total = Int(totalText[range]) ?? 0
            }
            let limit = max(1, min(request.limit ?? 10, 100))
            let targetCount = min(limit, total > 0 ? total : limit)
            var collected: [CaseSearchItem] = []
            var seen = Set<String>()
            func appendItems(_ items: [CaseSearchItem]) {
                for item in items {
                    guard seen.insert(item.id).inserted else { continue }
                    collected.append(item)
                    if collected.count >= targetCount { break }
                }
            }
            appendItems(await extractItems(page, cap: targetCount))
            var guardPages = 0
            while collected.count < targetCount, guardPages < 40 {
                guardPages += 1
                let before = await page.evaluateString("(document.querySelector('.LM_list .ListSelect') ? (document.querySelector('.LM_list .ListSelect').getAttribute('data-value') || '') : '')")
                let clickResult = await page.evaluateString("""
                (function(){
                  const btns = Array.from(document.querySelectorAll('.pageButton'));
                  const b = btns.find(el => ((el.textContent || '').trim()).includes('下一页'));
                  if (!b) return 'none';
                  if ((b.className || '').includes('disabled')) return 'disabled';
                  b.click();
                  return 'clicked';
                })()
                """)
                if clickResult != "clicked" { break }
                var changed = false
                for _ in 0..<20 {
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    let after = await page.evaluateString("(document.querySelector('.LM_list .ListSelect') ? (document.querySelector('.LM_list .ListSelect').getAttribute('data-value') || '') : '')")
                    if !after.isEmpty, after != before { changed = true; break }
                }
                if !changed { break }
                appendItems(await extractItems(page, cap: targetCount - collected.count))
            }
            await page.persistSessionCookies()
            let finalCount = total > 0 ? total : collected.count
            let queryLabel = describeQuery(query: effectiveQuery, cause: cause, province: province, city: city, request: request)
            return CaseSearchResponse(
                ok: true,
                count: finalCount,
                items: collected,
                needLogin: false,
                message: "已从中国裁判文书网检索到 \(finalCount) 篇文书",
                query: queryLabel
            )
        } catch {
            return CaseSearchResponse(ok: false, count: 0, items: [], needLogin: false, message: "裁判文书网检索失败：\(error.localizedDescription)", query: nil)
        }
    }

    private static func describeQuery(query: String, cause: String, province: String, city: String, request: CaseSearchRequest) -> String {
        var bits: [String] = []
        if !query.isEmpty { bits.append(query) }
        if !cause.isEmpty { bits.append(cause) }
        if let party = request.party, !party.isEmpty { bits.append("当事人：" + party) }
        if let firm = request.lawFirm, !firm.isEmpty { bits.append("律所：" + firm) }
        if let lawyer = request.lawyer, !lawyer.isEmpty { bits.append("律师：" + lawyer) }
        if !province.isEmpty { bits.append(province) }
        if !city.isEmpty { bits.append(city) }
        if let from = request.dateFrom, !from.isEmpty { bits.append("\(from) 至 \(request.dateTo ?? "不限")") }
        return bits.isEmpty ? "高级检索" : bits.joined(separator: " · ")
    }

    private static func extractItems(_ page: BuiltInWebPage, cap: Int) async -> [CaseSearchItem] {
        let script = """
        JSON.stringify(Array.from(document.querySelectorAll('.LM_list')).slice(0, \(max(1, cap))).map((node) => {
          const link = node.querySelector('.list_title h4 a.caseName') || node.querySelector('.list_title h4 a');
          let href = link ? (link.getAttribute('href') || '') : '';
          if (href && !href.startsWith('http')) {
            try { href = new URL(href, '\(searchURL)').toString(); } catch(e) {}
          }
          const title = link ? ((link.textContent || '').trim()) : '';
          const courtEl = node.querySelector('.list_subtitle .slfyName');
          const caseNoEl = node.querySelector('.list_subtitle .ah');
          const dateEl = node.querySelector('.list_subtitle .cprq');
          const procEl = node.querySelector('.labelTwo');
          const reasonEl = node.querySelector('.list_reason p');
          const tags = Array.from(node.querySelectorAll('.List_label span')).map(el => (el.textContent || '').trim()).filter(Boolean);
          let rowkey = '';
          try { rowkey = new URL(href).searchParams.get('docId') || ''; } catch(e) {}
          if (!rowkey) {
            const select = node.querySelector('.ListSelect');
            rowkey = select ? (select.getAttribute('data-value') || '') : '';
          }
          return {
            id: rowkey || href || title,
            title,
            court: courtEl ? ((courtEl.textContent || '').trim()) : '',
            caseNo: caseNoEl ? ((caseNoEl.textContent || '').trim()) : '',
            judgmentDate: dateEl ? ((dateEl.textContent || '').trim()) : '',
            procedure: procEl ? ((procEl.textContent || '').trim()) : '',
            reason: reasonEl ? ((reasonEl.textContent || '').trim()) : '',
            tags,
            url: href,
            source: '中国裁判文书网',
          };
        }))
        """
        guard let raw = try? await page.evaluate(script) as? String,
              let data = raw.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return array.map { item in
            let tags = (item["tags"] as? [Any])?.compactMap { $0 as? String } ?? []
            return CaseSearchItem(
                id: item["id"] as? String ?? UUID().uuidString,
                title: item["title"] as? String ?? "",
                court: item["court"] as? String ?? "",
                caseNo: item["caseNo"] as? String ?? "",
                judgmentDate: item["judgmentDate"] as? String ?? "",
                procedure: item["procedure"] as? String ?? "",
                reason: item["reason"] as? String ?? "",
                tags: tags,
                url: item["url"] as? String ?? "",
                source: "中国裁判文书网"
            )
        }
    }

    static func fetchArticle(url: String) async -> CaseArticleResponse {
        guard let target = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return CaseArticleResponse(ok: false, message: "原文地址格式不正确")
        }
        let page = BuiltInWebPage(visible: false, title: "裁判文书原文")
        defer { page.close() }
        do {
            try await page.load(target, timeout: 35)
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if isLoginURL(page.currentURL) {
                return CaseArticleResponse(ok: false, message: "登录状态已失效，请点击「打开登录」在内置浏览器中完成中国裁判文书网登录后重试")
            }
            let restrictedScript = """
            (function(){
              const body = document.body ? (document.body.innerText || '') : '';
              const poxEl = document.querySelector('.PDF_pox');
              const pox = poxEl ? (poxEl.innerText || '') : '';
              if (/不公开理由/.test(pox)) return true;
              if (/该文书.*不公开|该文书.*不予公开|文书已下架|文书已撤回|该文书不存在|您访问的页面不存在|页面不存在/.test(body)) return true;
              if (/不公开理由/.test(body.slice(0, 3000)) && pox.trim().length < 80) return true;
              return false;
            })()
            """
            let extractScript = """
            (function(){
              const cleanLine = (s) => String(s || '').replace(/\\u00a0/g, ' ').replace(/[ \\t]+/g, ' ').trim();
              const clean = (root) => {
                if (!root) return '';
                const clone = root.cloneNode(true);
                clone.querySelectorAll('script,style,noscript,.PDF_gg,.detail_guanlian,.yjjyPop,.yjjyPop4,#dfay01,#dfah01,.dftable,.PDF_cut,#aydiv,#ahdiv,#wenshuid').forEach(el => el.remove());
                const chunks = [];
                const walk = (node) => {
                  if (!node) return;
                  if (node.nodeType === 3) { const value = node.nodeValue || ''; if (value) chunks.push(value); return; }
                  if (node.nodeType !== 1) return;
                  const tag = node.tagName.toLowerCase();
                  if (['script','style','noscript','iframe'].includes(tag)) return;
                  if (tag === 'table') {
                    const rows = [];
                    for (const tr of Array.from(node.querySelectorAll('tr'))) {
                      const cells = Array.from(tr.querySelectorAll('th,td')).map(td => cleanLine(td.innerText || td.textContent || '').replace(/\\|/g, '／'));
                      if (cells.some(cell => cell.length > 0)) rows.push(cells);
                    }
                    if (rows.length) {
                      const cols = Math.max(...rows.map(r => r.length));
                      const normalized = rows.map(r => { const copy = r.slice(); while (copy.length < cols) copy.push(''); return copy; });
                      chunks.push('\\n[[TABLE]]\\n' + normalized.map(r => '| ' + r.join(' | ') + ' |').join('\\n') + '\\n[[/TABLE]]\\n');
                    }
                    return;
                  }
                  if (tag === 'br') { chunks.push('\\n'); return; }
                  const isBlock = ['p','div','section','article','h1','h2','h3','h4','li','ul','ol','tr'].includes(tag);
                  if (isBlock) chunks.push('\\n');
                  node.childNodes.forEach(walk);
                  if (isBlock) chunks.push('\\n');
                };
                walk(clone);
                const raw = chunks.join('');
                const lines = raw.split('\\n').map(line => cleanLine(line));
                const kept = [];
                for (const line of lines) {
                  if (line === '' && kept.length && kept[kept.length - 1] === '') continue;
                  kept.push(line);
                }
                return kept.join('\\n').trim();
              };
              const selectors = ['.PDF_pox', '.qwContent', '#fullText', '.PDF_box .PDF_pox'];
              for (const sel of selectors) {
                const el = document.querySelector(sel);
                if (!el) continue;
                const text = clean(el);
                if (text && text.trim().length > 30) return text;
              }
              return '';
            })()
            """
            var restricted = false
            var rawText = ""
            for _ in 0..<24 {
                let flag = try? await page.evaluate(restrictedScript)
                if let bool = flag as? Bool, bool { restricted = true; break }
                if let num = flag as? NSNumber, num.boolValue { restricted = true; break }
                let text = await page.evaluateString(extractScript)
                if text.trimmingCharacters(in: .whitespacesAndNewlines).count > 60 {
                    rawText = text
                    break
                }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            if restricted {
                return CaseArticleResponse(ok: false, message: "该文书属于依法不公开内容，中国裁判文书网不提供原文查看。", restricted: true)
            }
            let cleaned = rawText
                .replacingOccurrences(of: "\\r\\n?", with: "\\n", options: .regularExpression)
                .replacingOccurrences(of: "\\u{00a0}", with: " ")
                .replacingOccurrences(of: "[\\u{200b}\\u{200c}\\u{200d}\\u{feff}]", with: "", options: .regularExpression)
                .components(separatedBy: .newlines)
                .map { $0.replacingOccurrences(of: "[ \\t]+$", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
                .joined(separator: "\\n")
                .replacingOccurrences(of: "\\n{3,}", with: "\\n\\n", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else {
                return CaseArticleResponse(ok: false, message: "原文内容为空，请稍后重试或确认登录状态有效")
            }
            await page.persistSessionCookies()
            return CaseArticleResponse(ok: true, text: cleaned, message: "已加载裁判文书原文")
        } catch {
            return CaseArticleResponse(ok: false, message: "原文加载失败：\(error.localizedDescription)")
        }
    }
}
