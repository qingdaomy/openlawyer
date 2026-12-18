import Foundation

public extension Notification.Name {
    static let openLawyerAvatarChanged = Notification.Name("OpenLawyerAvatarChanged")
}

/// 律师头像在本机的统一文件位置，Mac 与 Hub 共用。
public enum ProfileAvatarStore {
    public static var url: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/avatar.png")
    }

    public static func loadData() -> Data? {
        try? Data(contentsOf: url)
    }

    @discardableResult
    public static func save(data: Data) -> Bool {
        let file = url
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: file, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

public struct AvatarUploadRequest: Codable, Sendable {
    public let imageBase64: String

    public init(imageBase64: String) {
        self.imageBase64 = imageBase64
    }
}
