import Foundation
import CryptoKit

/// 本地证据解析/OCR 文本缓存：同一文件路径、大小与修改时间不变时复用读取结果，避免重复 OCR。
enum EvidenceTextCache {
    private struct Payload: Codable {
        var text: String
        var truncated: Bool
    }

    private static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/evidence_text_cache", isDirectory: true)
    }

    private static func key(for url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let mtime = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
        let size = values?.fileSize ?? 0
        let payload = "v2|\(url.standardizedFileURL.path)|\(size)|\(mtime)"
        return SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func fileURL(for url: URL) -> URL {
        directory.appendingPathComponent(key(for: url)).json
    }

    static func load(url: URL) -> (text: String, truncated: Bool)? {
        let file = fileURL(for: url)
        guard let data = try? Data(contentsOf: file),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              !payload.text.isEmpty else { return nil }
        return (payload.text, payload.truncated)
    }

    static func save(url: URL, text: String, truncated: Bool) {
        guard !text.isEmpty else { return }
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(Payload(text: text, truncated: truncated))
            try data.write(to: fileURL(for: url), options: .atomic)
        } catch {
            // 缓存失败不影响本次阅卷
        }
    }
}

private extension URL {
    var json: URL { appendingPathExtension("json") }
}
