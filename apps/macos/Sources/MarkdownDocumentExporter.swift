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

    static func exportWord(title: String, body: String, lawyerName: String = "", firmName: String = "") -> URL? {
        let html = buildHTML(title: title, body: body, lawyerName: lawyerName, firmName: firmName)
        let safeName = safeFileName(title)
        let stamp = Int(Date().timeIntervalSince1970)
        if let data = html.data(using: .utf8),
           let attributed = try? NSAttributedString(
                html: data,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ],
                documentAttributes: nil
           ),
           let docx = try? attributed.data(
                from: NSRange(location: 0, length: attributed.length),
                documentAttributes: [
                    .documentType: NSAttributedString.DocumentType.officeOpenXML,
                    .paperSize: NSSize(width: 595, height: 842)
                ]
           ) {
            let url = desktopDirectory.appendingPathComponent("\(safeName)-\(stamp).docx")
            if (try? docx.write(to: url)) != nil {
                return url
            }
        }
        // 兜底：保存 Word 可直接打开的 HTML 文档
        let fallback = desktopDirectory.appendingPathComponent("\(safeName)-\(stamp).doc")
        if (try? html.data(using: .utf8)?.write(to: fallback)) != nil {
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
        let metaParts = [
            lawyerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : "律师：\(lawyerName)",
            firmName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : "律所：\(firmName)",
            "导出日期：\(Date().formatted(date: .abbreviated, time: .omitted))"
        ].compactMap { $0 }
        let metaHTML = metaParts.isEmpty ? "" : "<div class='meta'>\(escapeHTML(metaParts.joined(separator: " · ")))</div>"
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8"/>
        <style>
        body { font-family: "Songti SC", "PingFang SC", serif; font-size: 11.5pt; line-height: 1.72; color: #161A22; margin: 0; }
        h1 { font-family: "PingFang SC", sans-serif; font-size: 21pt; font-weight: 700; text-align: center; color: #141923; margin: 0 0 10pt 0; }
        h2 { font-family: "PingFang SC", sans-serif; font-size: 14.5pt; font-weight: 600; color: #1D2A44; margin: 16pt 0 8pt 0; padding-left: 8pt; border-left: 4pt solid #4A5FD6; }
        h3 { font-family: "PingFang SC", sans-serif; font-size: 12.5pt; font-weight: 600; color: #2A3B5E; margin: 12pt 0 6pt 0; }
        h4 { font-family: "PingFang SC", sans-serif; font-size: 11.5pt; font-weight: 600; color: #263248; margin: 9pt 0 4pt 0; }
        p { margin: 0 0 7pt 0; text-align: justify; }
        ul, ol { margin: 4pt 0 8pt 0; padding-left: 20pt; }
        li { margin-bottom: 4pt; }
        strong { font-weight: 700; color: #111827; }
        blockquote { margin: 8pt 0; padding: 8pt 11pt; border-left: 3pt solid #8B9DFF; background: #F4F6FC; color: #344055; }
        table { border-collapse: collapse; width: 100%; margin: 8pt 0 12pt 0; font-size: 10.5pt; }
        th, td { border: 0.7pt solid #B7C0CD; padding: 6pt 7pt; vertical-align: top; text-align: left; line-height: 1.55; }
        th { background: #EEF1F8; font-family: "PingFang SC", sans-serif; font-weight: 600; color: #1D2A44; }
        code { font-family: Menlo, monospace; font-size: 10pt; background: #F1F3F7; padding: 0 3pt; }
        pre { font-family: Menlo, monospace; font-size: 9.5pt; background: #F1F3F7; padding: 8pt; white-space: pre-wrap; }
        hr { border: none; border-top: 1pt solid #DDE2EA; margin: 12pt 0; }
        .meta { font-family: "PingFang SC", sans-serif; font-size: 9pt; color: #6F7A8C; text-align: center; margin: 0 0 14pt 0; }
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
