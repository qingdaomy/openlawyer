import AppKit
import Foundation
import OpenLawyerCore

/// 把 Markdown 格式的对话/分析结果导出为排版规范的 PDF 与 Word 文档。
enum MarkdownDocumentExporter {
    static func looksLikeMarkdown(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("\n#") || trimmed.hasPrefix("#") { return true }
        if trimmed.contains("\n- ") || trimmed.contains("\n* ") || trimmed.contains("\n1. ") { return true }
        if trimmed.contains("|") && trimmed.contains("\n|") { return true }
        if trimmed.contains("**") || trimmed.contains("\n###") || trimmed.contains("\n##") { return true }
        return false
    }

    static func exportPDF(title: String, body: String, lawyerName: String = "", firmName: String = "") -> URL? {
        let safeName = safeFileName(title)
        let url = desktopDirectory.appendingPathComponent("\(safeName)-\(Int(Date().timeIntervalSince1970)).pdf")
        return renderPDF(title: title, body: body, lawyerName: lawyerName, firmName: firmName, to: url) ? url : nil
    }

    /// 写入指定位置（用于把 PDF 交付物直接保存进工作目录并纳入版本历史）。
    @discardableResult
    static func writePDF(title: String, body: String, lawyerName: String = "", firmName: String = "", to url: URL) -> Bool {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return renderPDF(title: title, body: body, lawyerName: lawyerName, firmName: firmName, to: url)
    }

    /// 写入可编辑的 Word 文档到指定位置（律师可用 Word 打开修改，保存后工作目录会自动记录新版本）。
    /// redRanges 用于把律师修改过的文字在 Word 中标记为醒目的红色。
    @discardableResult
    static func writeWord(
        title: String,
        body: String,
        lawyerName: String = "",
        firmName: String = "",
        to url: URL,
        redRanges: [NSRange] = []
    ) -> Bool {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let docx = WordDocumentComposer.buildDOCX(
            title: title,
            body: body,
            lawyerName: lawyerName,
            firmName: firmName,
            redRanges: redRanges
        ),
           (try? docx.write(to: url)) != nil {
            return true
        }
        return false
    }

    /// 供移动端 Hub 调用：在内存/临时文件中生成 PDF 数据，不落桌面。
    static func pdfData(title: String, body: String, lawyerName: String = "", firmName: String = "") -> Data? {
        guard Thread.isMainThread else { return nil }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("openlawyer-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        guard renderPDF(title: title, body: body, lawyerName: lawyerName, firmName: firmName, to: url) else { return nil }
        return try? Data(contentsOf: url)
    }

    private static func renderPDF(title: String, body: String, lawyerName: String, firmName: String, to url: URL) -> Bool {
        guard Thread.isMainThread else { return false }
        let html = buildHTML(title: title, body: body, lawyerName: lawyerName, firmName: firmName)
        guard let data = html.data(using: .utf8),
              let attributed = try? NSAttributedString(
                html: data,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ],
                documentAttributes: nil
              ) else {
            return false
        }
        let pageWidth: CGFloat = 595
        let pageHeight: CGFloat = 842
        let margin: CGFloat = 46
        let contentWidth = pageWidth - margin * 2

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: contentWidth, height: 300))
        textView.isEditable = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 0, height: 0)
        textView.textContainer?.lineFragmentPadding = 0
        textView.textStorage?.setAttributedString(attributed)
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)
        let used = textView.layoutManager?.usedRect(for: textView.textContainer!) ?? .zero
        let totalHeight = max(used.height + 24, pageHeight - margin * 2)
        textView.setFrameSize(NSSize(width: contentWidth, height: totalHeight))

        let printInfo = NSPrintInfo()
        printInfo.paperSize = NSSize(width: pageWidth, height: pageHeight)
        printInfo.topMargin = margin
        printInfo.bottomMargin = margin
        printInfo.leftMargin = margin
        printInfo.rightMargin = margin
        printInfo.horizontalPagination = .fit
        printInfo.verticalPagination = .automatic
        printInfo.isHorizontallyCentered = false
        printInfo.isVerticallyCentered = false
        printInfo.jobDisposition = .save
        printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = url
        let operation = NSPrintOperation(view: textView, printInfo: printInfo)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.run()
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func exportWord(
        title: String,
        body: String,
        lawyerName: String = "",
        firmName: String = "",
        redRanges: [NSRange] = []
    ) -> URL? {
        WorkDocumentsFolder.prepare()
        let safeName = safeFileName(title)
        let stamp = Int(Date().timeIntervalSince1970)
        let dir = WorkDocumentsFolder.exports
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let docx = WordDocumentComposer.buildDOCX(
            title: title,
            body: body,
            lawyerName: lawyerName,
            firmName: firmName,
            redRanges: redRanges
        ) {
            let url = dir.appendingPathComponent("\(safeName)-\(stamp).docx")
            if (try? docx.write(to: url)) != nil {
                WorkDocumentHistoryStore.shared.scanNow()
                return url
            }
        }
        // 兜底：保存 Word 可直接打开的 HTML 文档，样式保持同一套字体字号规范。
        let html = buildHTML(title: title, body: body, lawyerName: lawyerName, firmName: firmName)
        let fallback = dir.appendingPathComponent("\(safeName)-\(stamp).doc")
        if (try? html.data(using: .utf8)?.write(to: fallback)) != nil {
            WorkDocumentHistoryStore.shared.scanNow()
            return fallback
        }
        return nil
    }

    private static var desktopDirectory: URL {
        WorkDocumentsFolder.prepare()
        let dir = WorkDocumentsFolder.exports
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func safeFileName(_ title: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "对话记录" : trimmed
        return base
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .prefix(40)
            .description
    }

    private static func escapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func inlineHTML(_ text: String) -> String {
        var result = escapeHTML(text)
        result = result.replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "<strong>$1</strong>", options: .regularExpression)
        result = result.replacingOccurrences(of: "`([^`]+)`", with: "<code>$1</code>", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\[([^\\]]+)\\]\\(([^\\)]+)\\)", with: "$1（$2）", options: .regularExpression)
        return result
    }

    private static func markdownToHTML(_ markdown: String) -> String {
        let blocks = LegalMarkdownParser.parse(markdown)
        var html: [String] = []
        for block in blocks {
            switch block {
            case .heading(let level, let text):
                let tag = min(max(level, 1), 4)
                html.append("<h\(tag)>\(inlineHTML(text))</h\(tag)>")
            case .paragraph(let text):
                html.append("<p>\(inlineHTML(text))</p>")
            case .list(let items):
                let isOrdered = items.contains { $0.marker != "•" && !$0.marker.isEmpty }
                html.append(isOrdered ? "<ol>" : "<ul>")
                for item in items {
                    let prefix = isOrdered && item.marker != "•" ? "\(escapeHTML(item.marker)) " : ""
                    html.append("<li>\(prefix)\(inlineHTML(item.text))</li>")
                }
                html.append(isOrdered ? "</ol>" : "</ul>")
            case .quote(let text):
                html.append("<blockquote>\(inlineHTML(text))</blockquote>")
            case .code(let code):
                html.append("<pre><code>\(escapeHTML(code))</code></pre>")
            case .table(let rows):
                guard !rows.isEmpty else { continue }
                html.append("<table>")
                for (rowIndex, row) in rows.enumerated() {
                    html.append("<tr>")
                    for cell in row {
                        let tag = rowIndex == 0 ? "th" : "td"
                        html.append("<\(tag)>\(inlineHTML(cell))</\(tag)>")
                    }
                    html.append("</tr>")
                }
                html.append("</table>")
            case .divider:
                html.append("<hr/>")
            }
        }
        return html.joined(separator: "\n")
    }

    /// 把阅卷结果 Markdown 转成 Word 风格的富文本，用于应用内直接编辑。
    static func styledDocument(markdown: String) -> NSAttributedString? {
        guard Thread.isMainThread else { return nil }
        let bodyHTML: String
        let plain = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        if looksLikeMarkdown(markdown) {
            bodyHTML = markdownToHTML(markdown)
        } else {
            let paragraphs = plain
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .components(separatedBy: "\n")
            bodyHTML = paragraphs.map { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return trimmed.isEmpty ? "<p>&nbsp;</p>" : "<p>\(inlineHTML(trimmed))</p>"
            }.joined(separator: "\n")
        }
        let html = """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8"/>
        <style>
        body { font-family: "Songti SC", "STSong", SimSun, serif; font-size: 12pt; line-height: 1.75; color: #111111; margin: 0; }
        h1 { font-family: "Songti SC", "STSong", SimSun, serif; font-size: 17pt; font-weight: 700; color: #111111; margin: 10pt 0 8pt 0; text-align: left; }
        h2 { font-family: "Songti SC", "STSong", SimSun, serif; font-size: 15pt; font-weight: 700; color: #111111; margin: 10pt 0 6pt 0; }
        h3, h4 { font-family: "Songti SC", "STSong", SimSun, serif; font-size: 13.5pt; font-weight: 700; color: #111111; margin: 8pt 0 4pt 0; }
        p { font-family: "Songti SC", "STSong", SimSun, serif; font-size: 12pt; margin: 0 0 8pt 0; text-align: justify; line-height: 1.75; }
        ul, ol { margin: 4pt 0 8pt 0; padding-left: 24pt; font-family: "Songti SC", "STSong", SimSun, serif; font-size: 12pt; }
        li { font-family: "Songti SC", "STSong", SimSun, serif; font-size: 12pt; margin-bottom: 4pt; line-height: 1.7; }
        strong { font-weight: 700; color: #111111; }
        blockquote { font-family: "Songti SC", "STSong", SimSun, serif; font-size: 12pt; margin: 6pt 0; padding: 4pt 10pt; border-left: 2pt solid #999999; color: #333333; }
        table { border-collapse: collapse; width: 100%; margin: 8pt 0 10pt 0; font-family: "Songti SC", "STSong", SimSun, serif; font-size: 11pt; }
        th, td { font-family: "Songti SC", "STSong", SimSun, serif; border: 0.6pt solid #999999; padding: 5pt 6pt; vertical-align: top; text-align: left; line-height: 1.5; font-size: 11pt; }
        th { background: #F2F2F2; font-weight: 700; }
        code, pre { font-family: "Songti SC", "STSong", SimSun, serif; font-size: 11pt; background: #F5F5F5; }
        pre { padding: 6pt; white-space: pre-wrap; }
        hr { border: none; border-top: 1pt solid #CCCCCC; margin: 10pt 0; }
        </style>
        </head>
        <body>
        \(bodyHTML)
        </body>
        </html>
        """
        guard let data = html.data(using: .utf8) else { return nil }
        return try? NSAttributedString(
            html: data,
            options: [
                .documentType: NSAttributedString.DocumentType.html,
                .characterEncoding: String.Encoding.utf8.rawValue
            ],
            documentAttributes: nil
        )
    }

    private static func buildHTML(title: String, body: String, lawyerName: String, firmName: String) -> String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "分析文档" : title
        let bodyHTML: String
        if looksLikeMarkdown(body) {
            bodyHTML = markdownToHTML(body)
        } else {
            let paragraphs = body
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
            bodyHTML = paragraphs.map { line in
                line.isEmpty ? "" : "<p>\(inlineHTML(line))</p>"
            }.joined(separator: "\n")
        }
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "zh_CN")
        dateFormatter.dateFormat = "yyyy年M月d日"
        let metaParts = [
            lawyerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : "律师：\(lawyerName)",
            firmName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : "律所：\(firmName)",
            "导出日期：\(dateFormatter.string(from: Date()))"
        ].compactMap { $0 }
        let metaHTML = metaParts.isEmpty ? "" : "<div class='meta'>\(escapeHTML(metaParts.joined(separator: " · ")))</div>"
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8"/>
        <style>
        body { font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; line-height: 1.65; color: #000000; margin: 0; }
        h1 { font-family: SimSun, "Songti SC", "宋体", serif; font-size: 22pt; font-weight: 700; text-align: center; color: #000000; margin: 0 0 12pt 0; }
        h2, h3, h4 { font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; font-weight: 700; color: #000000; margin: 10pt 0 4pt 0; text-indent: 2em; }
        p { font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; margin: 0 0 3pt 0; text-align: justify; text-indent: 2em; }
        ul, ol { margin: 2pt 0 6pt 0; padding-left: 34pt; font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; }
        li { font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; margin-bottom: 2pt; text-align: justify; text-indent: 2em; }
        strong { font-weight: 700; color: #000000; }
        blockquote { font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; margin: 6pt 0; padding: 4pt 8pt; border-left: 2pt solid #888888; color: #000000; text-indent: 2em; }
        table { border-collapse: collapse; width: 100%; margin: 6pt 0 10pt 0; font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; }
        th, td { font-family: SimSun, "Songti SC", "宋体", serif; border: 0.7pt solid #808080; padding: 5pt 6pt; vertical-align: top; text-align: left; line-height: 1.45; font-size: 16pt; }
        th { background: #F2F2F2; font-weight: 700; color: #000000; }
        code, pre { font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; background: #F5F5F5; }
        pre { padding: 6pt; white-space: pre-wrap; }
        hr { border: none; border-top: 1pt solid #CCCCCC; margin: 10pt 0; }
        .meta { font-family: SimSun, "Songti SC", "宋体", serif; font-size: 16pt; color: #000000; text-align: center; margin: 0 0 12pt 0; }
        </style>
        </head>
        <body>
        <h1>\(escapeHTML(cleanTitle))</h1>
        \(metaHTML)
        \(bodyHTML)
        </body>
        </html>
        """
    }
}

/// 生成符合统一公文格式的 Word 文档：
/// 标题居中 2 号（22pt）宋体；正文 3 号（16pt）宋体；正文段落首行缩进 2 字符。
private enum WordDocumentComposer {
    private static let bodySize = 32       // 半磅，16pt = 3 号
    private static let titleSize = 44      // 半磅，22pt = 2 号
    private static let firstLineTwips = 640 // 16pt × 2 字符 × 20 twips/pt
    private static let fontAttributes = "w:ascii=\"SimSun\" w:hAnsi=\"SimSun\" w:eastAsia=\"宋体\" w:cs=\"SimSun\""

    static func buildDOCX(
        title: String,
        body: String,
        lawyerName: String,
        firmName: String,
        redRanges: [NSRange] = []
    ) -> Data? {
        let documentXML = buildDocumentXML(title: title, body: body, lawyerName: lawyerName, firmName: firmName, redRanges: redRanges)
        let files: [(String, String)] = [
            ("[Content_Types].xml", contentTypesXML),
            ("_rels/.rels", rootRelsXML),
            ("word/document.xml", documentXML),
            ("word/styles.xml", stylesXML),
            ("word/_rels/document.xml.rels", emptyRelsXML),
            ("docProps/core.xml", coreXML(title: title)),
            ("docProps/app.xml", appXML)
        ]
        let manager = FileManager.default
        let temp = manager.temporaryDirectory.appendingPathComponent("openlawyer-word-\(UUID().uuidString)", isDirectory: true)
        let output = temp.appendingPathComponent("document.docx")
        do {
            try manager.createDirectory(at: temp, withIntermediateDirectories: true)
            for (path, content) in files {
                let fileURL = temp.appendingPathComponent(path)
                try manager.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try content.data(using: .utf8)?.write(to: fileURL)
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            process.currentDirectoryURL = temp
            process.arguments = ["-q", "-r", "-X", output.path,
                                 "[Content_Types].xml", "_rels", "word", "docProps"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                try? manager.removeItem(at: temp)
                return nil
            }
            let data = try Data(contentsOf: output)
            try? manager.removeItem(at: temp)
            return data
        } catch {
            try? manager.removeItem(at: temp)
            return nil
        }
    }

    private static func buildDocumentXML(
        title: String,
        body: String,
        lawyerName: String,
        firmName: String,
        redRanges: [NSRange] = []
    ) -> String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "分析文档" : title.trimmingCharacters(in: .whitespacesAndNewlines)
        var bodyXML = titleParagraph(cleanTitle)

        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "zh_CN")
        dateFormatter.dateFormat = "yyyy年M月d日"
        let metaParts = [
            lawyerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : "律师：\(lawyerName)",
            firmName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : "律所：\(firmName)",
            "导出日期：\(dateFormatter.string(from: Date()))"
        ].compactMap { $0 }
        if !metaParts.isEmpty {
            bodyXML += paragraphXML(
                runs: inlineRuns(metaParts.joined(separator: " · ")),
                centered: true,
                firstLineIndent: false,
                size: bodySize
            )
        }

        var skippedDuplicateTitle = false
        if !redRanges.isEmpty {
            let normalized = body
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
            let lines = normalized.components(separatedBy: "\n")
            var offset = 0
            for (lineIndex, raw) in lines.enumerated() {
                let lineLength = (raw as NSString).length
                if !raw.trimmingCharacters(in: .whitespaces).isEmpty {
                    let runs = highlightedRuns(line: raw, lineStart: offset, redRanges: redRanges)
                    bodyXML += paragraphXML(runs: runs, size: bodySize)
                }
                offset += lineLength + (lineIndex < lines.count - 1 ? 1 : 0)
            }
            let section = """
            <w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1800" w:bottom="1440" w:left="1800" w:header="851" w:footer="992" w:gutter="0"/></w:sectPr>
            """
            return """
            <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
            <w:body>\(bodyXML)\(section)</w:body>
            </w:document>
            """
        }
        if MarkdownDocumentExporter.looksLikeMarkdown(body) {
            let blocks = LegalMarkdownParser.parse(body)
            for block in blocks {
                switch block {
                case .heading(_, let text):
                    if !skippedDuplicateTitle, text.trimmingCharacters(in: .whitespacesAndNewlines) == cleanTitle {
                        skippedDuplicateTitle = true
                        continue
                    }
                    skippedDuplicateTitle = true
                    bodyXML += paragraphXML(runs: inlineRuns(text, boldAll: true), size: bodySize)
                case .paragraph(let text):
                    skippedDuplicateTitle = true
                    bodyXML += paragraphXML(runs: inlineRuns(text), size: bodySize)
                case .list(let items):
                    skippedDuplicateTitle = true
                    for item in items {
                        let prefix = item.marker.trimmingCharacters(in: .whitespaces).isEmpty || item.marker == "•" ? "• " : "\(item.marker) "
                        bodyXML += paragraphXML(runs: inlineRuns(prefix + item.text), size: bodySize)
                    }
                case .quote(let text):
                    skippedDuplicateTitle = true
                    bodyXML += paragraphXML(runs: inlineRuns(text), size: bodySize)
                case .code(let code):
                    skippedDuplicateTitle = true
                    for line in code.components(separatedBy: .newlines) where !line.trimmingCharacters(in: .whitespaces).isEmpty {
                        bodyXML += paragraphXML(runs: inlineRuns(line), size: bodySize)
                    }
                case .table(let rows):
                    skippedDuplicateTitle = true
                    if let table = tableXML(rows: rows) { bodyXML += table }
                case .divider:
                    continue
                }
            }
        } else {
            let lines = body
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .components(separatedBy: "\n")
            for raw in lines {
                let line = raw.trimmingCharacters(in: .whitespaces)
                guard !line.isEmpty else { continue }
                if !skippedDuplicateTitle, line == cleanTitle {
                    skippedDuplicateTitle = true
                    continue
                }
                skippedDuplicateTitle = true
                bodyXML += paragraphXML(runs: inlineRuns(line), size: bodySize)
            }
        }

        let section = """
        <w:sectPr><w:pgSz w:w="11906" w:h="16838"/><w:pgMar w:top="1440" w:right="1800" w:bottom="1440" w:left="1800" w:header="851" w:footer="992" w:gutter="0"/></w:sectPr>
        """
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <w:body>\(bodyXML)\(section)</w:body>
        </w:document>
        """
    }

    private static func titleParagraph(_ text: String) -> String {
        let pPr = """
        <w:pPr><w:jc w:val="center"/><w:spacing w:before="0" w:after="200" w:line="320" w:lineRule="auto"/><w:rPr><w:rFonts \(fontAttributes)/><w:b/><w:sz w:val="\(titleSize)"/><w:szCs w:val="\(titleSize)"/></w:rPr></w:pPr>
        """
        return "<w:p>\(pPr)\(runXML(text, bold: true, size: titleSize))</w:p>"
    }

    private static func paragraphXML(
        runs: String,
        centered: Bool = false,
        firstLineIndent: Bool = true,
        size: Int = bodySize
    ) -> String {
        let jc = centered ? "<w:jc w:val=\"center\"/>" : ""
        let indent = (firstLineIndent && !centered)
            ? "<w:ind w:firstLineChars=\"200\" w:firstLine=\"\(firstLineTwips)\"/>"
            : ""
        let pPr = """
        <w:pPr>\(jc)\(indent)<w:spacing w:before="0" w:after="0" w:line="360" w:lineRule="auto"/><w:rPr><w:rFonts \(fontAttributes)/><w:sz w:val="\(size)"/><w:szCs w:val="\(size)"/></w:rPr></w:pPr>
        """
        return "<w:p>\(pPr)\(runs)</w:p>"
    }

    private static func runXML(_ text: String, bold: Bool = false, size: Int = bodySize, colorHex: String? = nil) -> String {
        let escaped = xmlEscape(text)
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        let boldXML = bold ? "<w:b/>" : ""
        let colorXML = colorHex.map { "<w:color w:val=\"\($0)\"/>" } ?? ""
        let rPr = "<w:rPr><w:rFonts \(fontAttributes)/>\(boldXML)\(colorXML)<w:sz w:val=\"\(size)\"/><w:szCs w:val=\"\(size)\"/></w:rPr>"
        return "<w:r>\(rPr)<w:t xml:space=\"preserve\">\(escaped)</w:t></w:r>"
    }

    /// 把一行文本按红色修改范围切分成多个 Word run，改动处用红色加粗醒目提示。
    private static func highlightedRuns(line: String, lineStart: Int, redRanges: [NSRange]) -> String {
        let nsLine = line as NSString
        let lineLength = nsLine.length
        guard lineLength > 0 else { return runXML(" ") }
        var localRanges: [(Int, Int)] = []
        for range in redRanges {
            let rangeStart = range.location
            let rangeEnd = range.location + range.length
            let lineEnd = lineStart + lineLength
            let start = max(rangeStart, lineStart)
            let end = min(rangeEnd, lineEnd)
            if end > start {
                localRanges.append((start - lineStart, end - start))
            }
        }
        localRanges.sort { $0.0 < $1.0 }
        guard !localRanges.isEmpty else { return runXML(line) }

        var runs: [String] = []
        var cursor = 0
        for (start, length) in localRanges {
            let end = min(lineLength, start + length)
            if start > cursor {
                let segment = nsLine.substring(with: NSRange(location: cursor, length: start - cursor))
                if !segment.isEmpty { runs.append(runXML(segment, colorHex: nil)) }
            }
            if end > cursor {
                let changedStart = max(cursor, start)
                let segment = nsLine.substring(with: NSRange(location: changedStart, length: end - changedStart))
                if !segment.isEmpty { runs.append(runXML(segment, bold: true, colorHex: "C00000")) }
                cursor = end
            }
        }
        if cursor < lineLength {
            let segment = nsLine.substring(with: NSRange(location: cursor, length: lineLength - cursor))
            if !segment.isEmpty { runs.append(runXML(segment, colorHex: nil)) }
        }
        if runs.isEmpty { return runXML(line) }
        return runs.joined()
    }

    private static func inlineRuns(_ text: String, boldAll: Bool = false) -> String {
        var cleaned = text
        cleaned = cleaned.replacingOccurrences(of: "\\[([^\\]]+)\\]\\(([^\\)]+)\\)", with: "$1", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "`([^`]+)`", with: "$1", options: .regularExpression)
        let parts = cleaned.components(separatedBy: "**")
        var runs: [String] = []
        for (index, part) in parts.enumerated() where !part.isEmpty {
            runs.append(runXML(part, bold: boldAll || index % 2 == 1))
        }
        if runs.isEmpty {
            runs.append(runXML(cleaned.isEmpty ? " " : cleaned, bold: boldAll))
        }
        return runs.joined()
    }

    private static func tableXML(rows: [[String]]) -> String? {
        guard !rows.isEmpty else { return nil }
        let columns = max(1, rows.map(\.count).max() ?? 1)
        let gridWidth = max(1200, 8300 / columns)
        let grid = String(repeating: "<w:gridCol w:w=\"\(gridWidth)\"/>", count: columns)
        let borders = """
        <w:tblBorders>
        <w:top w:val="single" w:sz="4" w:space="0" w:color="808080"/>
        <w:left w:val="single" w:sz="4" w:space="0" w:color="808080"/>
        <w:bottom w:val="single" w:sz="4" w:space="0" w:color="808080"/>
        <w:right w:val="single" w:sz="4" w:space="0" w:color="808080"/>
        <w:insideH w:val="single" w:sz="4" w:space="0" w:color="808080"/>
        <w:insideV w:val="single" w:sz="4" w:space="0" w:color="808080"/>
        </w:tblBorders>
        """
        var xml = "<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/>\(borders)<w:tblCellMar><w:top w:w=\"60\" w:type=\"dxa\"/><w:left w:w=\"90\" w:type=\"dxa\"/><w:bottom w:w=\"60\" w:type=\"dxa\"/><w:right w:w=\"90\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr><w:tblGrid>\(grid)</w:tblGrid>"
        for (rowIndex, row) in rows.enumerated() {
            xml += "<w:tr>"
            for column in 0..<columns {
                let cell = column < row.count ? row[column] : ""
                let runs = inlineRuns(cell, boldAll: rowIndex == 0)
                let pPr = """
                <w:pPr><w:spacing w:before="0" w:after="0" w:line="280" w:lineRule="auto"/><w:rPr><w:rFonts \(fontAttributes)/><w:sz w:val="\(bodySize)"/><w:szCs w:val="\(bodySize)"/></w:rPr></w:pPr>
                """
                xml += "<w:tc><w:tcPr><w:tcW w:w=\"\(gridWidth)\" w:type=\"dxa\"/></w:tcPr><w:p>\(pPr)\(runs)</w:p></w:tc>"
            }
            xml += "</w:tr>"
        }
        xml += "</w:tbl>"
        return xml
    }

    private static func xmlEscape(_ text: String) -> String {
        let filtered = text.unicodeScalars.filter { scalar in
            scalar.value == 9 || scalar.value == 10 || scalar.value == 13 || scalar.value >= 32
        }
        let clean = String(String.UnicodeScalarView(filtered))
        return clean
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static let contentTypesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
    <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
    <Default Extension="xml" ContentType="application/xml"/>
    <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
    <Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>
    <Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
    <Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
    </Types>
    """

    private static let rootRelsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
    <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
    <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
    </Relationships>
    """

    private static let emptyRelsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"></Relationships>
    """

    private static let stylesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    <w:docDefaults>
    <w:rPrDefault><w:rPr><w:rFonts \(fontAttributes)/><w:sz w:val="\(bodySize)"/><w:szCs w:val="\(bodySize)"/></w:rPr></w:rPrDefault>
    <w:pPrDefault><w:pPr><w:spacing w:line="360" w:lineRule="auto"/></w:pPr></w:pPrDefault>
    </w:docDefaults>
    <w:style w:type="paragraph" w:default="1" w:styleId="Normal">
    <w:name w:val="Normal"/><w:qFormat/>
    <w:rPr><w:rFonts \(fontAttributes)/><w:sz w:val="\(bodySize)"/><w:szCs w:val="\(bodySize)"/></w:rPr>
    </w:style>
    </w:styles>
    """

    private static func coreXML(title: String) -> String {
        let now = ISO8601DateFormatter().string(from: Date())
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        <dc:title>\(xmlEscape(title))</dc:title>
        <dc:creator>OpenLawyer</dc:creator>
        <cp:lastModifiedBy>OpenLawyer</cp:lastModifiedBy>
        <dcterms:created xsi:type="dcterms:W3CDTF">\(now)</dcterms:created>
        <dcterms:modified xsi:type="dcterms:W3CDTF">\(now)</dcterms:modified>
        </cp:coreProperties>
        """
    }

    private static let appXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties">
    <Application>OpenLawyer</Application>
    </Properties>
    """
}
