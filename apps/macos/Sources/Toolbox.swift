import Foundation

/// Keeps every helper script, database and CLI outside ~/Desktop so macOS never
/// asks for Desktop/Documents folder access. Everything is installed once into
/// Application Support and resolved from there at runtime.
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

    static var supportRoot: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/tools", isDirectory: true)
    }

    /// Development checkout. Used only as the copy source; never executed from.
    static var repoTools: URL? {
        var candidates: [URL] = []
        if let resource = Bundle.main.resourceURL {
            candidates.append(resource.appendingPathComponent("tools", isDirectory: true))
        }
        candidates.append(
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Desktop/OpenLawyer/tools", isDirectory: true)
        )
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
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
    }

    /// Keep updated deliverable scripts in sync with the installed helper bundle.
    static func syncDeliverablesScripts() {
        guard let source = repoTools?.appendingPathComponent("deliverables", isDirectory: true) else { return }
        let target = supportRoot.appendingPathComponent("deliverables", isDirectory: true)
        let manager = FileManager.default
        for name in ["make-h5.mjs", "make-ppt.mjs"] {
            let from = source.appendingPathComponent(name)
            let to = target.appendingPathComponent(name)
            guard manager.fileExists(atPath: from.path) else { continue }
            if let fromData = try? Data(contentsOf: from),
               let toData = try? Data(contentsOf: to),
               fromData == toData {
                continue
            }
            try? manager.createDirectory(at: target, withIntermediateDirectories: true)
            try? manager.removeItem(at: to)
            try? manager.copyItem(at: from, to: to)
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
            let targetDir = supportRoot.appendingPathComponent(item.folder, isDirectory: true)
            let to = targetDir.appendingPathComponent(item.file)
            guard manager.fileExists(atPath: from.path) else { continue }
            let differs: Bool
            if let fromData = try? Data(contentsOf: from),
               let toData = try? Data(contentsOf: to) {
                differs = fromData != toData
            } else {
                differs = true
            }
            guard differs else { continue }
            try? manager.createDirectory(at: targetDir, withIntermediateDirectories: true)
            try? manager.removeItem(at: to)
            try? manager.copyItem(at: from, to: to)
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
}
