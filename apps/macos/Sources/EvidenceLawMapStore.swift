import Foundation
import OpenLawyerCore

/// 本地 `.lawmap` 加密映射存储：脱敏代号 -> 原文映射只以 AES-GCM 加密文件保存，不写入阅卷 JSON 明文。
enum EvidenceLawMapStore {
    static var rootURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/lawmaps", isDirectory: true)
    }

    static var keyURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/lawmap.key")
    }

    static func fileURL(recordID: String) -> URL {
        rootURL.appendingPathComponent("\(recordID).lawmap")
    }

    @discardableResult
    static func save(_ mapping: [String: String], recordID: String) -> String? {
        guard !mapping.isEmpty else { return nil }
        do {
            let key = try LawMapVault.loadOrCreateKey(at: keyURL)
            let url = fileURL(recordID: recordID)
            try LawMapVault.write(mapping, to: url, key: key)
            return url.lastPathComponent
        } catch {
            return nil
        }
    }

    static func load(recordID: String, fileName: String? = nil) -> [String: String]? {
        do {
            let key = try LawMapVault.loadOrCreateKey(at: keyURL)
            let name = fileName ?? "\(recordID).lawmap"
            let url = rootURL.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return try LawMapVault.read(from: url, key: key)
        } catch {
            return nil
        }
    }
}
