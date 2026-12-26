import Foundation
import AppKit
import WebKit

/// 抖音评论/自动回复 Bridge 运行时：自动启动本机 Bridge 服务，并把 Bridge 脚本预置注入到内置浏览器中。
/// 律师无需安装 Tampermonkey、无需手动运行终端命令或粘贴脚本。
final class DouyinBridgeRuntime: @unchecked Sendable {
    static let shared = DouyinBridgeRuntime()
    private let lock = NSLock()
    private var process: Process?
    private var started = false
    private var token: String?
    private var bridgeDir: URL?
    private var cachedBridgeScript: String?

    private init() {}

    private var home: URL { FileManager.default.homeDirectoryForCurrentUser }

    private func candidateDirs() -> [URL] {
        var result: [URL] = []
        if let tools = Toolbox.repoTools {
            result.append(tools.appendingPathComponent("douyin-comment-cli", isDirectory: true))
        }
        result.append(home.appendingPathComponent("Desktop/OpenLawyer/tools/douyin-comment-cli", isDirectory: true))
        result.append(Toolbox.supportRoot.appendingPathComponent("douyin-comment-cli", isDirectory: true))
        if let resource = Bundle.main.resourceURL {
            result.append(resource.appendingPathComponent("tools/douyin-comment-cli", isDirectory: true))
        }
        return result
    }

    private func findBridgeDir() -> URL? {
        for dir in candidateDirs() {
            if FileManager.default.fileExists(atPath: dir.appendingPathComponent("scripts/douyin.user.js").path) {
                return dir
            }
        }
        return nil
    }

    private func readOrCreateToken(in dir: URL) -> String? {
        let configURL = dir.appendingPathComponent("config.json")
        var config: [String: Any] = [:]
        if let data = try? Data(contentsOf: configURL),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            config = json
        } else if let example = try? Data(contentsOf: dir.appendingPathComponent("config.example.json")),
                  let json = try? JSONSerialization.jsonObject(with: example) as? [String: Any] {
            config = json
        }
        var bridge = config["bridge"] as? [String: Any] ?? [:]
        if bridge["host"] == nil { bridge["host"] = "127.0.0.1" }
        if bridge["port"] == nil { bridge["port"] = 19422 }
        var value = (bridge["token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if value.isEmpty || value.count < 16 {
            value = UUID().uuidString.replacingOccurrences(of: "-", with: "") + UUID().uuidString.replacingOccurrences(of: "-", with: "")
            bridge["token"] = value
            config["bridge"] = bridge
            if let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys]) {
                try? data.write(to: configURL, options: .atomic)
            }
        }
        return value
    }

    /// 启动预热：提前缓存注入脚本并异步启动本机 Bridge 服务，避免首次打开抖音内置浏览器时才读文件/启动进程。
    func prewarm() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            _ = self.loadBridgeScriptIfNeeded()
            self.ensureStarted()
        }
    }

    private func loadBridgeScriptIfNeeded() -> String? {
        lock.lock()
        if let cached = cachedBridgeScript {
            lock.unlock()
            return cached
        }
        let dir = bridgeDir ?? findBridgeDir()
        bridgeDir = dir
        lock.unlock()
        guard let dir else { return nil }
        let token = readOrCreateToken(in: dir) ?? ""
        let scriptURL = dir.appendingPathComponent("scripts/douyin.user.js")
        guard let raw = try? String(contentsOf: scriptURL, encoding: .utf8) else { return nil }
        let patched: String = {
            guard !token.isEmpty else { return raw }
            return raw.replacingOccurrences(
                of: #"token:\s*'[^']*'"#,
                with: "token: '\(token)'",
                options: .regularExpression
            )
        }()
        lock.lock()
        cachedBridgeScript = patched
        lock.unlock()
        return patched
    }

    /// 返回可直接注入 WKWebView 的脚本（GM_xmlhttpRequest 原生桥 + Bridge: Douyin 脚本）。
    func userScripts() -> [WKUserScript] {
        let script = loadBridgeScriptIfNeeded() ?? ""
        ensureStarted()
        let shim = WKUserScript(source: Self.gmShimSource, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        guard !script.isEmpty else { return [shim] }
        let bridgeScript = WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: false)
        return [shim, bridgeScript]
    }

    func ensureStarted() {
        lock.lock()
        if started {
            lock.unlock()
            return
        }
        started = true
        lock.unlock()
        guard let dir = bridgeDir ?? findBridgeDir() else {
            lock.lock(); started = false; lock.unlock()
            return
        }
        bridgeDir = dir
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            if Self.isHealthy() { return }
            let nodeResult = Toolbox.ensureNodeRuntime()
            let nodePath: String
            switch nodeResult {
            case .success(let path): nodePath = path
            case .failure: return
            }
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: nodePath)
            proc.arguments = ["server.js"]
            proc.currentDirectoryURL = dir
            var env = Toolbox.nodeEnvironment()
            env["DOUYIN_NO_ACCOUNT_BANNER"] = "1"
            proc.environment = env
            let logDir = Toolbox.applicationSupportRoot.appendingPathComponent("douyin-bridge", isDirectory: true)
            try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
            let logURL = logDir.appendingPathComponent("server.log")
            if !FileManager.default.fileExists(atPath: logURL.path) {
                FileManager.default.createFile(atPath: logURL.path, contents: nil)
            }
            if let handle = try? FileHandle(forWritingTo: logURL) {
                try? handle.seekToEnd()
                proc.standardOutput = handle
                proc.standardError = handle
            }
            do {
                try proc.run()
                self.lock.lock()
                self.process = proc
                self.lock.unlock()
            } catch {
                self.lock.lock()
                self.started = false
                self.lock.unlock()
            }
        }
    }

    private static func isHealthy() -> Bool {
        guard let url = URL(string: "http://127.0.0.1:19422/api/health") else { return false }
        let sem = DispatchSemaphore(value: 0)
        var ok = false
        var request = URLRequest(url: url)
        request.timeoutInterval = 0.8
        let session = URLSession(configuration: .ephemeral)
        let task = session.dataTask(with: request) { _, response, _ in
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) { ok = true }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + 1.2)
        session.invalidateAndCancel()
        return ok
    }

    static let gmShimSource = """
    (function(){
      if (window.top !== window) return;
      if (window.__olGMInstalled) return;
      window.__olGMInstalled = true;
      try { window.unsafeWindow = window; } catch(e) {}
      var pending = {};
      var seq = 0;
      window.__olGMResolve = function(id, res) {
        var opts = pending[id];
        if (!opts) return;
        delete pending[id];
        try {
          if (res && res.status) {
            if (typeof opts.onload === 'function') opts.onload(res);
          } else {
            if (typeof opts.onerror === 'function') opts.onerror(new Error('request failed'));
            else if (typeof opts.ontimeout === 'function') opts.ontimeout();
          }
        } catch(e) {}
      };
      window.GM_xmlhttpRequest = function(opts) {
        try {
          var id = ++seq;
          pending[id] = opts;
          var headers = {};
          if (opts.headers) {
            Object.keys(opts.headers).forEach(function(k){
              if (opts.headers[k] !== undefined && opts.headers[k] !== null) headers[k] = String(opts.headers[k]);
            });
          }
          window.webkit.messageHandlers.openLawyerGM.postMessage({
            id: id,
            method: String(opts.method || 'GET').toUpperCase(),
            url: String(opts.url || ''),
            headers: headers,
            data: opts.data === undefined || opts.data === null ? null : String(opts.data)
          });
          var timeout = Number(opts.timeout || 35000);
          setTimeout(function(){
            if (pending[id]) {
              delete pending[id];
              if (typeof opts.ontimeout === 'function') opts.ontimeout();
              else if (typeof opts.onerror === 'function') opts.onerror(new Error('GM_xmlhttpRequest timeout'));
            }
          }, timeout + 1500);
        } catch (e) {
          if (typeof opts.onerror === 'function') opts.onerror(e);
        }
      };
    })();
    """
}
