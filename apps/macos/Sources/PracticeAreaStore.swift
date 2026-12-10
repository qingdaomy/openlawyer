import Foundation

enum PracticeAreaStore {
    static let key = "openlawyer.practice_areas"

    static let all = [
        "劳动纠纷", "婚姻家事", "公司商事", "刑事辩护",
        "知识产权", "房产纠纷", "债权债务", "交通事故",
        "继承", "行政诉讼", "企业顾问", "合规"
    ]

    static func load() -> Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    static func save(_ areas: Set<String>) {
        UserDefaults.standard.set(Array(areas).sorted(), forKey: key)
    }
}
