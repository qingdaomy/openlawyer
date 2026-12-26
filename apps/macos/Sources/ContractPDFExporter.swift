import AppKit
import CoreText
import OpenLawyerCore

/// 用 Core Text 手工排版并输出多页 A4 PDF。
/// 不依赖打印面板，中文使用宋体正文 + 苹方标题，带页眉、页脚与页码。
enum ContractPDFExporter {
    struct Options {
        var title: String
        var body: String
        var lawyerName: String = ""
        var firmName: String = ""
        var reference: String = ""
        var footerNote: String = ""

        init(
            title: String,
            body: String,
            lawyerName: String = "",
            firmName: String = "",
            reference: String = "",
            footerNote: String = ""
        ) {
            self.title = title
            self.body = body
            self.lawyerName = lawyerName
            self.firmName = firmName
            self.reference = reference
            self.footerNote = footerNote
        }
    }

    private enum Kind {
        case title
        case subtitle
        case meta
        case heading
        case subheading
        case body
        case signature
        case note
    }

    private struct StyledLine {
        let line: CTLine
        let width: CGFloat
        let ascent: CGFloat
        let descent: CGFloat
        let leading: CGFloat
        let alignment: NSTextAlignment

        var height: CGFloat { ceil(ascent + descent + leading) }
    }

    private struct Paragraph {
        let kind: Kind
        let lines: [StyledLine]
        let spacingBefore: CGFloat
        let spacingAfter: CGFloat
        let indent: CGFloat
        let firstLineIndent: CGFloat
        let keepWithNext: Bool

        var height: CGFloat {
            spacingBefore + lines.reduce(0) { $0 + $1.height } + spacingAfter
        }
    }

    private static let pageWidth: CGFloat = 595.28
    private static let pageHeight: CGFloat = 841.89
    private static let marginLeft: CGFloat = 68
    private static let marginRight: CGFloat = 62
    private static let topMargin: CGFloat = 76
    private static let bottomMargin: CGFloat = 72

    static var contentWidth: CGFloat { pageWidth - marginLeft - marginRight }

    /// Contracts land in App Support so macOS never asks for Desktop/Documents
    /// access and the lawyer never picks a folder.
    static var outputDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/contracts", isDirectory: true)
    }

    static func export(_ options: Options) -> URL? {
        guard let data = data(options) else { return nil }
        let stamp = Int(Date().timeIntervalSince1970)
        let safeTitle = options.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .prefix(24)
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let url = outputDirectory.appendingPathComponent("\(safeTitle)-\(stamp).pdf")
        do {
            try data.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    static func data(_ options: Options) -> Data? {
        let paragraphs = buildParagraphs(options)
        guard !paragraphs.isEmpty else { return nil }
        let pages = paginate(paragraphs)

        let mutable = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        guard let consumer = CGDataConsumer(data: mutable as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return nil
        }

        for (index, page) in pages.enumerated() {
            ctx.beginPDFPage(nil)
            drawBackground(ctx)
            drawBody(ctx, page: page)
            drawFooter(ctx, options: options, page: index + 1, total: pages.count)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return mutable as Data
    }

    // MARK: - 排版

    private static func buildParagraphs(_ options: Options) -> [Paragraph] {
        var result: [Paragraph] = []
        let title = DocumentTextCleaner.cleanInline(options.title)
        let body = DocumentTextCleaner.clean(options.body)
        result.append(makeParagraph(
            text: title,
            font: font(name: "Songti SC Bold", size: 22, fallback: .boldSystemFont(ofSize: 22)),
            color: NSColor(calibratedWhite: 0.0, alpha: 1),
            kind: .title,
            alignment: .center,
            spacingBefore: 6,
            spacingAfter: 12,
            indent: 0,
            keepWithNext: true
        ))

        let rawLines = body.components(separatedBy: .newlines)
        var skippedTitle = false
        for raw in rawLines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                if let last = result.last, last.kind != .meta {
                    result.append(makeParagraph(
                        text: " ",
                        font: bodyFont,
                        color: .clear,
                        kind: .body,
                        alignment: .left,
                        spacingBefore: 0,
                        spacingAfter: 6,
                        indent: 0,
                        keepWithNext: false
                    ))
                }
                continue
            }
            if !skippedTitle, line == title {
                skippedTitle = true
                continue
            }
            skippedTitle = true

            if isSignature(line) {
                result.append(makeParagraph(
                    text: line,
                    font: font(name: "Songti SC", size: 16, fallback: .systemFont(ofSize: 16)),
                    color: NSColor(calibratedWhite: 0.0, alpha: 1),
                    kind: .signature,
                    alignment: .right,
                    spacingBefore: 8,
                    spacingAfter: 3,
                    indent: 0,
                    keepWithNext: false
                ))
                continue
            }

            if isSectionHeading(line) {
                result.append(makeParagraph(
                    text: line,
                    font: font(name: "Songti SC Bold", size: 16, fallback: .boldSystemFont(ofSize: 16)),
                    color: NSColor(calibratedWhite: 0.0, alpha: 1),
                    kind: .heading,
                    alignment: .left,
                    spacingBefore: 15,
                    spacingAfter: 7,
                    indent: 0,
                    keepWithNext: true
                ))
                continue
            }

            if isSubheading(line) {
                result.append(makeParagraph(
                    text: line,
                    font: font(name: "Songti SC Bold", size: 16, fallback: .boldSystemFont(ofSize: 16)),
                    color: NSColor(calibratedWhite: 0.0, alpha: 1),
                    kind: .subheading,
                    alignment: .left,
                    spacingBefore: 9,
                    spacingAfter: 5,
                    indent: 0,
                    keepWithNext: true
                ))
                continue
            }

            if line.hasPrefix("注：") || line.hasPrefix("说明：") || line.hasPrefix("提示：") {
                result.append(makeParagraph(
                    text: line,
                    font: font(name: "Songti SC", size: 16, fallback: .systemFont(ofSize: 16)),
                    color: NSColor(calibratedWhite: 0.0, alpha: 1),
                    kind: .note,
                    alignment: .left,
                    spacingBefore: 8,
                    spacingAfter: 4,
                    indent: 0,
                    keepWithNext: false
                ))
                continue
            }

            let indent: CGFloat = line.hasPrefix("-") || line.hasPrefix("•") || line.hasPrefix("·") ? 12 : 0
            result.append(makeParagraph(
                text: line,
                font: bodyFont,
                color: NSColor(calibratedWhite: 0.12, alpha: 1),
                kind: .body,
                alignment: .left,
                spacingBefore: 0,
                spacingAfter: 5,
                indent: indent,
                keepWithNext: false
            ))
        }
        return result
    }

    private static var bodyFont: NSFont {
        font(name: "Songti SC", size: 16, fallback: .systemFont(ofSize: 16))
    }

    private static func makeParagraph(
        text: String,
        font: NSFont,
        color: NSColor,
        kind: Kind,
        alignment: NSTextAlignment,
        spacingBefore: CGFloat,
        spacingAfter: CGFloat,
        indent: CGFloat,
        keepWithNext: Bool
    ) -> Paragraph {
        let firstLineIndent: CGFloat = (kind == .body || kind == .heading || kind == .subheading) ? 32 : 0
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineSpacing = kind == .body || kind == .signature ? 7.5 : 2
        style.paragraphSpacing = 0
        style.headIndent = indent
        style.firstLineHeadIndent = indent + firstLineIndent

        let attributed = NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: style
            ]
        )

        let typesetter = CTTypesetterCreateWithAttributedString(attributed)
        var lines: [StyledLine] = []
        var offset = 0
        let length = attributed.length

        while offset < length {
            let extra = offset == 0 ? firstLineIndent : 0
            let available = max(80, contentWidth - indent - extra)
            let count = CTTypesetterSuggestLineBreak(typesetter, offset, Double(available))
            guard count > 0 else { break }
            let line = CTTypesetterCreateLine(typesetter, CFRange(location: offset, length: count))
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            let range = CTLineGetStringRange(line)
            lines.append(StyledLine(
                line: line,
                width: width,
                ascent: ascent,
                descent: descent,
                leading: leading,
                alignment: alignment
            ))
            if range.length <= 0 { break }
            offset += range.length
        }

        if lines.isEmpty {
            let line = CTLineCreateWithAttributedString(attributed)
            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
            lines = [StyledLine(line: line, width: width, ascent: ascent, descent: descent, leading: leading, alignment: alignment)]
        }

        return Paragraph(
            kind: kind,
            lines: lines,
            spacingBefore: spacingBefore,
            spacingAfter: spacingAfter,
            indent: indent,
            firstLineIndent: firstLineIndent,
            keepWithNext: keepWithNext
        )
    }

    private static func font(name: String, size: CGFloat, fallback: NSFont) -> NSFont {
        NSFont(name: name, size: size) ?? fallback
    }

    // MARK: - 分页

    private static func paginate(_ paragraphs: [Paragraph]) -> [[Paragraph]] {
        let capacity = pageHeight - topMargin - bottomMargin
        var pages: [[Paragraph]] = []
        var current: [Paragraph] = []
        var used: CGFloat = 0
        var queue = paragraphs

        func newPage() {
            if !current.isEmpty {
                pages.append(current)
                current = []
                used = 0
            }
        }

        while !queue.isEmpty {
            var paragraph = queue.removeFirst()
            var height = paragraph.height
            let remaining = capacity - used

            if height <= remaining {
                if paragraph.keepWithNext, !queue.isEmpty {
                    let next = queue[0]
                    if height + next.spacingBefore + min(next.height, 46) > remaining, !current.isEmpty {
                        newPage()
                    }
                }
                current.append(paragraph)
                used += height
                continue
            }

            if paragraph.kind == .body || paragraph.kind == .signature {
                var chunk: [StyledLine] = []
                var chunkHeight = paragraph.spacingBefore
                for line in paragraph.lines {
                    if chunkHeight + line.height <= remaining || chunk.isEmpty && remaining > line.height {
                        chunk.append(line)
                        chunkHeight += line.height
                    } else {
                        break
                    }
                }
                if !chunk.isEmpty {
                    current.append(Paragraph(
                        kind: paragraph.kind,
                        lines: chunk,
                        spacingBefore: paragraph.spacingBefore,
                        spacingAfter: 0,
                        indent: paragraph.indent,
                        firstLineIndent: paragraph.firstLineIndent,
                        keepWithNext: false
                    ))
                    newPage()
                    let rest = Array(paragraph.lines.dropFirst(chunk.count))
                    if rest.isEmpty { continue }
                    paragraph = Paragraph(
                        kind: paragraph.kind,
                        lines: rest,
                        spacingBefore: 0,
                        spacingAfter: paragraph.spacingAfter,
                        indent: paragraph.indent,
                        firstLineIndent: 0,
                        keepWithNext: false
                    )
                    height = paragraph.height
                    queue.insert(paragraph, at: 0)
                    continue
                }
            }

            newPage()
            queue.insert(paragraph, at: 0)
            if current.isEmpty, used == 0 {
                // 防止极端情况死循环：单独放一页
                current.append(paragraph)
                used = paragraph.height
                _ = queue.removeFirst()
            }
        }
        if !current.isEmpty { pages.append(current) }
        return pages
    }

    // MARK: - 绘制

    private static func drawBackground(_ ctx: CGContext) {
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
    }

    private static func drawBody(_ ctx: CGContext, page: [Paragraph]) {
        var top = pageHeight - topMargin
        ctx.textMatrix = .identity
        for paragraph in page {
            top -= paragraph.spacingBefore
            for (lineIndex, line) in paragraph.lines.enumerated() {
                let lineIndent = paragraph.indent + (lineIndex == 0 ? paragraph.firstLineIndent : 0)
                let x: CGFloat
                switch line.alignment {
                case .center:
                    x = marginLeft + lineIndent + max(0, (contentWidth - lineIndent - line.width) / 2)
                case .right:
                    x = pageWidth - marginRight - line.width
                default:
                    x = marginLeft + lineIndent
                }
                top -= line.height
                ctx.textPosition = CGPoint(x: x, y: top + line.descent)
                CTLineDraw(line.line, ctx)
            }
            top -= paragraph.spacingAfter
        }
    }

    private static func drawFooter(_ ctx: CGContext, options: Options, page: Int, total: Int) {
        ctx.setStrokeColor(NSColor(calibratedWhite: 0.86, alpha: 1).cgColor)
        ctx.setLineWidth(0.5)
        ctx.move(to: CGPoint(x: marginLeft, y: 58))
        ctx.addLine(to: CGPoint(x: pageWidth - marginRight, y: 58))
        ctx.strokePath()

        if !options.footerNote.isEmpty {
            drawSingleLine(
                ctx,
                text: options.footerNote,
                font: font(name: "Songti SC", size: 8, fallback: .systemFont(ofSize: 8)),
                color: NSColor(calibratedWhite: 0.62, alpha: 1),
                x: marginLeft,
                top: 46,
                width: contentWidth * 0.72,
                alignment: .left
            )
        }
        drawSingleLine(
            ctx,
            text: "第 \(page) 页 / 共 \(total) 页",
            font: font(name: "Songti SC", size: 8.5, fallback: .systemFont(ofSize: 8.5)),
            color: NSColor(calibratedWhite: 0.45, alpha: 1),
            x: marginLeft,
            top: 46,
            width: contentWidth,
            alignment: .right
        )
    }

    private static func drawSingleLine(
        _ ctx: CGContext,
        text: String,
        font: NSFont,
        color: NSColor,
        x: CGFloat,
        top: CGFloat,
        width: CGFloat,
        alignment: NSTextAlignment
    ) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        let attributed = NSAttributedString(
            string: text,
            attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style]
        )
        let line = CTLineCreateWithAttributedString(attributed)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let lineWidth = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let drawX: CGFloat
        switch alignment {
        case .right: drawX = x + width - lineWidth
        case .center: drawX = x + (width - lineWidth) / 2
        default: drawX = x
        }
        ctx.textPosition = CGPoint(x: drawX, y: top - ascent)
        CTLineDraw(line, ctx)
    }

    // MARK: - 识别

    private static func isSectionHeading(_ line: String) -> Bool {
        let pattern = "^(第[一二三四五六七八九十百零〇0-9]+[条章节]|[一二三四五六七八九十]+、|附件[一二三四五六七八九十0-9]*[：:]?)"
        return line.range(of: pattern, options: .regularExpression) != nil
    }

    private static func isSubheading(_ line: String) -> Bool {
        let pattern = "^（[一二三四五六七八九十]+）"
        return line.range(of: pattern, options: .regularExpression) != nil
    }

    private static func isSignature(_ line: String) -> Bool {
        if line.range(of: "^(甲方|乙方|丙方|丁方).*(签字|盖章|签章)", options: .regularExpression) != nil {
            return true
        }
        if line.range(of: "^(签订|签署)?日期[：:]", options: .regularExpression) != nil {
            return true
        }
        if line.range(of: "^年\\s*月\\s*日$", options: .regularExpression) != nil {
            return true
        }
        return false
    }
}
