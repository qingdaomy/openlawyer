import Foundation

final class LocalWebServer {
    private(set) var process: Process?
    private(set) var port: Int = 8790
    private(set) var url: String = ""
    private(set) var isPublic = false
    private(set) var lastError: String?
    private var configuredTailscale = false

    func start(directory: URL) -> String? {
        stop()
        lastError = nil
        for candidate in 8790...8799 where !isPortBusy(candidate) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            process.arguments = ["-m", "http.server", "\(candidate)", "--bind", "127.0.0.1", "--directory", directory.path]
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            do {
                try process.run()
                self.process = process
                self.port = candidate
                Thread.sleep(forTimeInterval: 0.25)
                if let address = configureAddress(port: candidate) {
                    return address
                }
                if process.isRunning { process.terminate() }
                self.process = nil
                self.url = ""
                self.isPublic = false
                return nil
            } catch {
                continue
            }
        }
        return nil
    }

    func stop() {
        if let process, process.isRunning { process.terminate() }
        process = nil
        url = ""
        isPublic = false
        if configuredTailscale {
            _ = runTailscale(["funnel", "--https=443", "off"])
            configuredTailscale = false
        }
    }

    private func configureAddress(port: Int) -> String? {
        guard let tailscale = tailscalePath(), let dnsURL = tailscaleHTTPSURL(tailscale) else {
            lastError = "未检测到可用的 Tailscale，无法生成公网地址"
            return nil
        }
        let funnel = runTailscale(["funnel", "--bg", "--yes", "--https=443", "\(port)"])
        if funnel.status == 0 {
            configuredTailscale = true
            isPublic = true
            url = dnsURL
            return dnsURL
        }
        let serve = runTailscale(["serve", "--bg", "--yes", "--https=443", "\(port)"])
        if serve.status == 0 {
            configuredTailscale = true
            isPublic = false
            url = dnsURL
            lastError = "Tailscale 公网 Funnel 启动失败，已切换为 Tailscale HTTPS 内网地址：\(funnel.output.prefix(160))"
            return dnsURL
        }
        lastError = "Tailscale 公网地址启动失败：\(funnel.output.prefix(160))"
        return nil
    }

    private func tailscalePath() -> String? {
        let candidates = [
            "/usr/local/bin/tailscale",
            "/opt/homebrew/bin/tailscale",
            "/Applications/Tailscale.app/Contents/MacOS/Tailscale"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private func tailscaleHTTPSURL(_ path: String) -> String? {
        let result = runTailscale(["status", "--json"])
        guard result.status == 0,
              let data = result.output.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let selfInfo = root["Self"] as? [String: Any],
              let raw = selfInfo["DNSName"] as? String else {
            return nil
        }
        let dns = raw.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return dns.isEmpty ? nil : "https://\(dns)"
    }

    private func runTailscale(_ arguments: [String]) -> (status: Int32, output: String) {
        guard let path = tailscalePath() else { return (1, "未检测到 Tailscale") }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            return (process.terminationStatus, text.trimmingCharacters(in: .whitespacesAndNewlines))
        } catch {
            return (1, error.localizedDescription)
        }
    }

    private func isPortBusy(_ port: Int) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-nP", "-iTCP:\(port)", "-sTCP:LISTEN"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func tailscaleIPv4() -> String? {
        let result = runTailscale(["ip", "-4"])
        guard result.status == 0,
              let first = result.output.split(separator: "\n").first else { return nil }
        let ip = first.trimmingCharacters(in: .whitespaces)
        return ip.isEmpty ? nil : ip
    }
}
