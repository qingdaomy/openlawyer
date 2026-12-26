import Foundation
import CryptoKit

/// 本地 `.lawmap` 加密映射仓库：把脱敏代号 -> 原文映射以 AES-GCM 加密落盘，避免明文真名散落在 JSON 中。
public enum LawMapVault {
    public enum VaultError: Error, LocalizedError {
        case invalidKey
        case sealFailed
        case openFailed

        public var errorDescription: String? {
            switch self {
            case .invalidKey: return "lawmap 密钥格式不正确"
            case .sealFailed: return "lawmap 加密失败"
            case .openFailed: return "lawmap 解密失败（密钥不匹配或文件损坏）"
            }
        }
    }

    public static func generateKey() -> Data {
        SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    public static func loadOrCreateKey(at url: URL) throws -> Data {
        if let data = try? Data(contentsOf: url), data.count == 32 { return data }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let key = generateKey()
        try key.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        return key
    }

    public static func seal(_ mapping: [String: String], key: Data) throws -> Data {
        guard key.count == 32 else { throw VaultError.invalidKey }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let plain = try? encoder.encode(mapping) else { throw VaultError.sealFailed }
        let symmetric = SymmetricKey(data: key)
        let sealed = try AES.GCM.seal(plain, using: symmetric)
        guard let combined = sealed.combined else { throw VaultError.sealFailed }
        return combined
    }

    public static func open(_ data: Data, key: Data) throws -> [String: String] {
        guard key.count == 32 else { throw VaultError.invalidKey }
        do {
            let box = try AES.GCM.SealedBox(combined: data)
            let plain = try AES.GCM.open(box, using: SymmetricKey(data: key))
            return try JSONDecoder().decode([String: String].self, from: plain)
        } catch {
            throw VaultError.openFailed
        }
    }

    public static func write(_ mapping: [String: String], to url: URL, key: Data) throws {
        let data = try seal(mapping, key: key)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    public static func read(from url: URL, key: Data) throws -> [String: String] {
        let data = try Data(contentsOf: url)
        return try open(data, key: key)
    }
}
