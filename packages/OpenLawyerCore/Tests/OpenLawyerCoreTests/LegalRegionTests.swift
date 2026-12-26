import XCTest
@testable import OpenLawyerCore

final class LegalRegionTests: XCTestCase {
    func testSupportedImportablePlannedRegions() {
        XCTAssertEqual(LegalRegions.region(code: "cn").status, .supported)
        let importable = Set(LegalRegions.importable.map(\.code))
        for code in ["hk", "sg", "my", "th", "vn", "id", "ph", "jp", "kr", "ae", "us", "uk", "au"] {
            XCTAssertTrue(importable.contains(code), "缺少可导入法域：\(code)")
        }
        XCTAssertFalse(LegalRegions.planned.isEmpty)
        XCTAssertEqual(LegalRegions.region(code: "not-exist").code, "cn")
    }

    func testPromptRuleChinaVsHongKong() {
        let cn = LegalRegions.promptRule(code: "cn")
        XCTAssertTrue(cn.contains("中国大陆"))
        let hk = LegalRegions.promptRule(code: "hk")
        XCTAssertTrue(hk.contains("中国香港"))
        XCTAssertTrue(hk.contains("普通法"))
        XCTAssertTrue(hk.contains("不得默认适用中国大陆法律"))
        XCTAssertTrue(hk.contains("待核实"))
        XCTAssertTrue(hk.contains("当地执业律师"))
    }

    func testSnapshotExtractForHongKongAndEnglishCitations() {
        let text = "The contract is governed by Section 5 of the Sale of Goods Ordinance and [2021] HKCFA 12. 依据《中华人民共和国民法典》第五百六十三条。"
        let snapshot = LegalSourceSnapshot.extract(from: text, regionCode: "hk")
        XCTAssertEqual(snapshot.regionCode, "hk")
        XCTAssertEqual(snapshot.regionName, "中国香港特别行政区")
        XCTAssertTrue(snapshot.declaration.contains("适用法域：中国香港特别行政区"))
        XCTAssertTrue(snapshot.laws.contains { $0.citation.contains("Section 5") })
        XCTAssertTrue(snapshot.cases.contains { $0.citation.contains("HKCFA") || $0.citation.contains("2021") })

        let verified = LegalSourceSnapshot.verify(snapshot) { _, _ in nil }
        // 非中国大陆法域未命中本地法规库时保持待核验
        XCTAssertTrue(verified.laws.allSatisfy { !$0.verificationStatus.contains("已核验") })
    }

    func testEnglishCitationParseAndLookupContract() {
        let parsed = LegalSourceSnapshot.parseLawCitation("Section 5 of the Sale of Goods Ordinance")
        XCTAssertEqual(parsed.lawName, "Sale of Goods Ordinance")
        XCTAssertEqual(parsed.articleNo, "Section 5")
        let snapshot = LegalSourceSnapshot.extract(from: "Section 5 of the Sale of Goods Ordinance", regionCode: "hk")
        let verified = LegalSourceSnapshot.verify(snapshot) { lawName, articleNo in
            if lawName == "Sale of Goods Ordinance", articleNo == "Section 5" {
                return .init(lawName: lawName, articleNo: articleNo, text: "section text", status: "现行有效", sourceLevel: "L1 离线法规库（香港条例）", versionDate: "2024-01-01", validity: "现行有效")
            }
            return nil
        }
        XCTAssertEqual(verified.laws.first?.verificationStatus, "已核验 · 现行有效")
    }

    func testAppSettingsLegalRegionDefaultAndNormalization() {
        let settings = AppSettings()
        XCTAssertEqual(settings.effectiveLegalRegion, "cn")
        var hk = settings
        hk.legalRegion = "HK"
        XCTAssertEqual(hk.effectiveLegalRegion, "hk")
        hk.legalRegion = "invalid"
        XCTAssertEqual(hk.effectiveLegalRegion, "cn")
    }
}
