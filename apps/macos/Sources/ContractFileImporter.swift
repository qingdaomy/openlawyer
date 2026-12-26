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
        case cancelled
    }

    /// 解析 PDF；加密 PDF 需提供密码。可区分未提供密码、密码错误与无文字层（扫描件）。
    static func readPDF(
        _ url: URL,
        password: String? = nil,
        isCancelled: () -> Bool = { false },
        progress: @escaping (Double, String) -> Void = { _, _ in }
    ) -> PDFReadResult {
        if isCancelled() { return .cancelled }
        progress(0.03, "正在打开 PDF 文档…")
        guard let document = PDFDocument(url: url) else { return .unreadable }
        if document.isLocked {
            progress(0.06, "PDF 已加密，正在验证密码…")
            guard let password = password?.trimmingCharacters(in: .whitespacesAndNewlines), !password.isEmpty else {
                return .passwordRequired
            }
            guard document.unlock(withPassword: password) else { return .wrongPassword }
        }
        var parts: [String] = []
        let pageCount = document.pageCount
        for index in 0..<pageCount {
            if isCancelled() { return .cancelled }
            if index % 2 == 0 {
                let percent = 0.08 + 0.54 * Double(index) / Double(max(1, pageCount))
                progress(percent, "正在读取 PDF 文字层（第 \(index + 1)/\(pageCount) 页，已提取 \(parts.joined().count) 字）…")
            }
            if let text = document.page(at: index)?.string, !text.isEmpty {
                parts.append(text)
            }
        }
        progress(0.65, "PDF 文字层读取完成，正在整理文本…")
        // 用换页符保留 PDF 物理分页坐标，供阅卷 L2 原文切片回溯页码。
        guard let cleaned = cleanup(parts.joined(separator: "\n\u{000C}\n")), isMeaningfulPDFText(cleaned) else { return .noText }
        progress(1.0, "PDF 文字层读取完成")
        return .success(cleaned)
    }

    /// 识别只有水印/页码文字层的扫描件 PDF：重复出现少量相同行时视为没有有效正文，改走 OCR。
    private static func isMeaningfulPDFText(_ text: String) -> Bool {
        let lines = text
            .replacingOccurrences(of: "\u{000C}", with: "")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return false }
        if lines.count < 12 { return text.count >= 10 }
        let unique = Set(lines)
        if unique.count <= 6 && unique.count * 5 < lines.count { return false }
        let counts = Dictionary(grouping: lines, by: { $0 }).mapValues(\.count)
        if let top = counts.values.max(), lines.count >= 20, Double(top) / Double(lines.count) >= 0.7 {
            return false
        }
        return true
    }

    static func read(
        _ url: URL,
        isCancelled: @escaping () -> Bool = { false },
        progress: @escaping (Double, String) -> Void = { _, _ in }
    ) -> String? {
        if isCancelled() { return nil }
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf":
            if case .success(let text) = readPDF(url, isCancelled: isCancelled, progress: progress) { return text }
            return nil
        case "docx":
            progress(0.04, "正在打开 Word 文档…")
            if let text = readDocx(url, isCancelled: isCancelled, progress: progress) { return cleanup(text) }
            if isCancelled() { return nil }
            progress(0.5, "正在切换兼容模式读取 Word 文档…")
            let fallback = readAttributed(url, isCancelled: isCancelled)
            if fallback != nil { progress(0.95, "文档读取完成，正在整理文本…") }
            return fallback
        case "doc", "rtf", "rtfd":
            progress(0.1, "正在读取 Word / RTF 文档…")
            progress(0.35, "正在解析文档正文内容…")
            let text = readAttributed(url, isCancelled: isCancelled)
            if text != nil {
                progress(0.9, "文档读取完成，正在整理文本…")
                progress(1.0, "文档读取完成")
            }
            return text
        default:
            progress(0.15, "正在读取文本文件…")
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                progress(1.0, "文本读取完成")
                return cleanup(text)
            }
            var encoding: String.Encoding = .utf8
            if let text = try? String(contentsOf: url, usedEncoding: &encoding) {
                progress(1.0, "文本读取完成")
                return cleanup(text)
            }
            return nil
        }
    }

    private static func readAttributed(_ url: URL, isCancelled: () -> Bool = { false }) -> String? {
        if isCancelled() { return nil }
        guard let attributed = try? NSAttributedString(
            url: url,
            options: [:],
            documentAttributes: nil
        ) else {
            return nil
        }
        if isCancelled() { return nil }
        return cleanup(attributed.string)
    }

    private final class DocxXMLParser: NSObject, XMLParserDelegate {
        let isCancelled: () -> Bool
        let progress: (Double, String) -> Void
        private(set) var output = ""
        private var inText = false
        private var paragraphCount = 0

        init(isCancelled: @escaping () -> Bool, progress: @escaping (Double, String) -> Void) {
            self.isCancelled = isCancelled
            self.progress = progress
        }

        private func local(_ name: String) -> String {
            if let colon = name.lastIndex(of: ":") {
                return String(name[name.index(after: colon)...])
            }
            return name
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            if isCancelled() {
                parser.abortParsing()
                return
            }
            switch local(elementName) {
            case "t":
                inText = true
            case "tab":
                output += "\t"
            case "br", "cr":
                output += "\n"
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inText { output += string }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            switch local(elementName) {
            case "t":
                inText = false
            case "p":
                paragraphCount += 1
                if !output.hasSuffix("\n") { output += "\n" }
                if paragraphCount % 200 == 0 {
                    let fraction = min(0.92, 0.45 + Double(paragraphCount) * 0.0003)
                    progress(fraction, "正在解析 Word 段落（已解析 \(paragraphCount) 段，已提取 \(output.count) 字）…")
                }
            default:
                break
            }
        }
    }

    private static func readDocx(
        _ url: URL,
        isCancelled: @escaping () -> Bool = { false },
        progress: @escaping (Double, String) -> Void = { _, _ in }
    ) -> String? {
        if isCancelled() { return nil }
        progress(0.08, "正在解压 Word 文档内容…")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", url.path, "word/document.xml"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return nil
        }
        // 先排空管道再 waitUntilExit；否则大 Word（document.xml 超过管道缓冲区）会死锁卡住。
        progress(0.22, "正在读取 Word 文档压缩内容…")
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, !isCancelled() else { return nil }
        progress(0.42, "正在解析 Word 文档文字（document.xml）…")
        let parser = XMLParser(data: data)
        let delegate = DocxXMLParser(isCancelled: isCancelled, progress: progress)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        let ok = parser.parse()
        if isCancelled() { return nil }
        if !ok, delegate.output.isEmpty { return nil }
        progress(0.98, "Word 段落解析完成，正在整理文本（共 \(delegate.output.count) 字）…")
        return delegate.output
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
