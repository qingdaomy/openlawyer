import Foundation

/// 面向律师的「工作文档」目录：只放交付物、合同、图片素材、视频和导出的文档，
/// 不混入数据库、模型 Key、浏览器登录态等服务与 Agent 内部数据。
enum WorkDocumentsFolder {
    private static var appSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer", isDirectory: true)
    }

    static var root: URL {
        appSupport.appendingPathComponent("工作文档", isDirectory: true)
    }

    static var exports: URL {
        root.appendingPathComponent("文档导出", isDirectory: true)
    }

    @discardableResult
    static func prepare() -> URL {
        let manager = FileManager.default
        try? manager.createDirectory(at: root, withIntermediateDirectories: true)
        try? manager.createDirectory(at: exports, withIntermediateDirectories: true)
        linkFolder(name: "交付物", target: appSupport.appendingPathComponent("deliverables", isDirectory: true))
        linkFolder(name: "合同", target: appSupport.appendingPathComponent("contracts", isDirectory: true))
        linkFolder(name: "图片与素材", target: appSupport.appendingPathComponent("media", isDirectory: true))
        linkFolder(name: "视频", target: appSupport.appendingPathComponent("videos", isDirectory: true))
        return root
    }

    private static func linkFolder(name: String, target: URL) {
        let manager = FileManager.default
        let linkURL = root.appendingPathComponent(name, isDirectory: true)
        if manager.fileExists(atPath: linkURL.path) {
            return
        }
        try? manager.createDirectory(at: target, withIntermediateDirectories: true)
        // 如果遗留了指向旧位置的失效符号链接，先清理再重建。
        if let attrs = try? manager.attributesOfItem(atPath: linkURL.path),
           let type = attrs[.type] as? FileAttributeType, type == .typeSymbolicLink {
            try? manager.removeItem(at: linkURL)
        }
        try? manager.createSymbolicLink(at: linkURL, withDestinationURL: target)
    }
}
