import Foundation

enum VideoBrandingStore {
    static var intro: String {
        UserDefaults.standard.string(forKey: "openlawyer.video_intro") ?? ""
    }

    static var outro: String {
        UserDefaults.standard.string(forKey: "openlawyer.video_outro") ?? ""
    }

    static func save(intro: String, outro: String) {
        UserDefaults.standard.set(intro, forKey: "openlawyer.video_intro")
        UserDefaults.standard.set(outro, forKey: "openlawyer.video_outro")
    }
}
