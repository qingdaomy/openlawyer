import XCTest
@testable import OpenLawyerCore

final class PrivacyAndSourceTests: XCTestCase {
    func testPrivacyGateRedactsCompaniesIDsPhonesEmailsAndRestores() {
        let input = """
        原告：青岛甲乙商业保理有限公司（简称甲乙保理）于2019年与青岛丙丁重工有限公司签订合同。
        负责人张某（身份证号 370202199001011234，手机 13800138000，邮箱 zhang@example.com，银行卡 6222021234567890123）。
        """
        let result = PrivacyGate.redact(input)
        XCTAssertFalse(result.text.contains("青岛甲乙商业保理有限公司"))
        XCTAssertFalse(result.text.contains("青岛丙丁重工有限公司"))
        XCTAssertFalse(result.text.contains("370202199001011234"))
        XCTAssertFalse(result.text.contains("13800138000"))
        XCTAssertFalse(result.text.contains("zhang@example.com"))
        XCTAssertFalse(result.text.contains("6222021234567890123"))
        XCTAssertTrue(result.text.contains("主体"))
        XCTAssertGreaterThanOrEqual(result.mapping.count, 5)
        let restored = PrivacyGate.restore(result.text, mapping: result.mapping)
        XCTAssertTrue(restored.contains("青岛甲乙商业保理有限公司"))
        XCTAssertTrue(restored.contains("370202199001011234"))
        XCTAssertTrue(restored.contains("13800138000"))
        XCTAssertTrue(restored.contains("zhang@example.com"))
    }

    func testPrivacyGateExtraSensitiveNames() {
        let input = "被告张三于2024年3月1日付款；张三辩称已经履行。"
        let result = PrivacyGate.redact(input, extraSensitive: ["张三"])
        XCTAssertFalse(result.text.contains("张三"))
        XCTAssertTrue(result.text.contains("主体A"))
        XCTAssertEqual(PrivacyGate.restore(result.text, mapping: result.mapping), input)
    }

    func testLegalSourceSnapshotExtractsLawsCasesAndDeclaration() {
        let text = """
        根据《民法典》第五百六十三条及《中华人民共和国民事诉讼法》第一百七十一条，
        参照（2021）最高法民申1234号裁定与（2021）鲁02民终12345号判决，本院认为……
        """
        let snapshot = LegalSourceSnapshot.extract(from: text)
        XCTAssertEqual(snapshot.laws.count, 2)
        XCTAssertEqual(snapshot.cases.count, 2)
        XCTAssertTrue(snapshot.declaration.contains("法源与案例来源声明"))
        XCTAssertTrue(snapshot.declaration.contains("《民法典》第五百六十三条"))
        XCTAssertTrue(snapshot.declaration.contains("（2021）最高法民申1234号"))
        XCTAssertTrue(snapshot.declaration.contains("待"))
        let lawsJSON = snapshot.lawsJSON()
        XCTAssertTrue(lawsJSON.contains("民法典"))
        XCTAssertTrue(snapshot.casesJSON().contains("12345"))
    }
}
