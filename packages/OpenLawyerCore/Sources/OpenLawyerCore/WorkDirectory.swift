import Foundation

public struct WorkDirectoryEntry: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    public let relativePath: String
    public let isDirectory: Bool
    public let size: Int64
    public let modifiedAt: Double
    public let mimeType: String

    public init(
        id: String? = nil,
        name: String,
        relativePath: String,
        isDirectory: Bool,
        size: Int64 = 0,
        modifiedAt: Double = 0,
        mimeType: String = "application/octet-stream"
    ) {
        self.id = id ?? relativePath
        self.name = name
        self.relativePath = relativePath
        self.isDirectory = isDirectory
        self.size = size
        self.modifiedAt = modifiedAt
        self.mimeType = mimeType
    }
}

public struct WorkDirectoryListing: Codable, Sendable {
    public let path: String
    public let entries: [WorkDirectoryEntry]

    public init(path: String, entries: [WorkDirectoryEntry]) {
        self.path = path
        self.entries = entries
    }
}

public enum WorkDirectoryAccessError: Error, LocalizedError, Sendable {
    case invalidPath
    case notFound
    case notDirectory
    case tooLarge
    case unreadable

    public var statusCode: Int {
        switch self {
        case .invalidPath: return 400
        case .notFound: return 404
        case .notDirectory: return 400
        case .tooLarge: return 413
        case .unreadable: return 500
        }
    }

    public var errorDescription: String? {
        switch self {
        case .invalidPath: return "工作目录路径不合法"
        case .notFound: return "文件或目录不存在"
        case .notDirectory: return "目标不是目录"
        case .tooLarge: return "文件超过 200MB，暂不支持移动端下载"
        case .unreadable: return "文件读取失败"
        }
    }
}

/// Mac 端「工作文档」目录的远程只读访问（列表/下载），带路径穿越和大小保护。
public enum WorkDirectoryStore {
    public static let maxDownloadBytes: Int64 = 200 * 1024 * 1024
    private static let hiddenRootNames: Set<String> = ["工作文档的历史记录"]

    private static let allowedSiblingDirectories: Set<String> = ["deliverables", "contracts", "media", "videos"]

    private static func isResolvedAllowed(_ resolved: URL, root: URL) -> Bool {
        let normalizedRoot = root.standardizedFileURL
        let rootPath = normalizedRoot.path.hasSuffix("/") ? normalizedRoot.path : normalizedRoot.path + "/"
        if resolved.path == normalizedRoot.path || resolved.path.hasPrefix(rootPath) { return true }
        let parent = normalizedRoot.deletingLastPathComponent().standardizedFileURL
        for name in allowedSiblingDirectories {
            let allowed = parent.appendingPathComponent(name).standardizedFileURL
            let prefix = allowed.path.hasSuffix("/") ? allowed.path : allowed.path + "/"
            if resolved.path == allowed.path || resolved.path.hasPrefix(prefix) { return true }
        }
        return false
    }

    public static func safeURL(root: URL, relativePath: String) -> URL? {
        let raw = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("/") || raw.contains("\\") || raw.contains("\0") { return nil }
        let components = raw.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if components.contains(where: { $0 == ".." || $0 == "." }) { return nil }
        let normalizedRoot = root.standardizedFileURL
        let candidate = components.isEmpty
            ? normalizedRoot
            : normalizedRoot.appendingPathComponent(components.joined(separator: "/")).standardizedFileURL
        let rootPath = normalizedRoot.path.hasSuffix("/") ? normalizedRoot.path : normalizedRoot.path + "/"
        guard candidate.path == normalizedRoot.path || candidate.path.hasPrefix(rootPath) else { return nil }
        // 工作文档根目录里有 交付物/合同/图片与素材/视频 等指向 Application Support 下工作目录的符号链接。
        // 解析符号链接后必须仍位于工作文档根目录或其受信任的工作目录内，防止借链接读取模型 Key 等敏感文件。
        let resolved = candidate.resolvingSymlinksInPath().standardizedFileURL
        guard isResolvedAllowed(resolved, root: normalizedRoot) else { return nil }
        return candidate
    }

    public static func listing(root: URL, path: String = "") throws -> WorkDirectoryListing {
        guard let directory = safeURL(root: root, relativePath: path) else {
            throw WorkDirectoryAccessError.invalidPath
        }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDir) else {
            throw WorkDirectoryAccessError.notFound
        }
        guard isDir.boolValue else { throw WorkDirectoryAccessError.notDirectory }
        let normalizedPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .isSymbolicLinkKey]
        // macOS 上对符号链接目录直接 contentsOfDirectory 会报 ENOTDIR，需要读取解析后的物理目录 URL。
        let physicalDirectory = directory.resolvingSymlinksInPath().standardizedFileURL
        guard isResolvedAllowed(physicalDirectory, root: root.standardizedFileURL) else {
            throw WorkDirectoryAccessError.invalidPath
        }
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                at: physicalDirectory,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles]
            )
        } catch {
            throw WorkDirectoryAccessError.unreadable
        }
        var result: [WorkDirectoryEntry] = []
        result.reserveCapacity(urls.count)
        for url in urls {
            let name = url.lastPathComponent
            if name.hasPrefix(".") { continue }
            if normalizedPath.isEmpty && hiddenRootNames.contains(name) { continue }
            var childIsDir: ObjCBool = false
            let exists = FileManager.default.fileExists(atPath: url.path, isDirectory: &childIsDir)
            guard exists else { continue }
            let isDirectory = childIsDir.boolValue
            let values = try? url.resourceValues(forKeys: Set(keys))
            let modified: Double
            if let date = values?.contentModificationDate {
                modified = date.timeIntervalSince1970
            } else if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
                      let date = attrs[.modificationDate] as? Date {
                modified = date.timeIntervalSince1970
            } else {
                modified = 0
            }
            let size: Int64 = isDirectory ? 0 : Int64(values?.fileSize ?? 0)
            let relative = normalizedPath.isEmpty ? name : normalizedPath + "/" + name
            result.append(WorkDirectoryEntry(
                id: relative,
                name: name,
                relativePath: relative,
                isDirectory: isDirectory,
                size: size,
                modifiedAt: modified,
                mimeType: isDirectory ? "inode/directory" : mimeType(for: url)
            ))
        }
        result.sort { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory && !b.isDirectory }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        return WorkDirectoryListing(path: normalizedPath, entries: result)
    }

    public static func download(root: URL, path: String) throws -> (data: Data, fileName: String, mimeType: String) {
        guard let fileURL = safeURL(root: root, relativePath: path), !path.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WorkDirectoryAccessError.invalidPath
        }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir) else {
            throw WorkDirectoryAccessError.notFound
        }
        guard !isDir.boolValue else { throw WorkDirectoryAccessError.notDirectory }
        let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        if let size = attributes?[.size] as? NSNumber, size.int64Value > maxDownloadBytes {
            throw WorkDirectoryAccessError.tooLarge
        }
        guard let data = try? Data(contentsOf: fileURL, options: [.mappedIfSafe]) else {
            throw WorkDirectoryAccessError.unreadable
        }
        if Int64(data.count) > maxDownloadBytes { throw WorkDirectoryAccessError.tooLarge }
        return (data, fileURL.lastPathComponent, mimeType(for: fileURL))
    }

    public static func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "pdf": return "application/pdf"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "heic", "heif": return "image/heic"
        case "mp4": return "video/mp4"
        case "mov": return "video/quicktime"
        case "m4v": return "video/x-m4v"
        case "mp3": return "audio/mpeg"
        case "m4a": return "audio/mp4"
        case "wav": return "audio/wav"
        case "txt", "log": return "text/plain"
        case "md": return "text/markdown"
        case "html", "htm": return "text/html"
        case "json": return "application/json"
        case "csv": return "text/csv"
        case "docx": return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        case "xlsx": return "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        case "pptx": return "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        case "doc": return "application/msword"
        case "xls": return "application/vnd.ms-excel"
        case "ppt": return "application/vnd.ms-powerpoint"
        case "zip": return "application/zip"
        default: return "application/octet-stream"
        }
    }
}
