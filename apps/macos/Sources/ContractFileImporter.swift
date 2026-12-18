import AppKit
import PDFKit
import UniformTypeIdentifiers

enum ContractFileImporter {
    static var allowedTypes: [UTType] {
        var types: [UTType] = [.pdf, .plainText, .rtf, .text]
        if let docx = UTType(filenameExtension: "docx") { types.append(docx) }
        if let doc = UTType(filenameExtension: "doc") { types.append(doc) }
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        return types
    }

    enum PDFReadResult {
        case success(String)
        case passwordRequired
        case wrongPassword
        case noText
        case unreadable
    }

    /// 解析 PDF；加密 PDF 需提供密码。可区分未提供密码、密码错误与无文字层（扫描件）。
    static func readPDF(_ url: URL, password: String? = nil) -> PDFReadResult {
        guard let document = PDFDocument(url: url) else { return .unreadable }
        if document.isLocked {
            guard let password = password?.trimmingCharacters(in: .whitespacesAndNewlines), !password.isEmpty else {
                return .passwordRequired
            }
            guard document.unlock(withPassword: password) else { return .wrongPassword }
        }
        let text = (0..<document.pageCount)
            .compactMap { document.page(at: $0)?.string }
            .joined(separator: "\n")
        guard let cleaned = cleanup(text) else { return .noText }
        return .success(cleaned)
    }

    static func read(_ url: URL) -> String? {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf":
            if case .success(let text) = readPDF(url) { return text }
            return nil
        case "docx":
            if let text = readDocx(url) { return cleanup(text) }
            return readAttributed(url)
        case "doc", "rtf", "rtfd":
            return readAttributed(url)
        default:
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                return cleanup(text)
            }
            var encoding: String.Encoding = .utf8
            if let text = try? String(contentsOf: url, usedEncoding: &encoding) {
                return cleanup(text)
            }
            return nil
        }
    }

    private static func readAttributed(_ url: URL) -> String? {
        guard let attributed = try? NSAttributedString(
            url: url,
            options: [:],
            documentAttributes: nil
        ) else {
            return nil
        }
        return cleanup(attributed.string)
    }

    private static func readDocx(_ url: URL) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", url.path, "word/document.xml"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }
        guard process.terminationStatus == 0 else { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        guard var xml = String(data: data, encoding: .utf8) else { return nil }

        xml = xml
            .replacingOccurrences(of: "</w:p>", with: "\n")
            .replacingOccurrences(of: "<w:br/>", with: "\n")
            .replacingOccurrences(of: "<w:br />", with: "\n")
            .replacingOccurrences(of: "<w:tab/>", with: "\t")
            .replacingOccurrences(of: "<w:tab />", with: "\t")
        xml = xml.replacingOccurrences(
            of: "<[^>]+>",
            with: "",
            options: .regularExpression
        )
        xml = xml
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
        return cleanup(xml)
    }

    private static func cleanup(_ text: String) -> String? {
        var result = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        result = result.replacingOccurrences(
            of: "[ \\t]+\\n",
            with: "\n",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: "\\n{3,}",
            with: "\n\n",
            options: .regularExpression
        )
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.count >= 30 else { return nil }
        return String(result.prefix(200_000))
    }
}
