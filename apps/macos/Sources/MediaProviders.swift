import AppKit
import Foundation

enum MediaCapability: String, CaseIterable, Identifiable, Codable {
    case textToImage
    case imageToImage
    case textToVideo
    case imageToVideo

    var id: String { rawValue }

    var label: String {
        switch self {
        case .textToImage: return "文生图"
        case .imageToImage: return "图生图"
        case .textToVideo: return "文生视频"
        case .imageToVideo: return "图生视频"
        }
    }
}

struct MediaProviderOption: Identifiable, Hashable {
    let id: String
    let name: String
    let capabilities: [MediaCapability]
    let available: Bool
    let note: String
}

enum MediaProviderStore {
    static let localImage = "local-cover"
    static let localVideo = "local-slideshow"

    static let options: [MediaProviderOption] = [
        MediaProviderOption(
            id: localImage,
            name: "本地封面引擎",
            capabilities: [.textToImage, .imageToImage],
            available: true,
            note: "本地生成文字封面，可基于上传图片改图"
        ),
        MediaProviderOption(
            id: localVideo,
            name: "本地图文成片",
            capabilities: [.textToVideo],
            available: true,
            note: "TTS + 字幕卡 + ffmpeg，无云依赖"
        ),
        MediaProviderOption(
            id: "openai-images",
            name: "OpenAI Images",
            capabilities: [.textToImage, .imageToImage],
            available: false,
            note: "接口预留 · 配置 Key 后接入"
        ),
        MediaProviderOption(
            id: "runway",
            name: "Runway",
            capabilities: [.textToVideo, .imageToVideo],
            available: false,
            note: "接口预留 · 视频生成"
        ),
        MediaProviderOption(
            id: "kling",
            name: "可灵",
            capabilities: [.textToVideo, .imageToVideo],
            available: false,
            note: "接口预留 · 国内视频生成"
        ),
        MediaProviderOption(
            id: "jimeng",
            name: "即梦",
            capabilities: [.textToImage, .textToVideo],
            available: false,
            note: "接口预留 · 图片与视频"
        )
    ]

    static func selected(_ capability: MediaCapability) -> String {
        let key = "openlawyer.media_provider.\(capability.rawValue)"
        if let saved = UserDefaults.standard.string(forKey: key),
           options.contains(where: { $0.id == saved && $0.capabilities.contains(capability) }) {
            return saved
        }
        switch capability {
        case .textToImage, .imageToImage: return localImage
        case .textToVideo, .imageToVideo: return localVideo
        }
    }

    static func select(_ id: String, for capability: MediaCapability) {
        guard options.contains(where: {
            $0.id == id && $0.available && $0.capabilities.contains(capability)
        }) else { return }
        UserDefaults.standard.set(id, forKey: "openlawyer.media_provider.\(capability.rawValue)")
    }

    static func candidates(for capability: MediaCapability) -> [MediaProviderOption] {
        options.filter { $0.capabilities.contains(capability) }
    }
}

enum LocalMediaRenderer {
    static var outputDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/media", isDirectory: true)
    }

    static func generateImage(prompt: String, source: NSImage?) -> URL? {
        let size = NSSize(width: 1080, height: 1350)
        let image = NSImage(size: size)
        image.lockFocus()
        defer { image.unlockFocus() }

        let rect = NSRect(origin: .zero, size: size)
        if let source {
            drawFilled(source, in: rect)
            NSColor(calibratedWhite: 0, alpha: 0.58).setFill()
            rect.fill()
        } else {
            let gradient = NSGradient(colors: [
                NSColor(calibratedRed: 0.06, green: 0.07, blue: 0.10, alpha: 1),
                NSColor(calibratedRed: 0.10, green: 0.13, blue: 0.22, alpha: 1)
            ])
            gradient?.draw(in: rect, angle: -35)
        }

        let accent = NSBezierPath()
        accent.move(to: NSPoint(x: 90, y: 1030))
        accent.line(to: NSPoint(x: 260, y: 1030))
        accent.lineWidth = 8
        NSColor(calibratedRed: 0.55, green: 0.62, blue: 1, alpha: 1).setStroke()
        accent.stroke()

        let text = cleanedPrompt(prompt)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 18
        paragraph.alignment = .left
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont(name: "PingFang SC Semibold", size: 76) ?? NSFont.boldSystemFont(ofSize: 76),
            .foregroundColor: NSColor.white,
            .paragraphStyle: paragraph
        ]
        let drawRect = NSRect(x: 90, y: 300, width: 900, height: 680)
        (text as NSString).draw(in: drawRect, withAttributes: attrs)

        let small: [NSAttributedString.Key: Any] = [
            .font: NSFont(name: "PingFang SC", size: 28) ?? NSFont.systemFont(ofSize: 28),
            .foregroundColor: NSColor(calibratedWhite: 1, alpha: 0.55)
        ]
        ("AI 生成封面" as NSString)
            .draw(at: NSPoint(x: 90, y: 90), withAttributes: small)

        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return nil
        }
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let url = outputDirectory.appendingPathComponent("cover-\(Int(Date().timeIntervalSince1970)).png")
        do {
            try png.write(to: url)
            return url
        } catch {
            return nil
        }
    }

    private static func cleanedPrompt(_ prompt: String) -> String {
        var text = prompt
        for word in ["生成一张封面", "做一张封面", "生成封面", "文生图", "做海报", "生成图片", "帮我"] {
            text = text.replacingOccurrences(of: word, with: " ")
        }
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { text = "法律服务" }
        return String(text.prefix(48))
    }

    private static func drawFilled(_ image: NSImage, in rect: NSRect) {
        let imageSize = image.size
        guard imageSize.width > 0, imageSize.height > 0 else { return }
        let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
        let drawSize = NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let drawRect = NSRect(
            x: rect.midX - drawSize.width / 2,
            y: rect.midY - drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )
        image.draw(in: drawRect)
    }
}
