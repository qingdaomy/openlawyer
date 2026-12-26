import Foundation

/// 生成《案件提纲.docx》：包含材料目录、证据总台账摘要、黄色底纹冲突/缺口/待核实事项、时间线、分类索引与法源核验。
public enum CaseBriefDOCXBuilder {
    public static func build(
        title: String,
        caseTypeTitle: String,
        ledger: EvidenceLedger,
        legalSnapshot: LegalSourceSnapshot? = nil,
        checklist: ChecklistCoverageReport? = nil,
        lawyerName: String = "",
        firmName: String = ""
    ) -> Data? {
        var sectionNumber = 0
        func numberedHeading(_ title: String) -> String {
            sectionNumber += 1
            let numerals = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二"]
            let n = numerals[min(sectionNumber, numerals.count - 1)]
            return headingParagraph("\(n)、\(title)")
        }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "案件提纲" : title
        var bodyXML = titleParagraph(cleanTitle)
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "zh_CN")
        dateFormatter.dateFormat = "yyyy年M月d日"
        let meta = [
            "案件类型：\(caseTypeTitle)",
            lawyerName.isEmpty ? nil : "律师：\(lawyerName)",
            firmName.isEmpty ? nil : "律所：\(firmName)",
            "生成日期：\(dateFormatter.string(from: Date()))"
        ].compactMap { $0 }.joined(separator: " · ")
        bodyXML += paragraphXML(meta, bold: false, highlight: false, center: true)

        // V2+ 差异说明必须置顶
        if let incremental = ledger.audit.incremental {
            bodyXML += numberedHeading("本次更新与前版差异说明（置顶）")
            bodyXML += bullet("增量概述：\(incremental.summary)；新增切片 \(incremental.addedChunkCount) 条。")
            if !incremental.addedFiles.isEmpty { bodyXML += bullet("新增材料：" + incremental.addedFiles.joined(separator: "、")) }
            if !incremental.changedFiles.isEmpty { bodyXML += bullet("变更材料：" + incremental.changedFiles.joined(separator: "、")) }
            if !incremental.removedFiles.isEmpty { bodyXML += bullet("移除材料：" + incremental.removedFiles.joined(separator: "、")) }
            if !incremental.unchangedFiles.isEmpty { bodyXML += bullet("未变材料：" + incremental.unchangedFiles.joined(separator: "、")) }
        }

        // 案件概览
        bodyXML += numberedHeading("案件概览与材料目录")
        bodyXML += bullet("材料文件 \(ledger.files.count) 个；L2 原文切片 \(ledger.chunks.count) 条；入库字数 \(ledger.totalChars) 字。")
        bodyXML += bullet("证据对账覆盖率 \(ledger.audit.coveragePercent)%（\(ledger.audit.verifiedItems)/\(ledger.audit.totalReportItems)）；待核实 \(ledger.audit.pendingVerificationCount) 处。")
        bodyXML += bullet("本地脱敏：\(ledger.privacyRedacted ? "已开启（\(ledger.redactionCount) 项）" : "未开启")")
        if let diff = ledger.audit.incremental {
            bodyXML += bullet("增量补卷：\(diff.summary)")
        }
        for file in ledger.files {
            bodyXML += bullet("\(file.order). \(file.name)（\(file.pageCount) 页 / \(file.chunkCount) 条切片 / \(file.charCount) 字）")
        }
        if !ledger.facts.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            bodyXML += numberedHeading("案情说明")
            bodyXML += paragraphXML(ledger.facts, bold: false, highlight: false)
        }

        // 三、重点风险（黄色底纹）
        bodyXML += numberedHeading("冲突 / 缺口 / 待核实事项（黄色底纹重点核对）")
        let risky = ledger.audit.items.filter { $0.highlight || !$0.verifiedInSource }
        if risky.isEmpty && ledger.audit.warnings.isEmpty && ledger.audit.pendingVerificationCount == 0 {
            bodyXML += bullet("暂未发现冲突、缺口或待核实事项；仍请结合原件复核。")
        } else {
            for warning in ledger.audit.warnings {
                bodyXML += highlightedParagraph("【风险】\(warning)")
            }
            for item in risky {
                let coordinate = item.coordinate.isEmpty ? "坐标待核验" : item.coordinate
                highlightedParagraph("【\(item.id)】\(item.name)｜\(coordinate)｜\(item.risk.isEmpty ? "需核对原件" : item.risk)")
                bodyXML += highlightedParagraph("")
            }
        }

        // 四、证据总台账摘要
        bodyXML += numberedHeading("证据总台账摘要")
        for item in ledger.audit.items {
            let coordinate = item.coordinate.isEmpty ? "坐标待核验" : item.coordinate
            let text = "【\(item.id)】\(item.name)（\(item.evidenceType.isEmpty ? item.source : item.evidenceType)）｜坐标：\(coordinate)｜证明目的：\(item.purpose.isEmpty ? "待核实" : item.purpose)｜质证/风险：\(item.risk.isEmpty ? "待核实" : item.risk)"
            bodyXML += paragraphXML(text, bold: false, highlight: item.highlight || !item.verifiedInSource)
        }

        // 五、关键时间线
        bodyXML += numberedHeading("关键时间线")
        if ledger.timeline.isEmpty {
            bodyXML += bullet("未识别到明确日期节点，请结合原文核对。")
        } else {
            for item in ledger.timeline.prefix(60) {
                bodyXML += bullet("\(item.dateText)｜\(item.event)｜\(item.coordinate)")
            }
        }

        // 六、分类证据索引
        bodyXML += numberedHeading("分类证据索引（L1）")
        for item in ledger.indexItems {
            bodyXML += bullet("[\(item.id)] \(item.category)：\(item.fileNames.joined(separator: "、"))（\(item.chunkIDs.count) 条 / \(item.charCount) 字）")
        }

        // 案由要件 Checklist 覆盖率
        if let checklist {
            bodyXML += numberedHeading("案由要件 Checklist 覆盖率（\(checklist.causeName)）")
            bodyXML += paragraphXML("\(checklist.summary)（覆盖率 \(checklist.coveragePercent)%）", bold: false, highlight: !checklist.uncoveredElements.isEmpty)
            for item in checklist.elements {
                let marker = item.covered ? "已覆盖" : "未覆盖"
                let coords = item.coordinates.isEmpty ? "" : "；坐标：" + item.coordinates.prefix(2).joined(separator: "；")
                bodyXML += paragraphXML("【\(marker)】\(item.element)（命中关键词：\(item.matchedKeywords.joined(separator: "、"))\(coords)）", bold: false, highlight: !item.covered)
            }
        }

        // 法源与案例来源核验
        bodyXML += numberedHeading("法源与案例来源核验")
        if let snapshot = legalSnapshot, !snapshot.items.isEmpty {
            for item in snapshot.items {
                let level = item.sourceLevel.isEmpty ? "" : "｜\(item.sourceLevel)"
                let validity = item.validity.isEmpty ? "" : "｜\(item.validity)"
                bodyXML += paragraphXML("\(item.citation)【\(item.verificationStatus)】\(level)\(validity)", bold: false, highlight: !item.verificationStatus.contains("已核验"))
            }
            bodyXML += paragraphXML(snapshot.declaration, bold: false, highlight: false)
        } else {
            bodyXML += bullet("未识别到法条或案号引用。")
        }

        // 八、律师复核提示
        bodyXML += numberedHeading("律师复核提示")
        bodyXML += bullet("本提纲由本地证据总分账与阅卷结果自动生成，仅作为律师阅卷校对辅助，不替代原件核对与独立执业判断。")
        bodyXML += bullet("黄色底纹为冲突、缺口、未定位或待核实事项，请逐项核对原件与证据链。")
        bodyXML += bullet("提交法院/仲裁机构前，请人工复核全部事实、金额、页码与法条现行有效性。")

        let documentXML = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:body>\(bodyXML)<w:sectPr><w:pgSz w:w=\"11906\" w:h=\"16838\"/><w:pgMar w:top=\"1440\" w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\"/></w:sectPr></w:body></w:document>"

        let files: [(String, String)] = [
            ("[Content_Types].xml", contentTypesXML),
            ("_rels/.rels", rootRelsXML),
            ("word/document.xml", documentXML),
            ("word/styles.xml", stylesXML),
            ("word/_rels/document.xml.rels", relsXML),
            ("docProps/core.xml", coreXML(title: cleanTitle)),
            ("docProps/app.xml", appXML)
        ]
        return zip(entries: files.map { ($0.0, Data($0.1.utf8)) })
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func titleParagraph(_ text: String) -> String {
        "<w:p><w:pPr><w:jc w:val=\"center\"/><w:spacing w:after=\"240\"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii=\"SimSun\" w:hAnsi=\"SimSun\" w:eastAsia=\"宋体\"/><w:b/><w:sz w:val=\"44\"/></w:rPr><w:t xml:space=\"preserve\">\(escape(text))</w:t></w:r></w:p>"
    }

    private static func headingParagraph(_ text: String) -> String {
        "<w:p><w:pPr><w:spacing w:before=\"240\" w:after=\"120\"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii=\"SimSun\" w:hAnsi=\"SimSun\" w:eastAsia=\"宋体\"/><w:b/><w:sz w:val=\"32\"/></w:rPr><w:t xml:space=\"preserve\">\(escape(text))</w:t></w:r></w:p>"
    }

    private static func paragraphXML(_ text: String, bold: Bool, highlight: Bool, center: Bool = false) -> String {
        let highlightXML = highlight ? "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"FFF3B0\"/><w:highlight w:val=\"yellow\"/>" : ""
        let boldXML = bold ? "<w:b/>" : ""
        let jc = center ? "<w:jc w:val=\"center\"/>" : ""
        return "<w:p><w:pPr>\(jc)<w:spacing w:after=\"100\" w:line=\"360\" w:lineRule=\"auto\"/><w:ind w:firstLine=\"640\"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii=\"SimSun\" w:hAnsi=\"SimSun\" w:eastAsia=\"宋体\"/>\(boldXML)\(highlightXML)<w:sz w:val=\"32\"/></w:rPr><w:t xml:space=\"preserve\">\(escape(text))</w:t></w:r></w:p>"
    }

    private static func bullet(_ text: String) -> String {
        "<w:p><w:pPr><w:spacing w:after=\"80\" w:line=\"340\" w:lineRule=\"auto\"/><w:ind w:left=\"420\" w:hanging=\"240\"/></w:pPr><w:r><w:rPr><w:rFonts w:ascii=\"SimSun\" w:hAnsi=\"SimSun\" w:eastAsia=\"宋体\"/><w:sz w:val=\"32\"/></w:rPr><w:t xml:space=\"preserve\">• \(escape(text))</w:t></w:r></w:p>"
    }

    private static func highlightedParagraph(_ text: String) -> String {
        paragraphXML(text, bold: false, highlight: true)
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

    private static let relsXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
    <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
    </Relationships>
    """

    private static let stylesXML = """
    <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
    <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
    <w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="SimSun" w:hAnsi="SimSun" w:eastAsia="宋体"/><w:sz w:val="32"/></w:rPr></w:rPrDefault></w:docDefaults>
    <w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/></w:style>
    </w:styles>
    """

    private static func coreXML(title: String) -> String {
        "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><cp:coreProperties xmlns:cp=\"http://schemas.openxmlformats.org/package/2006/metadata/core-properties\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>\(escape(title))</dc:title></cp:coreProperties>"
    }

    private static let appXML = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><Properties xmlns=\"http://schemas.openxmlformats.org/officeDocument/2006/extended-properties\"><Application>OpenLawyer</Application></Properties>"

    // MARK: - ZIP store (无压缩)

    private static func zip(entries: [(String, Data)]) -> Data {
        var output = Data()
        var central = Data()
        func u16(_ v: UInt16, _ d: inout Data) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        func u32(_ v: UInt32, _ d: inout Data) { var x = v.littleEndian; withUnsafeBytes(of: &x) { d.append(contentsOf: $0) } }
        for (name, data) in entries {
            let nameData = Data(name.utf8)
            let crc = crc32(data)
            let offset = UInt32(output.count)
            u32(0x04034b50, &output); u16(20, &output); u16(0x0800, &output); u16(0, &output); u16(0, &output); u16(0x0021, &output)
            u32(crc, &output); u32(UInt32(data.count), &output); u32(UInt32(data.count), &output)
            u16(UInt16(nameData.count), &output); u16(0, &output); output.append(nameData); output.append(data)
            u32(0x02014b50, &central); u16(20, &central); u16(20, &central); u16(0x0800, &central); u16(0, &central); u16(0, &central); u16(0x0021, &central)
            u32(crc, &central); u32(UInt32(data.count), &central); u32(UInt32(data.count), &central)
            u16(UInt16(nameData.count), &central); u16(0, &central); u16(0, &central); u16(0, &central); u16(0, &central); u32(0, &central); u32(offset, &central)
            central.append(nameData)
        }
        let centralOffset = UInt32(output.count)
        output.append(central)
        u32(0x06054b50, &output); u16(0, &output); u16(0, &output); u16(UInt16(entries.count), &output); u16(UInt16(entries.count), &output)
        u32(UInt32(central.count), &output); u32(centralOffset, &output); u16(0, &output)
        return output
    }

    private static let crcTable: [UInt32] = {
        var table = [UInt32](repeating: 0, count: 256)
        for i in 0..<256 {
            var c = UInt32(i)
            for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
            table[i] = c
        }
        return table
    }()

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data { crc = crcTable[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFFFFFF
    }
}
