import Foundation

final class LocalWebServer {
    private(set) var process: Process?
    private(set) var port: Int = 8790
    private(set) var url: String = ""

    func start(directory: URL) -> String? {
        stop()
        for candidate in 8790...8799 where !isPortBusy(candidate) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            process.arguments = ["-m", "http.server", "\(candidate)", "--bind", "0.0.0.0", "--directory", directory.path]
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            do {
                try process.run()
                self.process = process
                self.port = candidate
                let host = tailscaleIPv4() ?? "127.0.0.1"
                self.url = "http://\(host):\(candidate)"
                return url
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
        for path in ["/usr/local/bin/tailscale", "/opt/homebrew/bin/tailscale",
                     "/Applications/Tailscale.app/Contents/MacOS/Tailscale"] {
            guard FileManager.default.isExecutableFile(atPath: path) else { continue }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = ["ip", "-4"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()
            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let text = String(data: data, encoding: .utf8),
                   let first = text.split(separator: "\n").first {
                    let ip = first.trimmingCharacters(in: .whitespaces)
                    if !ip.isEmpty { return ip }
                }
            } catch {
                continue
            }
        }
        return nil
    }
}
