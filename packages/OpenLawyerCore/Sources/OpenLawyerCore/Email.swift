import Foundation

public struct EmailAccount: Codable, Sendable {
    public var address: String
    public var displayName: String
    public var smtpHost: String
    public var smtpPort: Int
    public var username: String
    public var password: String
    public var useSSL: Bool
    public var boundAt: Date

    public init(
        address: String = "",
        displayName: String = "",
        smtpHost: String = "",
        smtpPort: Int = 465,
        username: String = "",
        password: String = "",
        useSSL: Bool = true,
        boundAt: Date = Date()
    ) {
        self.address = address
        self.displayName = displayName
        self.smtpHost = smtpHost
        self.smtpPort = smtpPort
        self.username = username
        self.password = password
        self.useSSL = useSSL
        self.boundAt = boundAt
    }

    public var isValid: Bool {
        address.contains("@")
        && !smtpHost.isEmpty
        && !username.isEmpty
        && !password.isEmpty
    }
}

public enum EmailAccountStore {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = base.appendingPathComponent("OpenLawyer", isDirectory: true)
        return directory.appendingPathComponent("email.json")
    }

    public static func load() -> EmailAccount? {
        guard let data = try? Data(contentsOf: fileURL),
              let account = try? JSONDecoder().decode(EmailAccount.self, from: data) else {
            return nil
        }
        return account
    }

    public static func save(_ account: EmailAccount) {
        let url = fileURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        guard let data = try? JSONEncoder().encode(account) else { return }
        try? data.write(to: url)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public static func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

public struct ClientActivity: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var contactId: String
    public var kind: String
    public var title: String
    public var detail: String
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        contactId: String,
        kind: String = "note",
        title: String,
        detail: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.contactId = contactId
        self.kind = kind
        self.title = title
        self.detail = detail
        self.createdAt = createdAt
    }
}
