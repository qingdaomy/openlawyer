import SwiftUI
import AppKit
import OpenLawyerCore

// MARK: - 阅卷文档版本

struct EvidenceDocumentRange: Codable, Hashable {
    var location: Int
    var length: Int

    var nsRange: NSRange { NSRange(location: location, length: length) }

    init(_ range: NSRange) {
        self.location = range.location
        self.length = range.length
    }
}

struct EvidenceReviewVersion: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var timestamp: Date = Date()
    var text: String
    var summary: String
    /// generated / followup / manual / restored
    var source: String = "generated"
    var changedRanges: [EvidenceDocumentRange] = []

    var sourceLabel: String {
        switch source {
        case "generated": return "AI 生成"
        case "followup": return "追问更新"
        case "manual": return "律师保存"
        case "restored": return "恢复历史"
        default: return "版本"
        }
    }

    var changedCount: Int {
        changedRanges.reduce(0) { $0 + $1.length }
    }
}

// MARK: - Word 风格富文本文档渲染 / 差异定位

enum EvidenceDiffKind: Equatable {
    case added
    case modified
}

struct EvidenceDiffChange: Equatable {
    let kind: EvidenceDiffKind
    let newRange: NSRange?
    let deletedText: String?
    let newText: String?
    /// 新文本中的 UTF-16 偏移：新增/修改为范围起点；纯删除为插入删除标记的位置。
    let location: Int
}

struct EvidenceDiffResult: Equatable {
    let changes: [EvidenceDiffChange]

    var addedRanges: [NSRange] {
        changes.compactMap { $0.kind == .added ? $0.newRange : nil }
    }

    var modifiedRanges: [NSRange] {
        changes.compactMap { $0.kind == .modified ? $0.newRange : nil }
    }

    var allNewRanges: [NSRange] {
        changes.compactMap { $0.newRange }
    }

    var addedCount: Int {
        changes.filter { $0.kind == .added }.reduce(0) { $0 + ($1.newText?.count ?? 0) }
    }

    var modifiedCount: Int {
        changes.filter { $0.kind == .modified }.reduce(0) { $0 + ($1.newText?.count ?? 0) }
    }

    var deletedCount: Int {
        changes.reduce(0) { $0 + ($1.deletedText?.count ?? 0) }
    }

    var hasChanges: Bool { !changes.isEmpty }
}

enum EvidenceDocumentRenderer {
    static let changedTextColor = NSColor(srgbRed: 0.82, green: 0.08, blue: 0.08, alpha: 1)
    static let changedBackgroundColor = NSColor(srgbRed: 0.82, green: 0.08, blue: 0.08, alpha: 0.08)
    static let addedTextColor = NSColor(srgbRed: 0.08, green: 0.56, blue: 0.28, alpha: 1)
    static let addedBackgroundColor = NSColor(srgbRed: 0.08, green: 0.56, blue: 0.28, alpha: 0.10)
    static let deletedTextColor = NSColor(srgbRed: 0.46, green: 0.48, blue: 0.52, alpha: 1)
    static let deletedBackgroundColor = NSColor(srgbRed: 0.46, green: 0.48, blue: 0.52, alpha: 0.12)
    static let bodyFont: NSFont = NSFont(name: "Songti SC", size: 16)
        ?? NSFont(name: "STSong", size: 16)
        ?? NSFont.systemFont(ofSize: 16)

    static func boldBodyFont(size: CGFloat = 16) -> NSFont {
        let base = NSFont(name: "Songti SC", size: size) ?? NSFont.systemFont(ofSize: size)
        return NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask)
    }

    private static func bodyParagraphStyle(firstLineIndent: CGFloat) -> NSMutableParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 8
        paragraph.paragraphSpacing = 8
        paragraph.firstLineHeadIndent = firstLineIndent
        paragraph.lineBreakMode = .byWordWrapping
        return paragraph
    }

    /// 把模型输出的 Markdown 转成 Word 风格的富文本（直接写入字面项目符号，保证 RTF 往返一致）。
    static func markdownAttributed(_ markdown: String) -> NSAttributedString {
        let blocks = LegalMarkdownParser.parse(markdown)
        guard !blocks.isEmpty else { return plainAttributed(markdown) }
        let result = NSMutableAttributedString()
        let body = bodyFont
        let bodyBold = boldBodyFont(size: 16)

        func appendParagraph(
            _ text: String,
            font: NSFont,
            color: NSColor = .black,
            paragraph: NSParagraphStyle,
            inlineBold: Bool = true
        ) {
            let piece = NSMutableAttributedString()
            appendInline(to: piece, text: text, baseFont: font, boldFont: inlineBold ? boldBodyFont(size: font.pointSize) : font, color: color)
            if piece.length > 0 {
                piece.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: piece.length))
            }
            result.append(piece)
            result.append(NSAttributedString(string: "\n", attributes: [.font: font, .paragraphStyle: paragraph]))
        }

        for (index, block) in blocks.enumerated() {
            switch block {
            case .heading(let level, let text):
                let size: CGFloat = level <= 1 ? 21 : (level == 2 ? 18 : 16)
                let paragraph = bodyParagraphStyle(firstLineIndent: 0)
                paragraph.paragraphSpacingBefore = index == 0 ? 0 : 12
                paragraph.paragraphSpacing = 6
                appendParagraph(text, font: boldBodyFont(size: size), paragraph: paragraph, inlineBold: false)
            case .paragraph(let text):
                appendParagraph(text, font: body, paragraph: bodyParagraphStyle(firstLineIndent: 32))
            case .list(let items):
                for item in items {
                    let prefix = (item.marker.isEmpty || item.marker == "•") ? "- " : "\(item.marker) "
                    let paragraph = bodyParagraphStyle(firstLineIndent: 0)
                    paragraph.headIndent = 26
                    paragraph.firstLineHeadIndent = 10
                    paragraph.paragraphSpacing = 4
                    appendParagraph(prefix + item.text, font: body, paragraph: paragraph)
                }
            case .quote(let text):
                let paragraph = bodyParagraphStyle(firstLineIndent: 0)
                paragraph.headIndent = 24
                paragraph.firstLineHeadIndent = 24
                appendParagraph(text, font: body, color: NSColor(white: 0.25, alpha: 1), paragraph: paragraph)
            case .code(let code):
                let mono = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
                let lines = code.components(separatedBy: "\n")
                for line in lines {
                    let paragraph = bodyParagraphStyle(firstLineIndent: 0)
                    paragraph.headIndent = 18
                    paragraph.firstLineHeadIndent = 18
                    paragraph.paragraphSpacing = 3
                    appendParagraph(line.isEmpty ? " " : line, font: mono, color: NSColor(white: 0.2, alpha: 1), paragraph: paragraph, inlineBold: false)
                }
            case .table(let rows):
                guard !rows.isEmpty else { continue }
                for (rowIndex, row) in rows.enumerated() {
                    let line = row.joined(separator: "  |  ")
                    let paragraph = bodyParagraphStyle(firstLineIndent: 0)
                    paragraph.headIndent = 8
                    paragraph.firstLineHeadIndent = 8
                    paragraph.paragraphSpacing = 3
                    appendParagraph(
                        line,
                        font: rowIndex == 0 ? bodyBold : body,
                        paragraph: paragraph,
                        inlineBold: rowIndex != 0
                    )
                }
            case .divider:
                let paragraph = bodyParagraphStyle(firstLineIndent: 0)
                appendParagraph("────────────────────────", font: body, color: NSColor(white: 0.55, alpha: 1), paragraph: paragraph, inlineBold: false)
            }
        }
        // 去掉最后一个多余换行，保证编辑器纯文本与版本记录一致。
        if result.string.hasSuffix("\n") {
            result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1))
        }
        return result
    }

    private static func appendInline(
        to attributed: NSMutableAttributedString,
        text: String,
        baseFont: NSFont,
        boldFont: NSFont,
        color: NSColor
    ) {
        var cleaned = text
        cleaned = cleaned.replacingOccurrences(of: "\\[([^\\]]+)\\]\\(([^\\)]+)\\)", with: "$1", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "`", with: "")
        let parts = cleaned.components(separatedBy: "**")
        for (index, part) in parts.enumerated() where !part.isEmpty {
            let isBold = index % 2 == 1
            attributed.append(NSAttributedString(
                string: part,
                attributes: [
                    .font: isBold ? boldFont : baseFont,
                    .foregroundColor: color
                ]
            ))
        }
        if parts.allSatisfy({ $0.isEmpty }), !text.isEmpty {
            attributed.append(NSAttributedString(string: text, attributes: [.font: baseFont, .foregroundColor: color]))
        }
    }

    static func plainAttributed(_ text: String) -> NSAttributedString {
        let paragraph = bodyParagraphStyle(firstLineIndent: 32)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: NSColor.black,
            .paragraphStyle: paragraph
        ]
        return NSAttributedString(string: text, attributes: attributes)
    }

    static func attributed(for record: EvidenceReviewRecord) -> NSAttributedString {
        if let rtf = record.documentRTF, let decoded = decodeRTF(rtf), decoded.length > 0 {
            return decoded
        }
        if MarkdownDocumentExporter.looksLikeMarkdown(record.result) {
            return markdownAttributed(record.result)
        }
        return plainAttributed(record.result)
    }

    static func encodeRTF(_ attributed: NSAttributedString) -> String? {
        guard attributed.length > 0 else { return nil }
        let range = NSRange(location: 0, length: attributed.length)
        guard let data = try? attributed.data(
            from: range,
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        ) else { return nil }
        return data.base64EncodedString()
    }

    static func decodeRTF(_ base64: String) -> NSAttributedString? {
        guard let data = Data(base64Encoded: base64) else { return nil }
        guard let decoded = try? NSAttributedString(
            rtf: data,
            documentAttributes: nil
        ) else { return nil }
        let trimmed = decoded.string.trimmingCharacters(in: .newlines)
        if decoded.string != trimmed, trimmed == decoded.string.trimmingCharacters(in: .whitespacesAndNewlines) {
            let mutable = NSMutableAttributedString(attributedString: decoded)
            while mutable.length > 0, let last = mutable.string.last, last == "\n" {
                mutable.deleteCharacters(in: NSRange(location: mutable.length - 1, length: 1))
            }
            return mutable
        }
        return decoded
    }

    /// 保存快照前清除“改动红色”等临时视觉属性，只保留律师字体/段落格式。
    static func cleanCopy(_ attributed: NSAttributedString) -> NSAttributedString {
        let copy = NSMutableAttributedString(attributedString: attributed)
        let full = NSRange(location: 0, length: copy.length)
        guard full.length > 0 else { return copy }
        copy.beginEditing()
        copy.enumerateAttributes(in: full, options: []) { attributes, range, _ in
            if let color = attributes[.foregroundColor] as? NSColor,
               color.usingColorSpace(.sRGB)?.redComponent ?? 0 > 0.55,
               color.usingColorSpace(.sRGB)?.greenComponent ?? 1 < 0.35 {
                copy.addAttribute(.foregroundColor, value: NSColor.black, range: range)
            }
            if attributes[.backgroundColor] != nil {
                copy.removeAttribute(.backgroundColor, range: range)
            }
        }
        copy.addAttribute(.foregroundColor, value: NSColor.black, range: full)
        copy.removeAttribute(.backgroundColor, range: full)
        copy.endEditing()
        return copy
    }

    static func cleanRTF(from attributed: NSAttributedString) -> String? {
        encodeRTF(cleanCopy(attributed))
    }

    static func text(fromMarkdown markdown: String) -> String {
        let attr = markdownAttributed(markdown)
        let plain = attr.string.trimmingCharacters(in: .whitespacesAndNewlines)
        return plain.isEmpty ? markdown.trimmingCharacters(in: .whitespacesAndNewlines) : plain
    }

    /// 对比上一个版本与当前文档，返回当前文档中新增/改写文字对应的 UTF-16 范围。
    static func changedRanges(from old: String, to new: String) -> [NSRange] {
        guard !old.isEmpty, old != new else { return [] }
        let difference = new.difference(from: old)
        var insertedCharacterOffsets = IndexSet()
        for change in difference {
            if case .insert(let offset, _, _) = change {
                insertedCharacterOffsets.insert(offset)
            }
        }
        guard !insertedCharacterOffsets.isEmpty else { return [] }

        var utf16Offsets: [Int] = []
        utf16Offsets.reserveCapacity(new.count + 1)
        var cursor = 0
        for character in new {
            utf16Offsets.append(cursor)
            cursor += character.utf16.count
        }
        utf16Offsets.append(cursor)

        var ranges: [NSRange] = []
        var start: Int?
        var previous: Int?
        func appendRange(_ first: Int, _ last: Int) {
            guard first < utf16Offsets.count, last + 1 < utf16Offsets.count else { return }
            let location = utf16Offsets[first]
            let end = utf16Offsets[last + 1]
            if end > location {
                ranges.append(NSRange(location: location, length: end - location))
            }
        }
        for index in insertedCharacterOffsets {
            if let prev = previous, index == prev + 1 {
                previous = index
                continue
            }
            if let first = start, let last = previous {
                appendRange(first, last)
            }
            start = index
            previous = index
        }
        if let first = start, let last = previous {
            appendRange(first, last)
        }
        return ranges
    }

    /// 细粒度差异：区分纯新增（绿）、替换修改（红）与删除（灰色删除线）。
    static func diff(from old: String, to new: String) -> EvidenceDiffResult {
        guard !old.isEmpty, old != new else { return EvidenceDiffResult(changes: []) }
        let oldChars = Array(old)
        let newChars = Array(new)
        guard !newChars.isEmpty else {
            return EvidenceDiffResult(changes: [
                EvidenceDiffChange(kind: .modified, newRange: nil, deletedText: old, newText: nil, location: 0)
            ])
        }
        let difference = new.difference(from: old)
        var removedOld = Set<Int>()
        var insertedNew = Set<Int>()
        for change in difference {
            switch change {
            case .remove(let offset, _, _): removedOld.insert(offset)
            case .insert(let offset, _, _): insertedNew.insert(offset)
            }
        }
        var utf16New: [Int] = []
        utf16New.reserveCapacity(newChars.count + 1)
        var cursor = 0
        for ch in newChars {
            utf16New.append(cursor)
            cursor += ch.utf16.count
        }
        utf16New.append(cursor)

        let newNS = new as NSString
        func isPureNewParagraphOrLine(location: Int, text: String) -> Bool {
            if text.contains("\n") { return true }
            if location == 0 { return true }
            guard location <= newNS.length else { return false }
            let previous = newNS.character(at: location - 1)
            let newline = 10 as unichar
            return previous == newline
        }

        var changes: [EvidenceDiffChange] = []
        var oi = 0
        var ni = 0
        while oi < oldChars.count || ni < newChars.count {
            let newStart = ni
            var deleted = ""
            var added = ""
            while oi < oldChars.count, removedOld.contains(oi) {
                deleted.append(oldChars[oi])
                oi += 1
            }
            while ni < newChars.count, insertedNew.contains(ni) {
                added.append(newChars[ni])
                ni += 1
            }
            if !deleted.isEmpty || !added.isEmpty {
                let startUTF16 = utf16New[min(newStart, utf16New.count - 1)]
                let endUTF16 = utf16New[ni]
                let range: NSRange? = added.isEmpty ? nil : NSRange(location: startUTF16, length: max(0, endUTF16 - startUTF16))
                if !deleted.isEmpty && !added.isEmpty {
                    changes.append(EvidenceDiffChange(kind: .modified, newRange: range, deletedText: deleted, newText: added, location: startUTF16))
                } else if !added.isEmpty {
                    let isAddition = isPureNewParagraphOrLine(location: startUTF16, text: added)
                    changes.append(EvidenceDiffChange(kind: isAddition ? .added : .modified, newRange: range, deletedText: nil, newText: added, location: startUTF16))
                } else {
                    // 纯删除：修订对比中显示为灰色删除线；不改变新文本内容。
                    changes.append(EvidenceDiffChange(kind: .modified, newRange: nil, deletedText: deleted, newText: nil, location: startUTF16))
                }
                continue
            }
            if oi < oldChars.count && ni < newChars.count {
                oi += 1
                ni += 1
            } else if oi < oldChars.count {
                oi += 1
            } else if ni < newChars.count {
                ni += 1
            }
        }
        return EvidenceDiffResult(changes: changes)
    }

    /// 生成修订对比视图文本：删除内容灰色+删除线，新增绿色，修改红色。
    static func redlineAttributed(base: NSAttributedString, old: String, new: String) -> NSAttributedString {
        let diff = diff(from: old, to: new)
        let newLength = (new as NSString).length
        let copy = NSMutableAttributedString(attributedString: cleanCopy(base))
        if copy.length != newLength {
            copy.setAttributedString(plainAttributed(new))
        }
        copy.beginEditing()
        for change in diff.changes {
            guard let range = change.newRange, range.length > 0, range.location >= 0, range.location + range.length <= copy.length else { continue }
            let isAdded = change.kind == .added
            copy.addAttributes([
                .foregroundColor: isAdded ? addedTextColor : changedTextColor,
                .backgroundColor: isAdded ? addedBackgroundColor : changedBackgroundColor
            ], range: range)
        }
        let deletions = diff.changes
            .filter { !($0.deletedText ?? "").isEmpty }
            .sorted { $0.location > $1.location }
        for deletion in deletions {
            guard let text = deletion.deletedText, !text.isEmpty else { continue }
            let loc = min(max(0, deletion.location), copy.length)
            let font: NSFont
            if copy.length > 0, loc < copy.length {
                font = (copy.attribute(.font, at: loc, effectiveRange: nil) as? NSFont) ?? bodyFont
            } else if copy.length > 0 {
                font = (copy.attribute(.font, at: copy.length - 1, effectiveRange: nil) as? NSFont) ?? bodyFont
            } else {
                font = bodyFont
            }
            let mark = NSAttributedString(string: text, attributes: [
                .font: font,
                .foregroundColor: deletedTextColor,
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .strikethroughColor: deletedTextColor,
                .backgroundColor: deletedBackgroundColor
            ])
            copy.insert(mark, at: loc)
        }
        copy.endEditing()
        return copy
    }

    static func storedRanges(from old: String, to new: String) -> [EvidenceDocumentRange] {
        changedRanges(from: old, to: new).map(EvidenceDocumentRange.init)
    }
}

// MARK: - 编辑桥（工具栏格式 / 保存快照）

@MainActor
final class EvidenceEditorBridge {
    weak var textView: NSTextView?
    var onEdit: (() -> Void)?

    func cleanRTF() -> String? {
        guard let textView, let storage = textView.textStorage else { return nil }
        return EvidenceDocumentRenderer.cleanRTF(from: storage)
    }

    func selectedText() -> String {
        guard let textView else { return "" }
        let range = textView.selectedRange()
        guard range.length > 0, range.location >= 0, range.location + range.length <= (textView.string as NSString).length else { return "" }
        return (textView.string as NSString).substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func redlineRTF(old: String, new: String) -> String? {
        guard let textView, let storage = textView.textStorage else { return nil }
        let redline = EvidenceDocumentRenderer.redlineAttributed(base: storage, old: old, new: new)
        return EvidenceDocumentRenderer.encodeRTF(redline)
    }

    func toggleBold() { toggleTrait(.boldFontMask) }
    func toggleItalic() { toggleTrait(.italicFontMask) }

    func toggleUnderline() {
        guard let textView, let storage = textView.textStorage else { return }
        let range = textView.selectedRange()
        if range.length == 0 {
            let current = textView.typingAttributes[.underlineStyle] as? Int ?? 0
            textView.typingAttributes[.underlineStyle] = current == 0 ? NSUnderlineStyle.single.rawValue : 0
            onEdit?()
            return
        }
        let current = storage.attribute(.underlineStyle, at: range.location, effectiveRange: nil) as? Int ?? 0
        let next = current == 0 ? NSUnderlineStyle.single.rawValue : 0
        storage.beginEditing()
        storage.addAttribute(.underlineStyle, value: next, range: range)
        storage.endEditing()
        textView.didChangeText()
        onEdit?()
    }

    func undo() {
        textView?.undoManager?.undo()
    }

    func redo() {
        textView?.undoManager?.redo()
    }

    /// 快速跳转到文档指定段落：滚动并选中该段标题/首行作为定位锚点。
    func jump(toSection range: NSRange, anchor: NSRange) {
        guard let textView, let storage = textView.textStorage else { return }
        let total = storage.length
        let safeRange = clamp(range, total: total)
        let safeAnchor = clamp(anchor, total: total)
        if let window = textView.window {
            window.makeFirstResponder(textView)
        }
        textView.setSelectedRange(safeAnchor)
        textView.scrollRangeToVisible(safeRange)
        textView.showFindIndicator(for: safeAnchor.length > 0 ? safeAnchor : safeRange)
    }

    private func clamp(_ range: NSRange, total: Int) -> NSRange {
        let location = min(max(0, range.location), total)
        let length = min(max(0, range.length), max(0, total - location))
        return NSRange(location: location, length: length)
    }

    private func toggleTrait(_ trait: NSFontTraitMask) {
        guard let textView, let storage = textView.textStorage else { return }
        let range = textView.selectedRange()
        let manager = NSFontManager.shared
        if range.length == 0 {
            let current = (textView.typingAttributes[.font] as? NSFont) ?? EvidenceDocumentRenderer.bodyFont
            let has = manager.traits(of: current).contains(trait)
            let converted = has
                ? manager.convert(current, toNotHaveTrait: trait)
                : manager.convert(current, toHaveTrait: trait)
            textView.typingAttributes[.font] = converted
            onEdit?()
            return
        }
        storage.beginEditing()
        storage.enumerateAttribute(.font, in: range, options: []) { value, subrange, _ in
            let font = (value as? NSFont) ?? EvidenceDocumentRenderer.bodyFont
            let has = manager.traits(of: font).contains(trait)
            let converted = has
                ? manager.convert(font, toNotHaveTrait: trait)
                : manager.convert(font, toHaveTrait: trait)
            storage.addAttribute(.font, value: converted, range: subrange)
        }
        storage.endEditing()
        textView.didChangeText()
        onEdit?()
    }
}

// MARK: - Word 风格可编辑文本视图

/// 支持右键菜单“用选中内容追问修改…”的 NSTextView。
final class EvidenceTextView: NSTextView {
    var onAskSelection: ((String) -> Void)?

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        let range = selectedRange()
        if range.length > 0, onAskSelection != nil {
            let item = NSMenuItem(title: "用选中内容追问修改…", action: #selector(askSelectionFromMenu), keyEquivalent: "")
            item.target = self
            menu.insertItem(item, at: 0)
            menu.insertItem(NSMenuItem.separator(), at: 1)
        }
        return menu
    }

    @objc private func askSelectionFromMenu() {
        let range = selectedRange()
        guard range.length > 0, range.location >= 0, range.location + range.length <= (string as NSString).length else { return }
        let selected = (string as NSString).substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !selected.isEmpty else { return }
        onAskSelection?(selected)
    }
}

struct EvidenceDocumentEditor: NSViewRepresentable {
    @Binding var text: String
    let baselineText: String
    let sourceText: String
    let sourceRTF: String?
    let isMarkdownSource: Bool
    let reloadToken: String
    let bridge: EvidenceEditorBridge
    let onEdit: () -> Void
    var onAskSelection: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor(calibratedWhite: 0.93, alpha: 1)
        scrollView.borderType = .noBorder

        let initialSize = NSSize(width: 760, height: 600)
        let textView = EvidenceTextView(frame: NSRect(origin: .zero, size: initialSize))
        textView.onAskSelection = { [weak coordinator = context.coordinator] selected in
            coordinator?.parent.onAskSelection?(selected)
        }
        textView.minSize = NSSize(width: 0, height: initialSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: initialSize.width, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = true
        textView.allowsUndo = true
        textView.drawsBackground = true
        textView.backgroundColor = .white
        textView.textContainerInset = NSSize(width: 48, height: 38)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isGrammarCheckingEnabled = false
        textView.font = EvidenceDocumentRenderer.bodyFont
        textView.textColor = .black
        textView.insertionPointColor = .black
        textView.selectedTextAttributes = [
            .backgroundColor: NSColor.selectedTextBackgroundColor
        ]
        textView.delegate = context.coordinator

        scrollView.documentView = textView
        context.coordinator.textView = textView
        bridge.textView = textView
        bridge.onEdit = onEdit
        context.coordinator.load(sourceText: sourceText, sourceRTF: sourceRTF, isMarkdownSource: isMarkdownSource, token: reloadToken)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.baselineText = baselineText
        bridge.onEdit = onEdit
        (context.coordinator.textView as? EvidenceTextView)?.onAskSelection = { [weak coordinator = context.coordinator] selected in
            coordinator?.parent.onAskSelection?(selected)
        }
        if let textView = context.coordinator.textView {
            let targetWidth = max(320, scrollView.contentSize.width)
            if abs(textView.frame.width - targetWidth) > 1 {
                var frame = textView.frame
                frame.size.width = targetWidth
                textView.frame = frame
                textView.textContainer?.containerSize = NSSize(width: targetWidth, height: CGFloat.greatestFiniteMagnitude)
            }
        }
        if context.coordinator.loadedToken != reloadToken {
            context.coordinator.load(
                sourceText: sourceText,
                sourceRTF: sourceRTF,
                isMarkdownSource: isMarkdownSource,
                token: reloadToken
            )
        } else {
            context.coordinator.applyHighlightsIfNeeded()
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: EvidenceDocumentEditor
        weak var textView: NSTextView?
        var baselineText: String = ""
        var loadedToken: String = ""
        private var lastHighlightSignature: String = ""
        private var isApplying = false

        init(_ parent: EvidenceDocumentEditor) {
            self.parent = parent
        }

        func load(sourceText: String, sourceRTF: String?, isMarkdownSource: Bool, token: String) {
            guard let textView, let storage = textView.textStorage else { return }
            isApplying = true
            defer { isApplying = false }
            let attributed: NSAttributedString
            if let sourceRTF, let decoded = EvidenceDocumentRenderer.decodeRTF(sourceRTF), decoded.length > 0 {
                attributed = decoded
            } else if isMarkdownSource {
                attributed = EvidenceDocumentRenderer.markdownAttributed(sourceText)
            } else {
                attributed = EvidenceDocumentRenderer.plainAttributed(sourceText)
            }
            storage.beginEditing()
            storage.setAttributedString(attributed)
            storage.endEditing()
            textView.typingAttributes = [
                .font: EvidenceDocumentRenderer.bodyFont,
                .foregroundColor: NSColor.black
            ]
            textView.undoManager?.removeAllActions()
            textView.setSelectedRange(NSRange(location: 0, length: 0))
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
            loadedToken = token
            lastHighlightSignature = ""
            if textView.string != parent.text {
                parent.text = textView.string
            }
            applyHighlights(force: true)
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplying, let textView else { return }
            parent.text = textView.string
            parent.onEdit()
            applyHighlights()
        }

        func applyHighlightsIfNeeded() {
            applyHighlights(force: false)
        }

        private func applyHighlights(force: Bool = false) {
            guard let textView, let storage = textView.textStorage else { return }
            if textView.hasMarkedText() { return }
            let current = textView.string
            let diff = EvidenceDocumentRenderer.diff(from: baselineText, to: current)
            let signature = "\(loadedToken)|\(baselineText.count)|\(current.count)|\(diff.changes.map { "\($0.location)-\($0.newRange?.length ?? 0)-\($0.kind == .added ? "a" : "m")" }.joined(separator: ","))"
            if !force && signature == lastHighlightSignature { return }
            lastHighlightSignature = signature
            let full = NSRange(location: 0, length: storage.length)
            guard full.length > 0 else { return }
            let selections = textView.selectedRanges
            isApplying = true
            storage.beginEditing()
            storage.addAttribute(.foregroundColor, value: NSColor.black, range: full)
            storage.removeAttribute(.backgroundColor, range: full)
            for change in diff.changes {
                guard let range = change.newRange, range.length > 0, range.location >= 0, range.location + range.length <= storage.length else { continue }
                let isAdded = change.kind == .added
                storage.addAttributes([
                    .foregroundColor: isAdded ? EvidenceDocumentRenderer.addedTextColor : EvidenceDocumentRenderer.changedTextColor,
                    .backgroundColor: isAdded ? EvidenceDocumentRenderer.addedBackgroundColor : EvidenceDocumentRenderer.changedBackgroundColor
                ], range: range)
            }
            storage.endEditing()
            if !selections.isEmpty {
                textView.setSelectedRanges(selections, affinity: .downstream, stillSelecting: false)
            }
            isApplying = false
        }
    }
}

// MARK: - 自动匹配阅卷技能 / 专家

enum EvidenceSkillMatcher {
    private struct Rule {
        let keywords: [String]
        let kind: String
        let id: String
        let weight: Int
    }

    private static let rules: [Rule] = [
        Rule(keywords: ["合同", "协议", "买卖", "租赁", "借款", "欠款", "违约", "货款", "工程款", "欠条"], kind: "expert", id: "expert-contract-case", weight: 6),
        Rule(keywords: ["合同", "协议", "条款", "违约"], kind: "skill", id: "nonlit-review-contract", weight: 4),
        Rule(keywords: ["合同", "借款", "欠款", "货款", "违约金"], kind: "skill", id: "lit-analyze-claim-basis", weight: 3),
        Rule(keywords: ["劳动", "工资", "加班", "辞退", "解除劳动", "社保", "工伤", "竞业", "经济补偿"], kind: "expert", id: "expert-labor", weight: 6),
        Rule(keywords: ["劳动仲裁", "经济补偿", "赔偿金", "违法解除", "二倍工资"], kind: "skill", id: "lit-labor-dispute", weight: 4),
        Rule(keywords: ["离婚", "抚养", "婚姻", "彩礼", "继承", "遗产"], kind: "skill", id: "legal-divorce-agreement", weight: 5),
        Rule(keywords: ["交通事故", "侵权", "人身损害", "医疗", "伤残", "赔偿"], kind: "skill", id: "legal-damages-calc", weight: 4),
        Rule(keywords: ["交通事故", "侵权", "人身损害", "医疗", "损害赔偿"], kind: "skill", id: "lit-analyze-claim-basis", weight: 3),
        Rule(keywords: ["公司", "股权", "股东", "出资", "章程", "分红", "知情权", "股权转让"], kind: "expert", id: "expert-shareholder", weight: 6),
        Rule(keywords: ["破产", "重整", "清算", "债权申报"], kind: "expert", id: "expert-bankruptcy", weight: 5),
        Rule(keywords: ["执行", "强制执行", "失信", "老赖", "财产线索", "终本"], kind: "expert", id: "expert-enforcement", weight: 5),
        Rule(keywords: ["行政", "处罚", "复议", "许可", "征收", "拆迁", "政府"], kind: "expert", id: "expert-administrative", weight: 6),
        Rule(keywords: ["行政诉讼", "行政复议", "拆除", "征收"], kind: "skill", id: "lit-administrative-remedy", weight: 3),
        Rule(keywords: ["刑事", "辩护", "取保", "逮捕", "批捕", "认罪认罚", "量刑", "公诉", "侦查", "罪名"], kind: "expert", id: "expert-criminal-defense", weight: 6),
        Rule(keywords: ["刑事", "辩护", "取保", "批捕", "审查起诉"], kind: "skill", id: "lit-criminal-defense", weight: 4),
        Rule(keywords: ["量刑", "自首", "立功", "缓刑", "退赃"], kind: "skill", id: "lit-criminal-sentencing-calibration", weight: 3),
        Rule(keywords: ["质证", "三性", "对方证据", "证据交换"], kind: "skill", id: "lit-cross-examination", weight: 5),
        Rule(keywords: ["证据", "举证", "证明", "卷宗", "阅卷", "待证事实"], kind: "expert", id: "expert-evidence", weight: 5),
        Rule(keywords: ["证据", "举证", "证明", "证据清单"], kind: "skill", id: "lit-build-evidence-list", weight: 3),
        Rule(keywords: ["时间轴", "可视化", "事实梳理", "事件经过"], kind: "skill", id: "lit-build-timeline", weight: 3),
        Rule(keywords: ["诉讼时效", "时效"], kind: "skill", id: "lit-analyze-limitation", weight: 3),
        Rule(keywords: ["管辖", "法院"], kind: "skill", id: "lit-analyze-jurisdiction", weight: 2),
        Rule(keywords: ["起诉状", "答辩状", "代理词", "上诉", "再审", "法律文书"], kind: "expert", id: "expert-litigation-drafting", weight: 5),
        Rule(keywords: ["类案", "判例", "裁判规则", "类案检索"], kind: "skill", id: "lit-search-similar-cases", weight: 4),
        Rule(keywords: ["争议焦点", "胜败", "诉讼策略", "风险评估"], kind: "expert", id: "expert-litigation-strategy", weight: 4),
        Rule(keywords: ["数据合规", "个人信息", "隐私", "数据出境", "算法备案"], kind: "expert", id: "expert-data-compliance", weight: 5),
        Rule(keywords: ["股权激励", "期权"], kind: "skill", id: "nonlit-equity-incentive", weight: 4),
        Rule(keywords: ["尽职调查", "并购", "投融资", "IPO", "上市", "增资"], kind: "expert", id: "expert-dd-transaction", weight: 5),
        Rule(keywords: ["阅卷", "卷宗", "证据材料"], kind: "skill", id: "legal-evidence-review-notes", weight: 3)
    ]

    static func match(
        caseType: EvidenceCaseType,
        facts: String,
        fileNames: [String],
        textSample: String = "",
        customSkills: [CustomSkill] = []
    ) -> [EvidenceSkillRef] {
        let context = ([facts, fileNames.joined(separator: " "), String(textSample.prefix(4_000))])
            .joined(separator: "\n")
            .lowercased()
        guard !context.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }

        var scores: [String: Int] = [:]
        var matchedKeywords = Set<String>()

        func add(kind: String, id: String, weight: Int) {
            scores["\(kind):\(id)", default: 0] += weight
        }

        switch caseType {
        case .civil:
            add(kind: "expert", id: "expert-evidence", weight: 1)
        case .criminal:
            add(kind: "expert", id: "expert-criminal-defense", weight: 2)
            add(kind: "skill", id: "lit-criminal-defense", weight: 1)
        case .admin:
            add(kind: "expert", id: "expert-administrative", weight: 2)
            add(kind: "skill", id: "lit-administrative-remedy", weight: 1)
        }

        for rule in rules {
            var hits = 0
            for keyword in rule.keywords where context.contains(keyword.lowercased()) {
                hits += 1
                matchedKeywords.insert(keyword)
            }
            if hits > 0 {
                add(kind: rule.kind, id: rule.id, weight: rule.weight + min(2, hits - 1))
            }
        }

        // 自定义技能：名称/摘要命中案情中的法律关键词时优先纳入。
        var customScores: [(CustomSkill, Int)] = []
        for skill in customSkills {
            let haystack = "\(skill.name)\n\(skill.summary)".lowercased()
            let score = matchedKeywords.reduce(0) { partial, keyword in
                partial + (haystack.contains(keyword.lowercased()) ? 1 : 0)
            }
            if score > 0 {
                customScores.append((skill, score))
            }
        }
        customScores.sort { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.updatedAt > rhs.0.updatedAt
        }

        var selected: [EvidenceSkillRef] = []
        let ranked = scores.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }

        // 最多自动匹配 3 项：1 位专家 + 1~2 项技能，且优先选择得分最高者。
        var pickedExpert = false
        var pickedSkillCount = 0
        for (key, score) in ranked where score > 0 {
            guard selected.count < 3 else { break }
            let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let kind = parts[0]
            let refId = parts[1]
            if kind == "expert" {
                guard !pickedExpert, let expert = LegalSkillLibrary.expert(id: refId) else { continue }
                selected.append(EvidenceSkillRef(
                    kind: "expert",
                    refId: expert.id,
                    name: expert.name,
                    summary: expert.summary,
                    autoMatched: true
                ))
                pickedExpert = true
            } else if kind == "skill" {
                guard pickedSkillCount < 2, let skill = LegalSkillLibrary.skill(id: refId) else { continue }
                selected.append(EvidenceSkillRef(
                    kind: "skill",
                    refId: skill.id,
                    name: skill.name,
                    summary: skill.summary,
                    autoMatched: true
                ))
                pickedSkillCount += 1
            }
        }

        if let bestCustom = customScores.first, selected.count < 3 {
            let skill = bestCustom.0
            selected.append(EvidenceSkillRef(
                kind: "custom",
                refId: skill.id,
                name: skill.name,
                summary: skill.summary,
                autoMatched: true
            ))
        }

        if selected.isEmpty {
            if let expert = LegalSkillLibrary.expert(id: "expert-evidence") {
                selected.append(EvidenceSkillRef(kind: "expert", refId: expert.id, name: expert.name, summary: expert.summary, autoMatched: true))
            }
            if let skill = LegalSkillLibrary.skill(id: "legal-evidence-review-notes") {
                selected.append(EvidenceSkillRef(kind: "skill", refId: skill.id, name: skill.name, summary: skill.summary, autoMatched: true))
            }
        }
        return selected
    }
}


// MARK: - 修订对比只读视图（支持删除灰色删除线、新增绿色、修改红色）

struct EvidenceReadOnlyDocumentView: NSViewRepresentable {
    let rtfBase64: String?
    let fallbackText: String
    let reloadToken: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = NSColor(calibratedWhite: 0.93, alpha: 1)
        scrollView.borderType = .noBorder

        let initialSize = NSSize(width: 760, height: 600)
        let textView = NSTextView(frame: NSRect(origin: .zero, size: initialSize))
        textView.minSize = NSSize(width: 0, height: initialSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.containerSize = NSSize(width: initialSize.width, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.drawsBackground = true
        textView.backgroundColor = .white
        textView.textContainerInset = NSSize(width: 48, height: 38)
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.loadedToken = ""
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        if let textView = context.coordinator.textView {
            let targetWidth = max(320, scrollView.contentSize.width)
            if abs(textView.frame.width - targetWidth) > 1 {
                var frame = textView.frame
                frame.size.width = targetWidth
                textView.frame = frame
                textView.textContainer?.containerSize = NSSize(width: targetWidth, height: CGFloat.greatestFiniteMagnitude)
            }
        }
        if context.coordinator.loadedToken != reloadToken {
            context.coordinator.load(rtfBase64: rtfBase64, fallbackText: fallbackText, token: reloadToken)
        }
    }

    final class Coordinator {
        weak var textView: NSTextView?
        var loadedToken: String = ""

        func load(rtfBase64: String?, fallbackText: String, token: String) {
            guard let textView, let storage = textView.textStorage else { return }
            let attributed: NSAttributedString
            if let rtfBase64, let decoded = EvidenceDocumentRenderer.decodeRTF(rtfBase64), decoded.length > 0 {
                attributed = decoded
            } else {
                attributed = EvidenceDocumentRenderer.plainAttributed(fallbackText)
            }
            storage.beginEditing()
            storage.setAttributedString(attributed)
            storage.endEditing()
            loadedToken = token
            textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        }
    }
}
