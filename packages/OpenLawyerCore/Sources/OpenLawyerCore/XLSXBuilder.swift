import Foundation

/// 纯 Swift 的无压缩 XLSX 生成器（OpenXML + ZIP store），不依赖第三方库，供证据总台账导出使用。
public enum XLSXStyle: Sendable {
    case normal
    case header
    case wrap
    case warn
    case ok
    case muted
}

public struct XLSXCell: Sendable {
    public var text: String
    public var style: XLSXStyle

    public init(_ text: String, style: XLSXStyle = .normal) {
        self.text = text
        self.style = style
    }
}

public struct XLSXSheet: Sendable {
    public var name: String
    public var columns: [String]
    public var rows: [[XLSXCell]]
    public var columnWidths: [Double]

    public init(name: String, columns: [String], rows: [[XLSXCell]], columnWidths: [Double] = []) {
        self.name = name
        self.columns = columns
        self.rows = rows
        self.columnWidths = columnWidths
    }
}

public enum XLSXBuilder {
    public static func build(sheets: [XLSXSheet]) -> Data? {
        guard !sheets.isEmpty else { return nil }
        let cleanSheets = sheets.enumerated().map { index, sheet -> XLSXSheet in
            var copy = sheet
            copy.name = safeSheetName(sheet.name, fallback: "Sheet\(index + 1)")
            return copy
        }
        var entries: [(String, Data)] = []
        func add(_ path: String, _ xml: String) {
            entries.append((path, Data(xml.utf8)))
        }
        var sheetsXML = ""
        for (idx, sheet) in cleanSheets.enumerated() {
            sheetsXML += "<sheet name=\"\(xmlEscape(sheet.name))\" sheetId=\"\(idx + 1)\" r:id=\"rId\(idx + 1)\"/>"
        }
        add("[Content_Types].xml", contentTypesXML(sheetCount: cleanSheets.count))
        add("_rels/.rels", rootRelsXML())
        add("xl/workbook.xml", workbookXML(sheetsXML: sheetsXML))
        add("xl/_rels/workbook.xml.rels", workbookRelsXML(sheetCount: cleanSheets.count))
        add("xl/styles.xml", stylesXML())
        for (idx, sheet) in cleanSheets.enumerated() {
            add("xl/worksheets/sheet\(idx + 1).xml", worksheetXML(sheet))
        }
        return zipStore(entries: entries)
    }

    private static func sheetIndex(of sheet: XLSXSheet, in sheets: [XLSXSheet]) -> Int {
        sheets.firstIndex(where: { $0.name == sheet.name }) ?? 0
    }

    private static func safeSheetName(_ raw: String, fallback: String) -> String {
        let invalid = CharacterSet(charactersIn: "[]:*?/\\")
        var name = raw.components(separatedBy: invalid).joined()
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { name = fallback }
        return String(name.prefix(31))
    }

    private static func xmlEscape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
            .replacingOccurrences(of: "\u{000C}", with: "")
    }

    private static func contentTypesXML(sheetCount: Int) -> String {
        var xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="xml" ContentType="application/xml"/>
        <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
        <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
        """
        for i in 1...max(1, sheetCount) {
            xml += "<Override PartName=\"/xl/worksheets/sheet\(i).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        xml += "</Types>"
        return xml
    }

    private static func rootRelsXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
        </Relationships>
        """
    }

    private static func workbookXML(sheetsXML: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <sheets>\(sheetsXML)</sheets>
        </workbook>
        """
    }

    private static func workbookRelsXML(sheetCount: Int) -> String {
        var xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        """
        for i in 1...max(1, sheetCount) {
            xml += "<Relationship Id=\"rId\(i)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(i).xml\"/>"
        }
        xml += "<Relationship Id=\"rId\(sheetCount + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        xml += "</Relationships>"
        return xml
    }

    private static func stylesXML() -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
        <fonts count="3">
          <font><sz val="10"/><name val="PingFang SC"/></font>
          <font><b/><sz val="10"/><color rgb="FFFFFFFF"/><name val="PingFang SC"/></font>
          <font><b/><sz val="10"/><color rgb="FF1F2937"/><name val="PingFang SC"/></font>
        </fonts>
        <fills count="5">
          <fill><patternFill patternType="none"/></fill>
          <fill><patternFill patternType="gray125"/></fill>
          <fill><patternFill patternType="solid"><fgColor rgb="FF334155"/><bgColor indexed="64"/></patternFill></fill>
          <fill><patternFill patternType="solid"><fgColor rgb="FFFFF3B0"/><bgColor indexed="64"/></patternFill></fill>
          <fill><patternFill patternType="solid"><fgColor rgb="FFDCFCE7"/><bgColor indexed="64"/></patternFill></fill>
        </fills>
        <borders count="2">
          <border><left/><right/><top/><bottom/><diagonal/></border>
          <border><left style="thin"><color rgb="FFD1D5DB"/></left><right style="thin"><color rgb="FFD1D5DB"/></right><top style="thin"><color rgb="FFD1D5DB"/></top><bottom style="thin"><color rgb="FFD1D5DB"/></bottom><diagonal/></border>
        </borders>
        <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
        <cellXfs count="6">
          <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>
          <xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>
          <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>
          <xf numFmtId="0" fontId="2" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>
          <xf numFmtId="0" fontId="2" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>
          <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>
        </cellXfs>
        <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
        </styleSheet>
        """
    }

    private static func styleIndex(_ style: XLSXStyle) -> Int {
        switch style {
        case .normal: return 0
        case .header: return 1
        case .wrap: return 2
        case .warn: return 3
        case .ok: return 4
        case .muted: return 5
        }
    }

    private static func columnName(_ index: Int) -> String {
        var n = index + 1
        var result = ""
        while n > 0 {
            let rem = (n - 1) % 26
            result = String(UnicodeScalar(65 + rem)!) + result
            n = (n - 1) / 26
        }
        return result
    }

    private static func worksheetXML(_ sheet: XLSXSheet) -> String {
        var xml = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
        <sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>
        """
        if !sheet.columnWidths.isEmpty {
            xml += "<cols>"
            for (idx, width) in sheet.columnWidths.enumerated() {
                xml += "<col min=\"\(idx + 1)\" max=\"\(idx + 1)\" width=\"\(width)\" customWidth=\"1\"/>"
            }
            xml += "</cols>"
        }
        xml += "<sheetData>"
        let allRows: [[XLSXCell]] = [sheet.columns.map { XLSXCell($0, style: .header) }] + sheet.rows
        for (rowIndex, row) in allRows.enumerated() {
            let rowNum = rowIndex + 1
            xml += "<row r=\"\(rowNum)\">"
            for (colIndex, cell) in row.enumerated() {
                let ref = "\(columnName(colIndex))\(rowNum)"
                let style = styleIndex(cell.style)
                let text = xmlEscape(cell.text)
                xml += "<c r=\"\(ref)\" s=\"\(style)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(text)</t></is></c>"
            }
            xml += "</row>"
        }
        xml += "</sheetData></worksheet>"
        return xml
    }

    // MARK: - Minimal ZIP store writer

    private static func zipStore(entries: [(String, Data)]) -> Data {
        var output = Data()
        var central = Data()
        func appendUInt16(_ value: UInt16, to data: inout Data) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        func appendUInt32(_ value: UInt32, to data: inout Data) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        for (name, data) in entries {
            let nameData = Data(name.utf8)
            let crc = crc32(data)
            let offset = UInt32(output.count)
            appendUInt32(0x04034b50, to: &output)
            appendUInt16(20, to: &output)
            appendUInt16(0x0800, to: &output)
            appendUInt16(0, to: &output)
            appendUInt16(0, to: &output)
            appendUInt16(0x0021, to: &output)
            appendUInt32(crc, to: &output)
            appendUInt32(UInt32(data.count), to: &output)
            appendUInt32(UInt32(data.count), to: &output)
            appendUInt16(UInt16(nameData.count), to: &output)
            appendUInt16(0, to: &output)
            output.append(nameData)
            output.append(data)

            appendUInt32(0x02014b50, to: &central)
            appendUInt16(20, to: &central)
            appendUInt16(20, to: &central)
            appendUInt16(0x0800, to: &central)
            appendUInt16(0, to: &central)
            appendUInt16(0, to: &central)
            appendUInt16(0x0021, to: &central)
            appendUInt32(crc, to: &central)
            appendUInt32(UInt32(data.count), to: &central)
            appendUInt32(UInt32(data.count), to: &central)
            appendUInt16(UInt16(nameData.count), to: &central)
            appendUInt16(0, to: &central)
            appendUInt16(0, to: &central)
            appendUInt16(0, to: &central)
            appendUInt16(0, to: &central)
            appendUInt32(0, to: &central)
            appendUInt32(offset, to: &central)
            central.append(nameData)
        }
        let centralOffset = UInt32(output.count)
        output.append(central)
        appendUInt32(0x06054b50, to: &output)
        appendUInt16(0, to: &output)
        appendUInt16(0, to: &output)
        appendUInt16(UInt16(entries.count), to: &output)
        appendUInt16(UInt16(entries.count), to: &output)
        appendUInt32(UInt32(central.count), to: &output)
        appendUInt32(centralOffset, to: &output)
        appendUInt16(0, to: &output)
        return output
    }

    private static let crcTable: [UInt32] = {
        var table = [UInt32](repeating: 0, count: 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            table[i] = c
        }
        return table
    }()

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }
}
