import Foundation

enum ToolboxError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

struct VideoRuntime {
    let python: String
    let environment: [String: String]
    let ffmpeg: String
}

enum Toolbox {
    static let requiredFolders = [
        "publisher",
        "legal-kb",
        "douyin-open-cli",
        "deliverables",
        "video",
        "media",
        "mcp"
    ]

    static var applicationSupportRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer", isDirectory: true)
    }

    static var supportRoot: URL {
        applicationSupportRoot.appendingPathComponent("tools", isDirectory: true)
    }

    /// Resolve the checkout that contains helper scripts.
    /// Supports: environment override (tests/advanced), embedded app resources,
    /// compile-time source path for local builds from any clone path,
    /// app bundle parent search, and the legacy ~/Desktop/OpenLawyer location.
    static var repoTools: URL? {
        var candidates: [URL] = []
        let env = ProcessInfo.processInfo.environment
        if let root = env["OPENLAWYER_REPO_ROOT"], !root.isEmpty {
            candidates.append(URL(fileURLWithPath: root).appendingPathComponent("tools", isDirectory: true))
        }
        if let tools = env["OPENLAWYER_TOOLS_DIR"], !tools.isEmpty {
            candidates.append(URL(fileURLWithPath: tools, isDirectory: true))
        }
        if let resource = Bundle.main.resourceURL {
            candidates.append(resource.appendingPathComponent("tools", isDirectory: true))
        }
        // #filePath = <repo>/apps/macos/Sources/Toolbox.swift
        let sourceTools = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("tools", isDirectory: true)
        candidates.append(sourceTools)
        var parent = Bundle.main.bundleURL
        for _ in 0..<8 {
            parent = parent.deletingLastPathComponent()
            candidates.append(parent.appendingPathComponent("tools", isDirectory: true))
        }
        candidates.append(
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Desktop/OpenLawyer/tools", isDirectory: true)
        )
        return candidates.first {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("publisher/multi-publish.mjs").path)
        }
    }

    private static var marker: URL {
        supportRoot.appendingPathComponent(".installed")
    }

    /// Bootstraps the helper bundle once. It never re-reads the checkout on
    /// launch: touching ~/Desktop is what triggers the macOS folder prompt.
    static func installIfNeeded() {
        let manager = FileManager.default
        let probe = supportRoot.appendingPathComponent("publisher/multi-publish.mjs").path
        if manager.fileExists(atPath: probe) {
            syncDeliverablesScripts()
            syncPublisherScripts()
            return
        }
        guard let source = repoTools else { return }

        try? manager.createDirectory(at: supportRoot, withIntermediateDirectories: true)
        for folder in requiredFolders {
            let from = source.appendingPathComponent(folder, isDirectory: true)
            let to = supportRoot.appendingPathComponent(folder, isDirectory: true)
            guard manager.fileExists(atPath: from.path) else { continue }
            if manager.fileExists(atPath: to.path) {
                try? manager.removeItem(at: to)
            }
            do {
                try manager.copyItem(at: from, to: to)
            } catch {
                // A partially copied folder is still better than nothing; the
                // resolver below falls back to the checkout.
            }
        }
        manager.createFile(atPath: marker.path, contents: Data())
        syncDeliverablesScripts()
        syncPublisherScripts()
    }

    private static func syncFile(from: URL, to: URL, manager: FileManager = .default) {
        guard manager.fileExists(atPath: from.path) else { return }
        if let fromData = try? Data(contentsOf: from),
           let toData = try? Data(contentsOf: to),
           fromData == toData {
            return
        }
        try? manager.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? manager.removeItem(at: to)
        try? manager.copyItem(at: from, to: to)
    }

    /// Keep updated deliverable scripts in sync with the installed helper bundle.
    static func syncDeliverablesScripts() {
        guard let source = repoTools?.appendingPathComponent("deliverables", isDirectory: true) else { return }
        let target = supportRoot.appendingPathComponent("deliverables", isDirectory: true)
        for name in ["make-h5.mjs", "make-ppt.mjs"] {
            syncFile(from: source.appendingPathComponent(name), to: target.appendingPathComponent(name))
        }
        // 同步裁判文书网浏览器检索脚本与视频成片脚本（升级出片约束/去AI标签时也自动更新）。
        let syncFiles: [(folder: String, file: String)] = [
            ("publisher", "wenshu-case.mjs"),
            ("publisher", "wenshu-query.mjs"),
            ("video", "make_video.py")
        ]
        for item in syncFiles {
            guard let from = repoTools?
                .appendingPathComponent(item.folder, isDirectory: true)
                .appendingPathComponent(item.file) else { continue }
            syncFile(from: from, to: supportRoot.appendingPathComponent(item.folder, isDirectory: true).appendingPathComponent(item.file))
        }
    }

    /// Always sync browser-session / platform collection scripts and npm manifests
    /// from the checkout, so a lawyer who pulls git changes gets the latest scripts.
    static func syncPublisherScripts() {
        guard let source = repoTools?.appendingPathComponent("publisher", isDirectory: true) else { return }
        let target = supportRoot.appendingPathComponent("publisher", isDirectory: true)
        let files = [
            "multi-publish.mjs",
            "collect-social.mjs",
            "platform-browser.mjs",
            "open-platform.mjs",
            "social-parsers.mjs",
            "package.json",
            "package-lock.json",
            "wenshu-case.mjs",
            "wenshu-query.mjs"
        ]
        for name in files {
            syncFile(from: source.appendingPathComponent(name), to: target.appendingPathComponent(name))
        }
        // Fresh installs may not have node_modules yet; copy a local dependency
        // only when it exists (avoids network on developer machines).
        let sourceModules = source.appendingPathComponent("node_modules/playwright-core")
        let targetModules = target.appendingPathComponent("node_modules/playwright-core")
        if FileManager.default.fileExists(atPath: sourceModules.path),
           !FileManager.default.fileExists(atPath: targetModules.appendingPathComponent("package.json").path) {
            try? FileManager.default.createDirectory(at: targetModules.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: targetModules)
            try? FileManager.default.copyItem(at: sourceModules, to: targetModules)
        }
    }

    /// Resolves a helper path, preferring the installed copy.
    static func url(_ relative: String) -> URL? {
        let installed = supportRoot.appendingPathComponent(relative)
        if FileManager.default.fileExists(atPath: installed.path) {
            return installed
        }
        if let source = repoTools {
            let candidate = source.appendingPathComponent(relative)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    static func path(_ relative: String) -> String? {
        url(relative)?.path
    }

    static func directory(_ relative: String) -> URL {
        supportRoot.appendingPathComponent(relative, isDirectory: true)
    }

    // MARK: - Node / publisher dependency bootstrap

    static func appSupport(_ components: String...) -> URL {
        components.reduce(applicationSupportRoot) { $0.appendingPathComponent($1) }
    }

    private static var runtimeNodeDir: URL {
        appSupport("runtime", "node")
    }

    private static func baseEnvironment() -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser
        var paths = [
            "/usr/local/bin",
            "/opt/homebrew/bin",
            home.appendingPathComponent(".local/bin").path,
            home.appendingPathComponent(".local/node/bin").path,
            home.appendingPathComponent(".npm-global/bin").path
        ]
        if let current = env["PATH"], !current.isEmpty {
            paths.append(current)
        }
        var seen = Set<String>()
        env["PATH"] = paths.filter { seen.insert($0).inserted }.joined(separator: ":")
        return env
    }

    static func nodeEnvironment(extra: [String: String] = [:]) -> [String: String] {
        var env = baseEnvironment()
        var paths: [String] = []
        if let node = try? ensureNodeRuntime().get() {
            paths.append(URL(fileURLWithPath: node).deletingLastPathComponent().path)
        }
        paths.append(runtimeNodeDir.appendingPathComponent("bin").path)
        if let current = env["PATH"], !current.isEmpty {
            paths.append(current)
        }
        var seen = Set<String>()
        env["PATH"] = paths.filter { seen.insert($0).inserted }.joined(separator: ":")
        for (key, value) in extra { env[key] = value }
        return env
    }

    private static func runCommand(
        _ executable: String,
        _ arguments: [String],
        currentDirectory: URL? = nil,
        environment: [String: String]? = nil,
        timeout: TimeInterval = 180
    ) -> (status: Int32, output: String) {
        let manager = FileManager.default
        let tmp = manager.temporaryDirectory
        let outURL = tmp.appendingPathComponent("openlawyer-out-\(UUID().uuidString).log")
        let errURL = tmp.appendingPathComponent("openlawyer-err-\(UUID().uuidString).log")
        manager.createFile(atPath: outURL.path, contents: nil)
        manager.createFile(atPath: errURL.path, contents: nil)
        defer {
            try? manager.removeItem(at: outURL)
            try? manager.removeItem(at: errURL)
        }
        guard let outHandle = try? FileHandle(forWritingTo: outURL),
              let errHandle = try? FileHandle(forWritingTo: errURL) else {
            return (-1, "无法创建进程日志文件")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let currentDirectory { process.currentDirectoryURL = currentDirectory }
        process.environment = environment ?? baseEnvironment()
        process.standardOutput = outHandle
        process.standardError = errHandle
        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in semaphore.signal() }
        do {
            try process.run()
        } catch {
            try? outHandle.close()
            try? errHandle.close()
            return (-1, error.localizedDescription)
        }
        if semaphore.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            _ = semaphore.wait(timeout: .now() + 2)
        }
        try? outHandle.close()
        try? errHandle.close()
        let out = (try? String(contentsOf: outURL, encoding: .utf8)) ?? ""
        let err = (try? String(contentsOf: errURL, encoding: .utf8)) ?? ""
        let combined = [out, err].filter { !$0.isEmpty }.joined(separator: "\n")
        return (process.terminationStatus, combined)
    }

    private static func nodeVersion(_ path: String) -> Int? {
        let result = runCommand(path, ["-p", "process.versions.node.split('.')[0]"], timeout: 10)
        guard result.status == 0 else { return nil }
        let first = result.output.split(separator: "\n").first.map(String.init) ?? ""
        return Int(first.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func nodeCandidates() -> [String] {
        var candidates: [String] = []
        let env = ProcessInfo.processInfo.environment
        if let override = env["OPENLAWYER_NODE"], !override.isEmpty { candidates.append(override) }
        let home = FileManager.default.homeDirectoryForCurrentUser
        candidates += [
            "/usr/local/bin/node",
            "/opt/homebrew/bin/node",
            home.appendingPathComponent(".local/bin/node").path,
            home.appendingPathComponent(".local/node/bin/node").path,
            home.appendingPathComponent(".npm-global/bin/node").path,
            runtimeNodeDir.appendingPathComponent("bin/node").path
        ]
        let nvm = home.appendingPathComponent(".nvm/versions/node")
        if let versions = try? FileManager.default.contentsOfDirectory(atPath: nvm.path) {
            for version in versions.sorted(by: >) {
                candidates.append(nvm.appendingPathComponent(version).appendingPathComponent("bin/node").path)
            }
        }
        if let pathEnv = env["PATH"] {
            candidates += pathEnv.split(separator: ":").map { "\($0)/node" }
        }
        var seen = Set<String>()
        return candidates.filter { seen.insert($0).inserted }
    }

    /// Ensures Node.js >= 20 exists. Finds an installed runtime or downloads
    /// the official LTS tarball into Application Support (no admin required).
    static func ensureNodeRuntime() -> Result<String, ToolboxError> {
        if let found = nodeCandidates().first(where: { FileManager.default.isExecutableFile(atPath: $0) && (nodeVersion($0) ?? 0) >= 20 }) {
            return .success(found)
        }
        let runtimeNode = runtimeNodeDir.appendingPathComponent("bin/node").path
        if FileManager.default.isExecutableFile(atPath: runtimeNode),
           (nodeVersion(runtimeNode) ?? 0) >= 20 {
            return .success(runtimeNode)
        }

        let manager = FileManager.default
        let tmpDir = manager.temporaryDirectory.appendingPathComponent("openlawyer-node-\(UUID().uuidString)", isDirectory: true)
        do {
            try manager.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        } catch {
            return .failure(.message("无法创建 Node.js 安装目录：\(error.localizedDescription)"))
        }
        defer { try? manager.removeItem(at: tmpDir) }

        let indexURL = tmpDir.appendingPathComponent("index.json")
        let curlIndex = runCommand("/usr/bin/curl", [
            "--fail", "--location", "--silent", "--show-error",
            "--connect-timeout", "15", "--max-time", "60",
            "https://nodejs.org/dist/index.json", "-o", indexURL.path
        ], timeout: 70)
        guard curlIndex.status == 0,
              let data = try? Data(contentsOf: indexURL),
              let entries = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            let detail = curlIndex.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(120)
            return .failure(.message("未找到 Node.js 20+，自动下载版本列表失败：\(detail)"))
        }
        guard let version = entries.first(where: { ($0["lts"] as? String)?.isEmpty == false })?["version"] as? String else {
            return .failure(.message("未找到 Node.js 20+，无法获取 LTS 版本"))
        }
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x64"
        #endif
        let name = "node-\(version)-darwin-\(arch)"
        let tarball = tmpDir.appendingPathComponent("\(name).tar.gz")
        let url = "https://nodejs.org/dist/\(version)/\(name).tar.gz"
        let curlResult = runCommand("/usr/bin/curl", [
            "--fail", "--location", "--silent", "--show-error",
            "--connect-timeout", "15", "--max-time", "180",
            url, "-o", tarball.path
        ], timeout: 190)
        guard curlResult.status == 0, manager.fileExists(atPath: tarball.path) else {
            let detail = curlResult.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(120)
            return .failure(.message("下载 Node.js 失败：\(detail)"))
        }
        let extractDir = tmpDir.appendingPathComponent("extract", isDirectory: true)
        try? manager.createDirectory(at: extractDir, withIntermediateDirectories: true)
        let tarResult = runCommand("/usr/bin/tar", ["-xzf", tarball.path, "-C", extractDir.path], timeout: 120)
        guard tarResult.status == 0 else {
            return .failure(.message("解压 Node.js 失败：\(tarResult.output.suffix(120))"))
        }
        guard let extracted = try? manager.contentsOfDirectory(at: extractDir, includingPropertiesForKeys: nil).first else {
            return .failure(.message("解压 Node.js 后未找到运行目录"))
        }
        do {
            if manager.fileExists(atPath: runtimeNodeDir.path) {
                try manager.removeItem(at: runtimeNodeDir)
            }
            try manager.createDirectory(at: runtimeNodeDir.deletingLastPathComponent(), withIntermediateDirectories: true)
            try manager.moveItem(at: extracted, to: runtimeNodeDir)
        } catch {
            return .failure(.message("安装 Node.js 失败：\(error.localizedDescription)"))
        }
        guard manager.isExecutableFile(atPath: runtimeNode), (nodeVersion(runtimeNode) ?? 0) >= 20 else {
            return .failure(.message("Node.js 安装后无法运行"))
        }
        return .success(runtimeNode)
    }

    static func publisherDependenciesReady() -> Bool {
        let publisher = supportRoot.appendingPathComponent("publisher", isDirectory: true)
        let pkg = publisher.appendingPathComponent("node_modules/playwright-core/package.json")
        return FileManager.default.fileExists(atPath: pkg.path)
    }

    private static func npmCommand(nodePath: String) -> (executable: String, prefix: [String])? {
        let nodeDir = URL(fileURLWithPath: nodePath).deletingLastPathComponent()
        let home = FileManager.default.homeDirectoryForCurrentUser
        let scriptCandidates = [
            nodeDir.deletingLastPathComponent().appendingPathComponent("lib/node_modules/npm/bin/npm-cli.js").path,
            "/usr/local/lib/node_modules/npm/bin/npm-cli.js",
            "/opt/homebrew/lib/node_modules/npm/bin/npm-cli.js",
            home.appendingPathComponent(".npm-global/lib/node_modules/npm/bin/npm-cli.js").path
        ]
        if let script = scriptCandidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
            return (nodePath, [script])
        }
        let binCandidates = [
            nodeDir.appendingPathComponent("npm").path,
            "/usr/local/bin/npm",
            "/opt/homebrew/bin/npm",
            home.appendingPathComponent(".local/bin/npm").path,
            home.appendingPathComponent(".npm-global/bin/npm").path,
            home.appendingPathComponent(".local/node/bin/npm").path
        ]
        if let npm = binCandidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
            return (npm, [])
        }
        return nil
    }

    private static let publisherBootstrapLock = NSLock()

    /// Ensure the bundled publisher scripts can run: sync from checkout, find or
    /// install Node.js 20+, and install playwright-core when node_modules is absent.
    /// Serialized because startup checks + collection may call it concurrently.
    static func ensurePublisherReady() -> Result<(node: String, scriptDirectory: URL), ToolboxError> {
        publisherBootstrapLock.lock()
        defer { publisherBootstrapLock.unlock() }
        installIfNeeded()
        syncPublisherScripts()
        let node: String
        switch ensureNodeRuntime() {
        case .success(let path): node = path
        case .failure(let error): return .failure(error)
        }
        let publisher = supportRoot.appendingPathComponent("publisher", isDirectory: true)
        let scriptProbe = publisher.appendingPathComponent("multi-publish.mjs")
        guard FileManager.default.fileExists(atPath: scriptProbe.path) else {
            return .failure(.message("未找到浏览器采集脚本，请确认从 git 下载的仓库完整后重新构建应用"))
        }
        if publisherDependenciesReady() {
            return .success((node, publisher))
        }
        guard let npm = npmCommand(nodePath: node) else {
            return .failure(.message("未找到 npm，无法自动安装浏览器会话依赖 playwright-core"))
        }
        let env = nodeEnvironment(extra: ["OPENLAWYER_BOOTSTRAP": "1"])
        let result = runCommand(
            npm.executable,
            npm.prefix + ["install", "--omit=dev", "--no-audit", "--no-fund", "--ignore-scripts", "--loglevel=error"],
            currentDirectory: publisher,
            environment: env,
            timeout: 180
        )
        guard result.status == 0, publisherDependenciesReady() else {
            let detail = result.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(220)
            return .failure(.message("自动安装浏览器采集依赖失败（请检查网络）：\(detail)"))
        }
        return .success((node, publisher))
    }

    // MARK: - Python / TTS / video runtime bootstrap

    private static let ttsRuntimeLock = NSLock()
    private static let videoRuntimeLock = NSLock()

    private static func python3Candidates() -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var candidates = [
            "/usr/bin/python3",
            "/opt/homebrew/bin/python3",
            "/usr/local/bin/python3",
            home.appendingPathComponent(".local/bin/python3").path
        ]
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            candidates += envPath.split(separator: ":").map { "\($0)/python3" }
        }
        var seen = Set<String>()
        return candidates.filter { seen.insert($0).inserted }
    }

    private static func existingEdgeTTS() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var candidates = [
            appSupport("tts-venv/bin/edge-tts").path,
            home.appendingPathComponent(".local/bin/edge-tts").path,
            "/opt/homebrew/bin/edge-tts",
            "/usr/local/bin/edge-tts"
        ]
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            candidates += envPath.split(separator: ":").map { "\($0)/edge-tts" }
        }
        var seen = Set<String>()
        return candidates.first { seen.insert($0).inserted && FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Ensures edge-tts exists in Application Support/OpenLawyer/tts-venv.
    static func ensureTTSRuntime() -> Result<String, ToolboxError> {
        ttsRuntimeLock.lock()
        defer { ttsRuntimeLock.unlock() }

        if let edge = existingEdgeTTS() {
            if runCommand(edge, ["--help"], timeout: 20).status == 0 {
                return .success(edge)
            }
            // 旧环境损坏时重建（例如旧 python 路径已不存在）。
            let venv = appSupport("tts-venv")
            if edge.hasPrefix(venv.path) {
                try? FileManager.default.removeItem(at: venv)
            }
        }

        guard let python = python3Candidates().first(where: {
            FileManager.default.isExecutableFile(atPath: $0)
                && runCommand($0, ["--version"], timeout: 15).status == 0
        }) else {
            return .failure(.message("未找到可用 python3，无法安装神经网络语音"))
        }
        let venv = appSupport("tts-venv")
        let venvPython = venv.appendingPathComponent("bin/python3").path
        let venvPip = venv.appendingPathComponent("bin/pip").path
        try? FileManager.default.createDirectory(at: applicationSupportRoot, withIntermediateDirectories: true)
        if !FileManager.default.isExecutableFile(atPath: venvPython) {
            let create = runCommand(python, ["-m", "venv", venv.path], timeout: 120)
            guard create.status == 0 else {
                return .failure(.message("创建语音环境失败：\(create.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(180))"))
            }
        }
        let edge = venv.appendingPathComponent("bin/edge-tts").path
        if !FileManager.default.isExecutableFile(atPath: edge) || runCommand(edge, ["--help"], timeout: 20).status != 0 {
            guard FileManager.default.isExecutableFile(atPath: venvPip) else {
                return .failure(.message("语音环境缺少 pip，无法安装 edge-tts"))
            }
            let install = runCommand(venvPip, [
                "install", "--disable-pip-version-check", "--quiet", "--upgrade", "edge-tts"
            ], timeout: 240)
            guard install.status == 0 else {
                return .failure(.message("安装神经网络语音失败（请检查网络）：\(install.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(180))"))
            }
        }
        guard FileManager.default.isExecutableFile(atPath: edge),
              runCommand(edge, ["--help"], timeout: 20).status == 0 else {
            return .failure(.message("神经网络语音安装后无法运行"))
        }
        return .success(edge)
    }

    private static func findFFmpeg() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var candidates = [
            appSupport("video-venv/bin/ffmpeg").path,
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg",
            "/usr/bin/ffmpeg",
            home.appendingPathComponent(".local/bin/ffmpeg").path
        ]
        if let envPath = ProcessInfo.processInfo.environment["PATH"] {
            candidates += envPath.split(separator: ":").map { "\($0)/ffmpeg" }
        }
        var seen = Set<String>()
        return candidates.first {
            seen.insert($0).inserted
                && FileManager.default.isExecutableFile(atPath: $0)
                && runCommand($0, ["-version"], timeout: 15).status == 0
        }
    }

    private static func pythonImportsOK(_ python: String) -> Bool {
        runCommand(python, ["-c", "import PIL, numpy"], timeout: 30).status == 0
    }

    private static func mediaEnvironment(python: String, ffmpeg: String) -> [String: String] {
        var env = baseEnvironment()
        var paths = [
            URL(fileURLWithPath: python).deletingLastPathComponent().path,
            URL(fileURLWithPath: ffmpeg).deletingLastPathComponent().path,
            appSupport("tts-venv/bin").path
        ]
        if let current = env["PATH"], !current.isEmpty { paths.append(current) }
        var seen = Set<String>()
        env["PATH"] = paths.filter { seen.insert($0).inserted }.joined(separator: ":")
        env["PYTHONIOENCODING"] = "utf-8"
        env["PIP_DISABLE_PIP_VERSION_CHECK"] = "1"
        return env
    }

    /// Ensures Python (Pillow + numpy) and ffmpeg are available for make_video.py.
    /// Missing packages are installed once into Application Support/OpenLawyer/video-venv.
    static func ensureVideoRuntime() -> Result<VideoRuntime, ToolboxError> {
        videoRuntimeLock.lock()
        defer { videoRuntimeLock.unlock() }

        let manager = FileManager.default
        let venv = appSupport("video-venv")
        let venvPython = venv.appendingPathComponent("bin/python3").path
        let venvPip = venv.appendingPathComponent("bin/pip").path

        var python: String?
        for candidate in [venvPython] + python3Candidates()
        where manager.isExecutableFile(atPath: candidate) && pythonImportsOK(candidate) {
            python = candidate
            break
        }
        var ffmpeg = findFFmpeg()

        if python == nil || ffmpeg == nil {
            guard let basePython = python3Candidates().first(where: {
                manager.isExecutableFile(atPath: $0)
                    && runCommand($0, ["--version"], timeout: 15).status == 0
            }) else {
                return .failure(.message("未找到可用 python3，无法准备视频渲染环境"))
            }
            try? manager.createDirectory(at: applicationSupportRoot, withIntermediateDirectories: true)
            if !manager.isExecutableFile(atPath: venvPython) {
                let create = runCommand(basePython, ["-m", "venv", venv.path], timeout: 120)
                guard create.status == 0 else {
                    return .failure(.message("创建视频渲染环境失败：\(create.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(180))"))
                }
            }
            guard manager.isExecutableFile(atPath: venvPip) else {
                return .failure(.message("视频渲染环境缺少 pip，无法安装依赖"))
            }
            var packages: [String] = []
            if !pythonImportsOK(venvPython) { packages += ["pillow", "numpy"] }
            if ffmpeg == nil { packages.append("imageio-ffmpeg") }
            if !packages.isEmpty {
                let install = runCommand(venvPip, [
                    "install", "--disable-pip-version-check", "--quiet"
                ] + packages, timeout: 420)
                guard install.status == 0 else {
                    return .failure(.message("自动安装视频渲染依赖失败（请检查网络）：\(install.output.trimmingCharacters(in: .whitespacesAndNewlines).suffix(200))"))
                }
            }
            guard pythonImportsOK(venvPython) else {
                return .failure(.message("视频渲染依赖 Pillow / numpy 安装后仍无法导入"))
            }
            python = venvPython
            if ffmpeg == nil {
                let resolve = runCommand(venvPython, ["-c", "import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())"], timeout: 30)
                if resolve.status == 0,
                   let binary = resolve.output.split(separator: "\n")
                    .map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) })
                    .last(where: { $0.hasPrefix("/") && manager.isExecutableFile(atPath: $0) }) {
                    let link = venv.appendingPathComponent("bin/ffmpeg")
                    try? manager.removeItem(at: link)
                    try? manager.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: binary))
                    if manager.isExecutableFile(atPath: link.path) { ffmpeg = link.path }
                }
            }
        }

        guard let python, let ffmpeg else {
            return .failure(.message("视频渲染环境准备失败：缺少 Python 图像库或 ffmpeg"))
        }
        return .success(VideoRuntime(
            python: python,
            environment: mediaEnvironment(python: python, ffmpeg: ffmpeg),
            ffmpeg: ffmpeg
        ))
    }

    static func runVideoScript(
        python: String,
        script: String,
        arguments: [String],
        environment: [String: String],
        timeout: TimeInterval = 1800
    ) -> (status: Int32, output: String) {
        runCommand(python, [script] + arguments, environment: environment, timeout: timeout)
    }

    /// Run a publisher Node script with the resolved runtime and environment.
    static func runPublisherScript(
        _ name: String,
        arguments: [String],
        extraEnvironment: [String: String] = [:],
        timeout: TimeInterval = 300
    ) -> (status: Int32, output: String) {
        switch ensurePublisherReady() {
        case .failure(let error):
            return (2, error.localizedDescription)
        case .success(let info):
            let script = info.scriptDirectory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: script.path) else {
                return (2, "发布脚本不存在：\(name)")
            }
            return runCommand(
                info.node,
                [script.path] + arguments,
                currentDirectory: info.scriptDirectory,
                environment: nodeEnvironment(extra: extraEnvironment),
                timeout: timeout
            )
        }
    }
}
