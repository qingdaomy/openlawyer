import Foundation
import Security

public enum Keychain {    private static let service = "com.openlawyer.app"

    @discardableResult
    public static func set(_ value: String, for key: String) -> Bool {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)

        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    public static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public static func delete(_ key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
    }
}

/// Hub 配对令牌保存在 0600 权限的本地文件里。
/// 它是可随时吊销的局域网配对令牌，不是用户密码；放在文件里可以避免
/// 每次重签名后触发钥匙串授权弹窗。
public enum HubTokenStore {
    public static func token() -> String {
        let fileManager = FileManager.default
        let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = base.appendingPathComponent("OpenLawyer", isDirectory: true)
        let file = directory.appendingPathComponent("hub.token")

        if let data = try? Data(contentsOf: file),
           let value = String(data: data, encoding: .utf8),
           !value.isEmpty {
            return value
        }

        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let value = UUID().uuidString
        try? Data(value.utf8).write(to: file)
        try? fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return value
    }
}
