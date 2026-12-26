import SwiftUI
import AppKit
import WebKit
import OpenLawyerCore

/// 内置浏览器的统一目标列表：一个窗口内用标签页切换，后续新增平台只需在这里加 case。
enum BuiltInBrowserTarget: String, CaseIterable, Identifiable {
    case wenshu
    case douyin
    case wechat
    case xiaohongshu
    case kuaishou

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wenshu: return "裁判文书网"
        case .douyin: return "抖音"
        case .wechat: return "视频号"
        case .xiaohongshu: return "小红书"
        case .kuaishou: return "快手"
        }
    }

    var subtitle: String {
        switch self {
        case .wenshu: return "中国裁判文书网登录与检索"
        case .douyin: return "抖音创作者中心与评论管理"
        case .wechat: return "微信视频号助手"
        case .xiaohongshu: return "小红书创作服务平台"
        case .kuaishou: return "快手创作者服务平台"
        }
    }

    var icon: String {
        switch self {
        case .wenshu: return "building.columns.fill"
        case .douyin: return "music.note"
        case .wechat: return "play.rectangle.fill"
        case .xiaohongshu: return "book.closed.fill"
        case .kuaishou: return "bolt.fill"
        }
    }

    var tint: Color {
        switch self {
        case .wenshu: return Theme.amber
        case .douyin: return Color(hex: 0xFE2C55)
        case .wechat: return Theme.green
        case .xiaohongshu: return Theme.red
        case .kuaishou: return Theme.amber
        }
    }

    var loginURL: URL {
        switch self {
        case .wenshu:
            return URL(string: BuiltInWenshu.searchURL) ?? URL(string: "https://wenshu.court.gov.cn")!
        case .douyin:
            return URL(string: "https://creator.douyin.com/creator-micro/content/upload")!
        case .wechat:
            return URL(string: "https://channels.weixin.qq.com/platform/post/create")!
        case .xiaohongshu:
            return URL(string: "https://creator.xiaohongshu.com/publish/publish?source=official")!
        case .kuaishou:
            return URL(string: "https://cp.kuaishou.com/article/publish/video")!
        }
    }
}

@MainActor
final class BuiltInTabBrowserModel: ObservableObject {
    @Published var active: BuiltInBrowserTarget = .douyin
    var onSelect: ((BuiltInBrowserTarget) -> Void)?
}

/// 标签页内的 WKWebView 页面（不单独创建 NSWindow，统一挂载到同一个内置浏览器窗口）。
@MainActor
final class BuiltInTabPage: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
    let target: BuiltInBrowserTarget
    let webView: WKWebView
    var loaded = false

    init(target: BuiltInBrowserTarget, userScripts: [WKUserScript]) {
        self.target = target
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        for script in userScripts {
            configuration.userContentController.addUserScript(script)
        }
        self.webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1180, height: 720), configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
        webView.autoresizingMask = [.width, .height]
        webView.configuration.userContentController.add(self, name: "openLawyerGM")
    }

    func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        webView.load(URLRequest(url: target.loginURL))
    }

    func reload() {
        loaded = true
        webView.load(URLRequest(url: target.loginURL))
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task {
            let store = webView.configuration.websiteDataStore.httpCookieStore
            let cookies = await withCheckedContinuation { (continuation: CheckedContinuation<[HTTPCookie], Never>) in
                store.getAllCookies { continuation.resume(returning: $0) }
            }
            let minimumExpiry = Date().addingTimeInterval(30 * 24 * 3600)
            for cookie in cookies {
                let needsPersist: Bool
                if let expires = cookie.expiresDate { needsPersist = expires < minimumExpiry } else { needsPersist = true }
                guard needsPersist, var props = cookie.properties else { continue }
                props[.expires] = minimumExpiry
                if let updated = HTTPCookie(properties: props) {
                    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                        store.setCookie(updated) { continuation.resume() }
                    }
                }
            }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {}
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {}

    private static func isAllowedURL(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased() ?? ""
        return ["http", "https", "about", "blob", "data"].contains(scheme)
    }

    /// 拦截 bytedance://、bitbrowser:// 等 App 协议，避免 WebKit 交给 macOS 后弹出“没有应用可打开该 URL”的系统报错。
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, !Self.isAllowedURL(url) {
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url, Self.isAllowedURL(url) {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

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
            let result: [String: Any] = ["status": status, "responseText": responseText, "responseHeaders": [:]]
            guard let data = try? JSONSerialization.data(withJSONObject: result),
                  let json = String(data: data, encoding: .utf8) else { return }
            webView.evaluateJavaScript("if(window.__olGMResolve){window.__olGMResolve(\\(id), \\(json));}") { _, _ in }
        }
    }
}

@MainActor
final class BuiltInTabbedBrowserController: NSObject, NSWindowDelegate {
    static let shared = BuiltInTabbedBrowserController()
    let model = BuiltInTabBrowserModel()
    private var window: NSWindow?
    private var pages: [BuiltInBrowserTarget: BuiltInTabPage] = [:]
    private var containerView: NSView?

    var hasVisibleWindow: Bool {
        window?.isVisible ?? false
    }

    func open(_ target: BuiltInBrowserTarget) {
        ensureWindow()
        model.onSelect = nil
        model.active = target
        updateWindowTitle(target)
        if pages[target] == nil {
            let scripts: [WKUserScript]
            if target == .douyin {
                DouyinBridgeRuntime.shared.prewarm()
                scripts = DouyinBridgeRuntime.shared.userScripts()
            } else {
                scripts = []
            }
            let page = BuiltInTabPage(target: target, userScripts: scripts)
            pages[target] = page
        }
        pages[target]?.loadIfNeeded()
        attachActivePage()
        model.onSelect = { [weak self] selected in
            self?.select(selected)
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// 打开内置浏览器并停留在上次使用的标签页（首次默认抖音）。
    func openCurrent() {
        open(model.active)
    }

    func select(_ target: BuiltInBrowserTarget) {
        model.active = target
        updateWindowTitle(target)
        if pages[target] == nil {
            open(target)
            return
        }
        pages[target]?.loadIfNeeded()
        attachActivePage()
    }

    func reload(_ target: BuiltInBrowserTarget) {
        pages[target]?.reload()
    }

    private func updateWindowTitle(_ target: BuiltInBrowserTarget) {
        window?.title = "OpenLawyer 内置浏览器 · \(target.title)"
    }

    private func ensureWindow() {
        guard window == nil else { return }
        let root = BuiltInTabBrowserView(controller: self)
        let hosting = NSHostingView(rootView: root)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        win.title = "OpenLawyer 内置浏览器"
        win.isReleasedWhenClosed = false
        win.minSize = NSSize(width: 820, height: 560)
        win.contentView = hosting
        win.delegate = self
        win.center()
        window = win
    }

    private func attachActivePage() {
        guard let container = containerView else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        guard let page = pages[model.active] else { return }
        let webView = page.webView
        webView.frame = container.bounds
        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)
    }

    func setContainer(_ view: NSView) {
        containerView = view
        attachActivePage()
    }

    func detachContainer(_ view: NSView) {
        if containerView === view { containerView = nil }
    }
}

private struct BuiltInTabBrowserView: View {
    let controller: BuiltInTabbedBrowserController
    @ObservedObject var model: BuiltInTabBrowserModel

    init(controller: BuiltInTabbedBrowserController) {
        self.controller = controller
        self.model = controller.model
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(BuiltInBrowserTarget.allCases) { target in
                    let selected = model.active == target
                    Button {
                        controller.select(target)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: target.icon)
                                .scaledFont(size: 10.5, weight: .semibold)
                                .foregroundStyle(selected ? target.tint : Theme.muted)
                            Text(target.title)
                                .scaledFont(size: 11.5, weight: selected ? .semibold : .medium)
                                .foregroundStyle(selected ? Theme.text : Theme.secondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 11)
                        .frame(height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selected ? Theme.panel : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(selected ? Theme.border.opacity(0.8) : Color.clear, lineWidth: 1)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                    .help(target.subtitle)
                }
                Spacer(minLength: 4)
                Button {
                    controller.reload(model.active)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .help("刷新当前标签页")
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(height: 42)
            .background(Theme.panelAlt)
            Divider().overlay(Theme.border)
            BuiltInTabWebContainer(controller: controller, target: model.active)
        }
        .background(Theme.bg)
    }
}

private struct BuiltInTabWebContainer: NSViewRepresentable {
    let controller: BuiltInTabbedBrowserController
    let target: BuiltInBrowserTarget

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 1180, height: 720))
        controller.setContainer(view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        controller.setContainer(nsView)
        controller.attachActivePageIfNeeded()
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        // 容器销毁时仅解除引用；WKWebView 仍由控制器保留，便于重新打开窗口恢复标签页。
    }
}

private extension BuiltInTabbedBrowserController {
    func attachActivePageIfNeeded() {
        guard let container = containerView else { return }
        if container.subviews.first === pages[model.active]?.webView, container.subviews.count == 1 {
            return
        }
        container.subviews.forEach { $0.removeFromSuperview() }
        guard let page = pages[model.active] else { return }
        let webView = page.webView
        webView.frame = container.bounds
        webView.autoresizingMask = [.width, .height]
        container.addSubview(webView)
    }
}
