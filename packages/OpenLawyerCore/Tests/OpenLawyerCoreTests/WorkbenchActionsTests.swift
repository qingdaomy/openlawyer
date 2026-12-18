import XCTest
@testable import OpenLawyerCore

final class WorkbenchActionsTests: XCTestCase {
    func testStructuredWorkbenchFlow() throws {
        let store = try Store.inMemory()

        let add = WorkbenchActions.handle(
            text: "新增客户李总，某某科技公司，企业顾问，每 30 天维护一次",
            store: store
        )
        XCTAssertEqual(add?.assistantId, "client")
        let contact = try XCTUnwrap(try store.contacts().first)
        XCTAssertEqual(contact.name, "李总")
        XCTAssertEqual(contact.company, "某某科技公司")
        XCTAssertEqual(contact.stage, "长期维护")
        XCTAssertEqual(contact.followupCycleDays, 30)
        XCTAssertEqual(contact.tags, "企业顾问")

        let cycle = WorkbenchActions.handle(text: "把李总的维护周期改成 15 天", store: store)
        XCTAssertNotNil(cycle)
        var updated = try XCTUnwrap(try store.contact(id: contact.id))
        XCTAssertEqual(updated.followupCycleDays, 15)

        let record = WorkbenchActions.handle(text: "记录联系李总：沟通了顾问合同续签", store: store)
        XCTAssertNotNil(record)
        updated = try XCTUnwrap(try store.contact(id: contact.id))
        XCTAssertNotNil(updated.lastContactAt)
        let expected = Calendar.current.date(byAdding: .day, value: 15, to: updated.lastContactAt!)
        XCTAssertEqual(updated.nextFollowupAt!.timeIntervalSince1970, expected!.timeIntervalSince1970, accuracy: 1)

        let matterOutcome = WorkbenchActions.handle(text: "给李总新建事项 年度法律顾问", store: store)
        XCTAssertNotNil(matterOutcome)
        let matter = try XCTUnwrap(try store.matters().first)
        XCTAssertEqual(matter.contactId, contact.id)
        XCTAssertEqual(matter.title, "年度法律顾问")

        let eventOutcome = WorkbenchActions.handle(text: "明天上午10点和李总面谈顾问合同", store: store)
        XCTAssertEqual(eventOutcome?.assistantId, "schedule")
        let event = try XCTUnwrap(try store.events().first)
        XCTAssertEqual(event.contactId, contact.id)
        XCTAssertEqual(Calendar.current.component(.hour, from: event.start), 10)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date())!
        XCTAssertTrue(Calendar.current.isDate(event.start, inSameDayAs: tomorrow))

        let cnOutcome = WorkbenchActions.handle(text: "后天下午三点半提醒我跟李总沟通", store: store)
        XCTAssertNotNil(cnOutcome)
        let cnEvent = try XCTUnwrap(try store.events().first { $0.title != event.title })
        XCTAssertEqual(Calendar.current.component(.hour, from: cnEvent.start), 15)
        XCTAssertEqual(Calendar.current.component(.minute, from: cnEvent.start), 30)
        XCTAssertFalse(cnEvent.title.contains("三点"))

        XCTAssertNil(WorkbenchActions.handle(text: "上午10点写一条视频文案", store: store))
    }


    func testDailyAffairsUpdateContactAndCourtSchedule() throws {
        let store = try Store.inMemory()
        XCTAssertNotNil(WorkbenchActions.handle(text: "新增客户张伟，某某科技公司，每 30 天维护", store: store))
        let contact = try XCTUnwrap(try store.contacts().first)

        let phone = WorkbenchActions.handle(text: "把张伟的电话改成 13800138000", store: store)
        XCTAssertEqual(phone?.assistantId, "client")
        var updated = try XCTUnwrap(try store.contact(id: contact.id))
        XCTAssertEqual(updated.phone, "13800138000")

        let email = WorkbenchActions.handle(text: "张伟的邮箱改为 zhang@example.com", store: store)
        XCTAssertNotNil(email)
        updated = try XCTUnwrap(try store.contact(id: contact.id))
        XCTAssertEqual(updated.email, "zhang@example.com")

        let court = WorkbenchActions.handle(text: "明天下午三点去法院提交材料", store: store)
        XCTAssertEqual(court?.assistantId, "schedule")
        let event = try XCTUnwrap(try store.events().first)
        XCTAssertEqual(Calendar.current.component(.hour, from: event.start), 15)
        XCTAssertTrue(event.title.contains("法院"))
    }

    func testClientFollowupCycleDefaults() throws {
        let store = try Store.inMemory()
        let outcome = WorkbenchActions.handle(text: "新建客户王女士 合同纠纷 在办 每7天维护", store: store)
        XCTAssertNotNil(outcome)
        let contact = try XCTUnwrap(try store.contacts().first)
        XCTAssertEqual(contact.followupCycleDays, 7)
        XCTAssertEqual(contact.stage, "在办")
    }
}
