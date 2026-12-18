import SwiftUI
import AppKit
import OpenLawyerCore

/// 面向律师的「工作文档」目录：只放交付物、合同、图片素材、视频和导出的文档，
/// 不混入数据库、模型 Key、浏览器登录态等服务与 Agent 内部数据。
enum WorkDocumentsFolder {
    private static var appSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer", isDirectory: true)
    }

    static var root: URL {
        appSupport.appendingPathComponent("工作文档", isDirectory: true)
    }

    static var exports: URL {
        root.appendingPathComponent("文档导出", isDirectory: true)
    }

    static var historyRoot: URL {
        root.appendingPathComponent("工作文档的历史记录", isDirectory: true)
    }

    static var historyMetadata: URL {
        appSupport.appendingPathComponent("workdoc_history.json")
    }

    @discardableResult
    static func prepare() -> URL {
        let manager = FileManager.default
        try? manager.createDirectory(at: root, withIntermediateDirectories: true)
        try? manager.createDirectory(at: exports, withIntermediateDirectories: true)
        try? manager.createDirectory(at: historyRoot, withIntermediateDirectories: true)
        linkFolder(name: "交付物", target: appSupport.appendingPathComponent("deliverables", isDirectory: true))
        linkFolder(name: "合同", target: appSupport.appendingPathComponent("contracts", isDirectory: true))
        linkFolder(name: "图片与素材", target: appSupport.appendingPathComponent("media", isDirectory: true))
        linkFolder(name: "视频", target: appSupport.appendingPathComponent("videos", isDirectory: true))
        return root
    }

    private static func linkFolder(name: String, target: URL) {
        let manager = FileManager.default
        let linkURL = root.appendingPathComponent(name, isDirectory: true)
        if manager.fileExists(atPath: linkURL.path) {
            return
        }
        try? manager.createDirectory(at: target, withIntermediateDirectories: true)
        // 如果遗留了指向旧位置的失效符号链接，先清理再重建。
        if let attrs = try? manager.attributesOfItem(atPath: linkURL.path),
           let type = attrs[.type] as? FileAttributeType, type == .typeSymbolicLink {
            try? manager.removeItem(at: linkURL)
        }
        try? manager.createSymbolicLink(at: linkURL, withDestinationURL: target)
    }
}


// MARK: - 工作文档版本历史

struct WorkDocumentVersion: Codable, Identifiable, Hashable {
    let id: String
    let timestamp: Date
    let summary: String
    let size: Int64
    let snapshotRelativePath: String

    var snapshotURL: URL {
        WorkDocumentsFolder.historyRoot.appendingPathComponent(snapshotRelativePath)
    }

    var sizeText: String {
        WorkDocumentHistoryStore.formatSize(size)
    }
}

struct WorkDocumentRecord: Codable, Identifiable, Hashable {
    let id: String
    let relativePath: String
    var modifiedAt: Date
    var size: Int64
    var exists: Bool
    var versions: [WorkDocumentVersion]

    var fileName: String {
        (relativePath as NSString).lastPathComponent
    }

    var currentURL: URL {
        WorkDocumentsFolder.root.appendingPathComponent(relativePath)
    }

    var latestVersion: WorkDocumentVersion? {
        versions.max { $0.timestamp < $1.timestamp }
    }

    var latestTimestamp: Date {
        latestVersion?.timestamp ?? modifiedAt
    }
}

/// 监听「工作文档」目录并把每次新增/保存记录为带时间戳的本地快照。
/// 律师用 Word 打开保存、或直接把文件丢进工作目录，都会自动生成新版本和变更简要。
final class WorkDocumentHistoryStore: ObservableObject {
    static let shared = WorkDocumentHistoryStore()
    @Published private(set) var records: [WorkDocumentRecord] = []

    private let queue = DispatchQueue(label: "com.openlawyer.workdocument.history", qos: .utility)
    private var storedRecords: [WorkDocumentRecord] = []
    private var isScanning = false
    private var timer: Timer?
    private let maxTrackedSize: Int64 = 200_000_000

    private static let skippedFolderNames: Set<String> = ["工作文档的历史记录"]
    private static let skippedExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "gif", "webp", "bmp", "tif", "tiff",
        "mp4", "mov", "m4v", "avi", "mkv", "webm", "mp3", "wav", "m4a", "flac",
        "zip", "rar", "7z", "dmg", "pkg", "app"
    ]

    private init() {
        if let data = try? Data(contentsOf: WorkDocumentsFolder.historyMetadata),
           let decoded = try? JSONDecoder().decode([WorkDocumentRecord].self, from: data) {
            storedRecords = decoded.map { record in
                var copy = record
                copy.versions.sort { $0.timestamp < $1.timestamp }
                return copy
            }
        }
        records = Self.sorted(storedRecords)
    }

    func start() {
        guard timer == nil else { return }
        WorkDocumentsFolder.prepare()
        scanNow()
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.scanNow()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func scanNow() {
        queue.async { [weak self] in
            guard let self, !self.isScanning else { return }
            self.isScanning = true
            let result = self.scan(records: self.storedRecords)
            self.isScanning = false
            guard result.changed else { return }
            self.storedRecords = result.records
            self.persist(result.records)
            let sorted = Self.sorted(result.records)
            DispatchQueue.main.async { [weak self] in
                self?.records = sorted
            }
        }
    }

    static func formatSize(_ size: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }

    private static func sorted(_ records: [WorkDocumentRecord]) -> [WorkDocumentRecord] {
        records.sorted { lhs, rhs in
            if lhs.latestTimestamp != rhs.latestTimestamp {
                return lhs.latestTimestamp > rhs.latestTimestamp
            }
            return lhs.fileName.localizedCompare(rhs.fileName) == .orderedAscending
        }
    }

    private func persist(_ records: [WorkDocumentRecord]) {
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: WorkDocumentsFolder.historyMetadata, options: .atomic)
    }

    private func scan(records: [WorkDocumentRecord]) -> (records: [WorkDocumentRecord], changed: Bool) {
        WorkDocumentsFolder.prepare()
        var files: [URL] = []
        var visited = Set<String>()
        Self.collectFiles(at: WorkDocumentsFolder.root, visited: &visited, into: &files)

        let rootPath = WorkDocumentsFolder.root.standardizedFileURL.path
        var byPath = Dictionary(uniqueKeysWithValues: records.map { ($0.relativePath, $0) })
        var seen = Set<String>()
        var changed = false

        for file in files {
            let values = try? file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey])
            guard values?.isRegularFile == true else { continue }
            let size = Int64(values?.fileSize ?? 0)
            guard size <= maxTrackedSize else { continue }
            let filePath = file.standardizedFileURL.path
            guard filePath.hasPrefix(rootPath + "/") else { continue }
            let relativePath = String(filePath.dropFirst(rootPath.count + 1))
            guard !relativePath.isEmpty else { continue }
            let mtime = values?.contentModificationDate ?? Date()
            seen.insert(relativePath)

            if var record = byPath[relativePath] {
                if record.exists,
                   abs(record.modifiedAt.timeIntervalSince(mtime)) < 0.001,
                   record.size == size {
                    continue
                }
                let lastTime = record.versions.last?.timestamp ?? .distantPast
                let timestamp = max(Date(), lastTime.addingTimeInterval(0.001))
                let previousText = record.versions.last.flatMap { version -> String? in
                    let url = version.snapshotURL
                    return FileManager.default.fileExists(atPath: url.path) ? Self.extractText(url) : nil
                }
                let newText = Self.extractText(file)
                let summary = Self.summary(
                    previousText: previousText,
                    newText: newText,
                    previousSize: record.size,
                    newSize: size,
                    isFirst: false
                )
                if let snapshotRelative = Self.saveSnapshot(file: file, documentID: record.id, timestamp: timestamp) {
                    let version = WorkDocumentVersion(
                        id: UUID().uuidString,
                        timestamp: timestamp,
                        summary: summary,
                        size: size,
                        snapshotRelativePath: snapshotRelative
                    )
                    record.versions.append(version)
                }
                record.modifiedAt = mtime
                record.size = size
                record.exists = true
                byPath[relativePath] = record
                changed = true
            } else {
                let id = Self.makeDocumentID(fileName: file.lastPathComponent)
                let timestamp = Date()
                let text = Self.extractText(file)
                let summary = Self.summary(
                    previousText: nil,
                    newText: text,
                    previousSize: 0,
                    newSize: size,
                    isFirst: true
                )
                let snapshotRelative = Self.saveSnapshot(file: file, documentID: id, timestamp: timestamp)
                let version = WorkDocumentVersion(
                    id: UUID().uuidString,
                    timestamp: timestamp,
                    summary: snapshotRelative == nil ? "首次纳入记录（快照保存失败）" : summary,
                    size: size,
                    snapshotRelativePath: snapshotRelative ?? ""
                )
                let record = WorkDocumentRecord(
                    id: id,
                    relativePath: relativePath,
                    modifiedAt: mtime,
                    size: size,
                    exists: true,
                    versions: [version]
                )
                byPath[relativePath] = record
                changed = true
            }
        }

        for (path, var record) in byPath where !seen.contains(path) && record.exists {
            record.exists = false
            byPath[path] = record
            changed = true
        }
        return (Array(byPath.values), changed)
    }

    private static func collectFiles(at directory: URL, visited: inout Set<String>, into files: inout [URL]) {
        let resolved = directory.resolvingSymlinksInPath().standardizedFileURL.path
        guard visited.insert(resolved).inserted else { return }
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        for entry in entries {
            let name = entry.lastPathComponent
            if skippedFolderNames.contains(name) || name.hasPrefix("~$") || name.hasPrefix(".") { continue }
            let values = try? entry.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey])
            let isDirectory = values?.isDirectory ?? false
            if isDirectory {
                if ["pages", "key", "numbers", "rtfd"].contains(entry.pathExtension.lowercased()) { continue }
                collectFiles(at: entry, visited: &visited, into: &files)
            } else if values?.isRegularFile == true || values?.isSymbolicLink == true {
                if skippedExtensions.contains(entry.pathExtension.lowercased()) { continue }
                files.append(entry)
            }
        }
    }

    private static func extractText(_ url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        if ext == "pdf" {
            if case .success(let text) = ContractFileImporter.readPDF(url) { return text }
            return nil
        }
        return ContractFileImporter.read(url)
    }

    private static func summary(
        previousText: String?,
        newText: String?,
        previousSize: Int64,
        newSize: Int64,
        isFirst: Bool
    ) -> String {
        if isFirst {
            if let newText, !newText.isEmpty { return "首次纳入记录 · 已读取 \(newText.count) 字" }
            return "首次纳入记录 · \(formatSize(newSize))"
        }
        guard let newText else {
            let delta = newSize - previousSize
            if delta == 0 { return "保存新版本 · 文件已更新（未解析出文字）" }
            return "保存新版本 · 大小\(delta > 0 ? "增加" : "减少") \(formatSize(abs(delta)))"
        }
        guard let previousText else {
            return "保存新版本 · 已读取 \(newText.count) 字"
        }
        if previousText == newText {
            return "保存新版本 · 内容无明显变化"
        }
        let oldLines = previousText.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let newLines = newText.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let difference = newLines.difference(from: oldLines)
        var added = 0
        var removed = 0
        var snippet: String?
        for change in difference {
            switch change {
            case .insert(_, let element, _):
                added += 1
                if snippet == nil, !element.isEmpty { snippet = element }
            case .remove(_, _, _):
                removed += 1
            }
        }
        if added == 0 && removed == 0 {
            return "保存新版本 · 内容已修改"
        }
        var text = "保存新版本：内容已修改（新增 \(added) 行、删改 \(removed) 行）"
        if let snippet, !snippet.isEmpty {
            text += "；变更摘要：\(String(snippet.prefix(42)))"
        }
        return text
    }

    private static func makeDocumentID(fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        let safe = sanitizeName(base.isEmpty ? "文档" : base)
        return "\(safe)-\(UUID().uuidString.prefix(6).lowercased())"
    }

    private static func sanitizeName(_ raw: String) -> String {
        let value = raw
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let clipped = String(value.prefix(40))
        return clipped.isEmpty ? "文档" : clipped
    }

    private static func saveSnapshot(file: URL, documentID: String, timestamp: Date) -> String? {
        let manager = FileManager.default
        let folder = WorkDocumentsFolder.historyRoot.appendingPathComponent(documentID, isDirectory: true)
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            let base = sanitizeName((file.lastPathComponent as NSString).deletingPathExtension)
            let ext = file.pathExtension
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
            let stamp = formatter.string(from: timestamp)
            let suffix = ext.isEmpty ? "" : ".\(ext)"
            var snapshotName = "\(base)-\(stamp)\(suffix)"
            var target = folder.appendingPathComponent(snapshotName)
            var counter = 2
            while manager.fileExists(atPath: target.path) {
                snapshotName = "\(base)-\(stamp)-\(counter)\(suffix)"
                target = folder.appendingPathComponent(snapshotName)
                counter += 1
            }
            try manager.copyItem(at: file, to: target)
            return "\(documentID)/\(snapshotName)"
        } catch {
            return nil
        }
    }
}

// MARK: - 工作文档与历史记录页面

private enum WorkDocumentPeriod: String, CaseIterable, Identifiable {
    case all
    case today
    case week
    case month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .today: return "今天"
        case .week: return "近7天"
        case .month: return "近30天"
        }
    }

    func matches(_ date: Date) -> Bool {
        let calendar = Calendar.current
        let now = Date()
        switch self {
        case .all:
            return true
        case .today:
            return calendar.isDateInToday(date)
        case .week:
            let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
            return date >= start && date <= now.addingTimeInterval(60)
        case .month:
            let start = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now)) ?? now
            return date >= start && date <= now.addingTimeInterval(60)
        }
    }
}

struct WorkDocumentsHistoryView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var history = WorkDocumentHistoryStore.shared
    @State private var query = ""
    @State private var period: WorkDocumentPeriod = .all

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    private static let shortTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter
    }()

    private var matchedRecords: [(record: WorkDocumentRecord, versions: [WorkDocumentVersion])] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var result: [(record: WorkDocumentRecord, versions: [WorkDocumentVersion])] = []
        for record in history.records {
            let sortedVersions = record.versions.sorted { $0.timestamp > $1.timestamp }
            let nameMatches = q.isEmpty
                || record.fileName.lowercased().contains(q)
                || record.relativePath.lowercased().contains(q)
            var versions = sortedVersions.filter { period.matches($0.timestamp) }
            if !q.isEmpty && !nameMatches {
                versions = versions.filter { version in
                    let haystack = [
                        record.fileName,
                        record.relativePath,
                        version.summary,
                        Self.timeFormatter.string(from: version.timestamp),
                        Self.shortTimeFormatter.string(from: version.timestamp)
                    ].joined(separator: " ").lowercased()
                    return haystack.contains(q)
                }
            }
            guard !versions.isEmpty else { continue }
            result.append((record, versions))
        }
        return result
    }

    private var totalVersionCount: Int {
        history.records.reduce(0) { $0 + $1.versions.count }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    historyHeader
                    filterBar
                    if matchedRecords.isEmpty {
                        EmptyHint(
                            symbol: "clock.arrow.circlepath",
                            title: query.isEmpty && period == .all ? "还没有工作文档记录" : "没有匹配的历史记录",
                            detail: query.isEmpty && period == .all
                                ? "直接从 Finder 把 Word、PDF、TXT 等文件丢进工作文档目录，或将对话文档导出到工作文档，系统会自动读取并记录版本。"
                                : "可尝试按文件名、日期时间（如 2026-12-19）搜索，或切换时间范围。"
                        )
                        .panel(padding: 22)
                    } else {
                        ForEach(matchedRecords, id: \.record.id) { item in
                            documentCard(item.record, versions: item.versions)
                        }
                    }
                }
                .padding(24)
            }
        }
        .frame(minWidth: 880, minHeight: 660)
        .background(Theme.bg)
        .onAppear { history.scanNow() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("工作文档")
                    .scaledFont(size: 17, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("工作目录已纳入版本管理 · 每次保存自动留存时间戳与变更简要")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            Button("立即扫描") { history.scanNow() }
                .buttonStyle(GhostButtonStyle())
            Button("在 Finder 打开工作目录") {
                NSWorkspace.shared.open(WorkDocumentsFolder.prepare())
            }
            .buttonStyle(GhostButtonStyle())
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var historyHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.accent.opacity(0.13))
                Image(systemName: "clock.arrow.circlepath")
                    .scaledFont(size: 17, weight: .semibold)
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("工作文档的历史记录")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("\(history.records.count) 个文档 · \(totalVersionCount) 个版本")
                        .scaledMono(9.5)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.accent.opacity(0.13)))
                        .foregroundStyle(Theme.accent)
                }
                Text("所有版本同步保存在工作目录的「工作文档的历史记录」文件夹内；每个版本都可直接拖到桌面或其他文件夹，点击打开即可查看当前文档或历史版本。")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(3)
            }
            Spacer(minLength: 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(padding: 16)
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                TextField("按文件名、日期或时间搜索，例如：合同、2026-12-19、10:30", text: $query)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 12)
                    .foregroundStyle(Theme.text)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .scaledFont(size: 12)
                            .foregroundStyle(Theme.muted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))

            HStack(spacing: 8) {
                ForEach(WorkDocumentPeriod.allCases) { item in
                    let selected = period == item
                    Button {
                        period = item
                    } label: {
                        Text(item.title)
                            .scaledFont(size: 11, weight: selected ? .semibold : .medium)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(selected ? Theme.accent.opacity(0.16) : Theme.panel)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(selected ? Theme.accent.opacity(0.45) : Theme.border, lineWidth: 1)
                            )
                            .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("共 \(matchedRecords.count) 个文档")
                    .scaledMono(9.5)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private func documentCard(_ record: WorkDocumentRecord, versions: [WorkDocumentVersion]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.accent.opacity(0.12))
                    Image(systemName: fileSymbol(record.fileName))
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Button {
                        if record.exists { NSWorkspace.shared.open(record.currentURL) }
                    } label: {
                        Text(record.fileName)
                            .scaledFont(size: 13.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .help(record.exists ? "点击打开当前文档编辑" : "当前文件不在工作目录中")
                    Text(record.relativePath)
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    HStack(spacing: 8) {
                        Text("共 \(record.versions.count) 个版本")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                        if let latest = record.latestVersion {
                            Text("最近保存 \(Self.timeFormatter.string(from: latest.timestamp))")
                                .scaledMono(9)
                                .foregroundStyle(Theme.secondary)
                            Text(latest.sizeText)
                                .scaledMono(9)
                                .foregroundStyle(Theme.muted)
                        }
                        if !record.exists {
                            Text("当前文件已移出目录")
                                .scaledMono(9)
                                .foregroundStyle(Theme.amber)
                        }
                    }
                }
                Spacer(minLength: 8)
                if record.exists {
                    Button("打开编辑") {
                        NSWorkspace.shared.open(record.currentURL)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .help("用默认应用（如 Word）打开当前文档，保存后会自动记录新版本")
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([record.currentURL])
                    } label: {
                        Image(systemName: "folder")
                            .scaledFont(size: 11, weight: .medium)
                    }
                    .buttonStyle(GhostButtonStyle())
                    .help("在 Finder 中显示当前文档")
                }
            }
            Divider().overlay(Theme.border)
            VStack(spacing: 7) {
                ForEach(versions) { version in
                    versionRow(record: record, version: version)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(padding: 16)
    }

    private func versionRow(record: WorkDocumentRecord, version: WorkDocumentVersion) -> some View {
        let latestID = record.versions.max { $0.timestamp < $1.timestamp }?.id
        let snapshotURL = version.snapshotURL
        let snapshotExists = FileManager.default.fileExists(atPath: snapshotURL.path)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: "clock")
                .scaledFont(size: 10.5, weight: .medium)
                .foregroundStyle(Theme.accent)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(Self.timeFormatter.string(from: version.timestamp))
                        .scaledMono(9.5)
                        .foregroundStyle(Theme.accent)
                    if version.id == latestID {
                        Text("最新")
                            .scaledMono(8)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.green.opacity(0.14)))
                            .foregroundStyle(Theme.green)
                    }
                    Text(version.sizeText)
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
                Text(version.summary)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 8)
            HStack(spacing: 6) {
                Image(systemName: "line.3.horizontal")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted.opacity(0.8))
                Button("打开") {
                    guard snapshotExists else { return }
                    NSWorkspace.shared.open(snapshotURL)
                }
                .buttonStyle(GhostButtonStyle())
                .disabled(!snapshotExists)
                .help("打开这个时间版本")
                if snapshotExists {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([snapshotURL])
                    } label: {
                        Image(systemName: "folder")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("在 Finder 中显示此版本")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panelAlt.opacity(0.65)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border.opacity(0.6), lineWidth: 1))
        .contentShape(Rectangle())
        .onDrag {
            guard snapshotExists else { return NSItemProvider() }
            return NSItemProvider(contentsOf: snapshotURL) ?? NSItemProvider()
        }
        .help("按住此版本行拖到桌面或其他位置可复制该时间版本；保存后的版本文件已带时间戳")
    }

    private func fileSymbol(_ name: String) -> String {
        switch (name as NSString).pathExtension.lowercased() {
        case "doc", "docx", "docm", "wps", "rtf", "rtfd", "odt", "pages": return "doc.text.fill"
        case "pdf": return "doc.richtext.fill"
        case "xls", "xlsx", "csv", "ppt", "pptx": return "tablecells.fill"
        default: return "doc.plaintext.fill"
        }
    }
}
