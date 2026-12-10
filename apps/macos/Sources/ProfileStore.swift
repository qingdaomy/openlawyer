import AppKit

enum ProfileStore {
    static var avatarURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/avatar.png")
    }

    static func loadAvatar() -> NSImage? {
        NSImage(contentsOf: avatarURL)
    }

    static func saveAvatar(_ image: NSImage) -> Bool {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return false
        }
        let url = avatarURL
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        do {
            try png.write(to: url)
            return true
        } catch {
            return false
        }
    }
}
