import Foundation

public struct SocialBinding: Codable, Identifiable, Hashable, Sendable {
    public var platform: String
    public var handle: String
    public var boundAt: Date

    public var id: String { platform }

    public init(platform: String, handle: String, boundAt: Date = Date()) {
        self.platform = platform
        self.handle = handle
        self.boundAt = boundAt
    }
}

public enum SocialBindingStore {
    private static let key = "openlawyer.social_bindings"

    public static func all() -> [String: SocialBinding] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let value = try? JSONDecoder().decode([String: SocialBinding].self, from: data) else {
            return [:]
        }
        return value
    }

    public static func set(_ binding: SocialBinding) {
        var current = all()
        current[binding.platform] = binding
        save(current)
    }

    public static func remove(_ platform: String) {
        var current = all()
        current.removeValue(forKey: platform)
        save(current)
    }

    private static func save(_ value: [String: SocialBinding]) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
