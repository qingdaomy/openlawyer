import Foundation
import CryptoKit
import OpenLawyerCore

// MARK: - 交付清单（SHA-256）

enum EvidenceDeliveryManifest {
    struct Entry: Codable, Hashable, Identifiable {
        var id: String = UUID().uuidString
        var type: String
        var fileName: String
        var path: String
        var sha256: String
        var bytes: Int
        var version: Int
        var caseType: String
        var createdAt: Date = Date()
    }

    static var manifestURL: URL {
        WorkDocumentsFolder.prepare()
        return WorkDocumentsFolder.exports.appendingPathComponent("delivery_manifest.json")
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func existing() -> [Entry] {
        guard let data = try? Data(contentsOf: manifestURL),
              let list = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return list
    }

    @discardableResult
    static func append(type: String, fileName: String, url: URL, caseType: String, version: Int = 1) -> Entry? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        var list = existing()
        let entry = Entry(
            type: type,
            fileName: fileName,
            path: url.path,
            sha256: sha256(data),
            bytes: data.count,
            version: version,
            caseType: caseType
        )
        // 同名同内容不重复追加
        if let idx = list.firstIndex(where: { $0.fileName == fileName && $0.sha256 == entry.sha256 }) {
            list[idx] = entry
        } else {
            list.append(entry)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let encoded = try? encoder.encode(list) {
            try? encoded.write(to: manifestURL, options: .atomic)
        }
        return entry
    }

    static func nextVersion(fileName: String) -> Int {
        let existingVersions = existing().filter { $0.fileName == fileName }.map(\.version)
        return (existingVersions.max() ?? 0) + 1
    }
}

// MARK: - 完整交付矩阵：案件提纲 Word + 台账 Excel + 法源快照 + SHA-256 清单

enum EvidenceDeliveryMatrix {
    struct ExportResult {
        var urls: [URL]
        var message: String
    }

    static func export(record: EvidenceReviewRecord, ledger: EvidenceLedger) -> ExportResult? {
        WorkDocumentsFolder.prepare()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = formatter.string(from: Date())
        let dir = WorkDocumentsFolder.exports
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var urls: [URL] = []
        var parts: [String] = []

        // 1) 证据总台账 Excel
        if let xlsxURL = EvidenceLedgerExporter.export(record: record, ledger: ledger, to: dir) {
            EvidenceDeliveryManifest.append(type: "xlsx", fileName: xlsxURL.lastPathComponent, url: xlsxURL, caseType: record.caseTypeTitle)
            urls.append(xlsxURL)
            parts.append("Excel 总台账")
        }

        let snapshot = record.legalSnapshot ?? LegalSourceVerifier.snapshot(for: record.result)
        let checklist = record.volumeDistillation?.checklistAudit
        // 2) 案件提纲 Word（黄色底纹标冲突/缺口/待核实；V2+ 差异置顶）
        let briefTitle = "案件提纲"
        if let docx = CaseBriefDOCXBuilder.build(
            title: briefTitle,
            caseTypeTitle: record.caseTypeTitle,
            ledger: ledger,
            legalSnapshot: snapshot,
            checklist: checklist
        ) {
            let url = dir.appendingPathComponent("案件提纲-\(record.caseTypeTitle)-\(stamp).docx")
            if (try? docx.write(to: url, options: .atomic)) != nil {
                EvidenceDeliveryManifest.append(type: "docx", fileName: url.lastPathComponent, url: url, caseType: record.caseTypeTitle)
                urls.append(url)
                parts.append("案件提纲 Word")
            }
        }

        // 3) 法源与案例快照
        let lawsURL = dir.appendingPathComponent("verified_laws.json")
        let casesURL = dir.appendingPathComponent("verified_cases.json")
        if let data = snapshot.lawsJSON().data(using: .utf8) {
            try? data.write(to: lawsURL, options: .atomic)
            EvidenceDeliveryManifest.append(type: "json", fileName: lawsURL.lastPathComponent, url: lawsURL, caseType: record.caseTypeTitle)
            urls.append(lawsURL)
        }
        if let data = snapshot.casesJSON().data(using: .utf8) {
            try? data.write(to: casesURL, options: .atomic)
            EvidenceDeliveryManifest.append(type: "json", fileName: casesURL.lastPathComponent, url: casesURL, caseType: record.caseTypeTitle)
            urls.append(casesURL)
        }
        parts.append("法源快照")

        // 3.5) 交付质量强校验 + 证据补正指引 + 大白话手册 + 红军挑刺复核
        let quality = EvidenceDeliveryValidator.validate(ledger: ledger, legalSnapshot: snapshot)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(quality) {
            let url = dir.appendingPathComponent("delivery_validation.json")
            try? data.write(to: url, options: .atomic)
            EvidenceDeliveryManifest.append(type: "json", fileName: url.lastPathComponent, url: url, caseType: record.caseTypeTitle)
            urls.append(url)
            parts.append(quality.passed ? "质量校验通过" : "质量校验未通过")
        }

        func writeGuide(title: String, stem: String, body: String, word: Bool = true) {
            let mdURL = dir.appendingPathComponent("\(stem)-\(stamp).md")
            try? body.write(to: mdURL, atomically: true, encoding: .utf8)
            EvidenceDeliveryManifest.append(type: "md", fileName: mdURL.lastPathComponent, url: mdURL, caseType: record.caseTypeTitle)
            urls.append(mdURL)
            if word {
                let docxURL = dir.appendingPathComponent("\(stem)-\(stamp).docx")
                if MarkdownDocumentExporter.writeWord(title: title, body: body, to: docxURL) {
                    EvidenceDeliveryManifest.append(type: "docx", fileName: docxURL.lastPathComponent, url: docxURL, caseType: record.caseTypeTitle)
                    urls.append(docxURL)
                }
            }
            parts.append(stem)
        }
        writeGuide(title: "证据补正实操指引", stem: "证据补正实操指引", body: EvidenceAuxiliaryGuidesBuilder.supplementGuide(caseTypeTitle: record.caseTypeTitle, ledger: ledger))
        writeGuide(title: "大白话案情解读与庭审应对手册", stem: "大白话案情解读与庭审应对手册", body: EvidenceAuxiliaryGuidesBuilder.plainHandbook(caseTypeTitle: record.caseTypeTitle, ledger: ledger, l1Summaries: record.volumeDistillation?.l1Summaries ?? []))
        let redTeamBody = EvidenceRedTeamReviewBuilder.build(
            caseTypeTitle: record.caseTypeTitle,
            ledger: ledger,
            report: record.result,
            legalSnapshot: snapshot,
            checklist: checklist
        )
        let existingReviews = EvidenceDeliveryManifest.existing().filter { $0.type == "red_team_review" }.count
        let reviewVersion = existingReviews + 1
        let reviewName = "red_team_review_V\(reviewVersion).md"
        let reviewURL = dir.appendingPathComponent(reviewName)
        try? redTeamBody.write(to: reviewURL, atomically: true, encoding: .utf8)
        EvidenceDeliveryManifest.append(type: "red_team_review", fileName: reviewName, url: reviewURL, caseType: record.caseTypeTitle, version: reviewVersion)
        urls.append(reviewURL)
        parts.append("红军挑刺复核 \(reviewName)")

        // 4) .lawmap 加密映射信息
        if let vault = record.privacyVaultFile, !vault.isEmpty {
            let url = EvidenceLawMapStore.rootURL.appendingPathComponent(vault)
            if FileManager.default.fileExists(atPath: url.path) {
                EvidenceDeliveryManifest.append(type: "lawmap", fileName: vault, url: url, caseType: record.caseTypeTitle)
                urls.append(url)
                parts.append(".lawmap 加密映射")
            }
        }

        // 5) 交付清单
        if FileManager.default.fileExists(atPath: EvidenceDeliveryManifest.manifestURL.path) {
            urls.append(EvidenceDeliveryManifest.manifestURL)
            parts.append("SHA-256 交付清单")
        }
        WorkDocumentHistoryStore.shared.scanNow()
        guard !urls.isEmpty else { return nil }
        return ExportResult(urls: urls, message: "已导出完整交付矩阵：\(parts.joined(separator: "、"))")
    }
}

// MARK: - OpenXML 原位修补（只改目标单元格/段落，保留律师手改格式）

enum OOXMLInPlacePatcher {
    enum PatchError: Error, LocalizedError {
        case unzipFailed
        case targetNotFound
        case zipFailed
        var errorDescription: String? {
            switch self {
            case .unzipFailed: return "无法解压 OpenXML 文件"
            case .targetNotFound: return "未找到目标单元格/段落"
            case .zipFailed: return "重新打包 OpenXML 失败"
            }
        }
    }

    /// 生成 `原文件名_Vn.后缀` 的新版本，不覆盖律师手改稿。
    private static func versionedURL(for url: URL) -> URL {
        let dir = url.deletingLastPathComponent()
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent
        var n = 2
        var candidate = dir.appendingPathComponent("\(base)_V\(n).\(ext)")
        while FileManager.default.fileExists(atPath: candidate.path) {
            n += 1
            candidate = dir.appendingPathComponent("\(base)_V\(n).\(ext)")
        }
        return candidate
    }

    private static func run(_ executable: String, _ args: [String], cwd: URL? = nil) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = args
        process.currentDirectoryURL = cwd
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do { try process.run(); process.waitUntilExit(); return process.terminationStatus == 0 } catch { return false }
    }

    private static func unpack(_ fileURL: URL, to dir: URL) throws {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard run("/usr/bin/unzip", ["-q", fileURL.path, "-d", dir.path]) else { throw PatchError.unzipFailed }
    }

    private static func pack(_ dir: URL, to output: URL) throws {
        try? FileManager.default.removeItem(at: output)
        let items = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        guard !items.isEmpty else { throw PatchError.zipFailed }
        guard run("/usr/bin/zip", ["-q", "-r", "-X", output.path] + items, cwd: dir) else { throw PatchError.zipFailed }
    }

    private static func escapeXML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// 原位修补 Excel 指定工作表单元格（如 B3），保留样式、列宽、批注、其他工作表不变，输出新版本。
    static func patchXLSXCell(fileURL: URL, sheetIndex: Int = 1, cellRef: String, newText: String) throws -> URL {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("openlawyer-patch-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        try unpack(fileURL, to: temp)
        let sheetURL = temp.appendingPathComponent("xl/worksheets/sheet\(sheetIndex).xml")
        guard var xml = try? String(contentsOf: sheetURL, encoding: .utf8) else { throw PatchError.targetNotFound }
        let escaped = escapeXML(newText)
        let pattern = "<c r=\"\(cellRef)\"([^>]*)>([\\s\\S]*?)</c>"
        let regex = try NSRegularExpression(pattern: pattern, options: [])
        let ns = xml as NSString
        guard let match = regex.firstMatch(in: xml, range: NSRange(location: 0, length: ns.length)) else { throw PatchError.targetNotFound }
        let attrs = ns.substring(with: match.range(at: 1))
        var inner = ns.substring(with: match.range(at: 2))
        if inner.contains("<t") {
            inner = inner.replacingOccurrences(of: "<t[^>]*>[\\s\\S]*?</t>", with: "<t xml:space=\"preserve\">\(escaped)</t>", options: .regularExpression)
        } else {
            inner = "<is><t xml:space=\"preserve\">\(escaped)</t></is>"
        }
        let replacement = "<c r=\"\(cellRef)\"\(attrs)>\(inner)</c>"
        xml = ns.replacingCharacters(in: match.range, with: replacement)
        try xml.write(to: sheetURL, atomically: true, encoding: .utf8)
        let output = versionedURL(for: fileURL)
        try pack(temp, to: output)
        return output
    }

    /// 原位修补 Word 中匹配段落文字，保留段落/字符格式与其他段落图片/批注/页眉页脚不变，输出新版本。
    static func patchDOCXParagraph(fileURL: URL, oldText: String, newText: String) throws -> URL {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("openlawyer-patch-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        try unpack(fileURL, to: temp)
        let docURL = temp.appendingPathComponent("word/document.xml")
        guard var xml = try? String(contentsOf: docURL, encoding: .utf8) else { throw PatchError.targetNotFound }
        let escapedOld = escapeXML(oldText)
        let escapedNew = escapeXML(newText)
        // 在段落中定位包含 oldText 的 <w:t> 并替换，保留 rPr/pPr
        guard let range = xml.range(of: escapedOld) else { throw PatchError.targetNotFound }
        xml.replaceSubrange(range, with: escapedNew)
        try xml.write(to: docURL, atomically: true, encoding: .utf8)
        let output = versionedURL(for: fileURL)
        try pack(temp, to: output)
        return output
    }
}
