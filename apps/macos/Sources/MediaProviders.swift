import AppKit
import CoreGraphics
import CoreText
import ImageIO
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
    static let comfyImage = "comfyui"

    static let options: [MediaProviderOption] = [
        MediaProviderOption(
            id: localImage,
            name: "本地封面引擎",
            capabilities: [.textToImage, .imageToImage],
            available: true,
            note: "本地生成文字封面，可基于上传图片改图"
        ),
        MediaProviderOption(
            id: comfyImage,
            name: "远程文生图（ComfyUI）",
            capabilities: [.textToImage],
            available: true,
            note: "GPU 机器上的 ComfyUI，图片同时用于视频背景"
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
        case .textToImage, .imageToImage: return comfyImage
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

    /// Routes to the selected engine. Remote ComfyUI is preferred for pure
    /// text-to-image; local cover engine remains the offline fallback.
    static func generateImage(prompt: String, source: NSImage?) -> URL? {
        if source == nil, MediaProviderStore.selected(.textToImage) == MediaProviderStore.comfyImage {
            if let url = ComfyImageClient.generate(
                prompt: visualPrompt(prompt),
                negative: "文字, 水印, logo, 低清晰度, 变形, 血腥",
                width: 1080,
                height: 1350
            ) {
                return url
            }
        }
        // AppKit bitmap drawing must run on the main thread; the remote pass
        // above is network-bound so callers invoke this off-main.
        if Thread.isMainThread {
            return generateLocalImage(prompt: prompt, source: source)
        }
        return DispatchQueue.main.sync {
            generateLocalImage(prompt: prompt, source: source)
        }
    }

    /// Turns a short Chinese brief into a visual-only prompt (image models
    /// render text badly, so we ask for layout-friendly abstract imagery).
    static func visualPrompt(_ prompt: String) -> String {
        let cleaned = cleanedPrompt(prompt)
        return """
        专业法律与商业主题视觉背景，抽象构图，深色低饱和色调，柔和辉光，        电影级布光，留出大面积文字排版空间，画面中不要出现任何文字、字母、标志。        主题：\(cleaned)
        """
    }

    /// CoreGraphics renderer: thread-safe, no AppKit focus magic, so it can be
    /// called from the Hub queue without touching the main thread.
    static func generateLocalImage(prompt: String, source: NSImage?) -> URL? {
        let width = 1080
        let height = 1350
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height,
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }

        let bounds = CGRect(x: 0, y: 0, width: width, height: height)

        if let cgSource = source?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            drawAspectFill(cgSource, in: bounds, context: ctx)
            ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.58))
            ctx.fill(bounds)
        } else {
            let colors = [
                CGColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1),
                CGColor(red: 0.10, green: 0.13, blue: 0.22, alpha: 1)
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                ctx.drawLinearGradient(gradient,
                                       start: CGPoint(x: 0, y: height),
                                       end: CGPoint(x: width, y: 0),
                                       options: [])
            }
        }

        // Accent rule
        ctx.setFillColor(CGColor(red: 0.55, green: 0.62, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 90, y: CGFloat(height) - 320, width: 170, height: 8))

        let text = cleanedPrompt(prompt)
        drawText(text,
                 in: CGRect(x: 90, y: 330, width: 900, height: 700),
                 fontSize: 76,
                 weight: .semibold,
                 color: CGColor(red: 1, green: 1, blue: 1, alpha: 1),
                 context: ctx,
                 height: height)

        drawText("AI 生成封面",
                 in: CGRect(x: 90, y: 90, width: 600, height: 50),
                 fontSize: 28,
                 weight: .regular,
                 color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.45),
                 context: ctx,
                 height: height)

        guard let image = ctx.makeImage() else { return nil }
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let url = outputDirectory.appendingPathComponent("cover-\(Int(Date().timeIntervalSince1970)).png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? url : nil
    }

    private static func drawAspectFill(_ image: CGImage, in rect: CGRect, context: CGContext) {
        let imageWidth = CGFloat(image.width)
        let imageHeight = CGFloat(image.height)
        guard imageWidth > 0, imageHeight > 0 else { return }
        let scale = max(rect.width / imageWidth, rect.height / imageHeight)
        let drawSize = CGSize(width: imageWidth * scale, height: imageHeight * scale)
        let drawRect = CGRect(x: rect.midX - drawSize.width / 2,
                              y: rect.midY - drawSize.height / 2,
                              width: drawSize.width,
                              height: drawSize.height)
        context.draw(image, in: drawRect)
    }

    private static func drawText(_ text: String,
                                 in rect: CGRect,
                                 fontSize: CGFloat,
                                 weight: NSFont.Weight,
                                 color: CGColor,
                                 context ctx: CGContext,
                                 height: Int) {
        let font = NSFont(name: weight == .semibold ? "PingFangSC-Semibold" : "PingFangSC-Regular",
                          size: fontSize)
            ?? NSFont.systemFont(ofSize: fontSize, weight: weight)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 18
        style.lineBreakMode = .byWordWrapping
        let attributed = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: NSColor(cgColor: color) ?? .white,
            .paragraphStyle: style
        ])

        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        // CoreText draws bottom-up; flip the rect into the bitmap coordinate space.
        let flipped = CGRect(x: rect.minX,
                             y: CGFloat(height) - rect.maxY,
                             width: rect.width,
                             height: rect.height)
        let path = CGPath(rect: flipped, transform: nil)
        let frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(0, 0), path, nil)
        ctx.saveGState()
        ctx.textMatrix = .identity
        CTFrameDraw(frame, ctx)
        ctx.restoreGState()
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

}
