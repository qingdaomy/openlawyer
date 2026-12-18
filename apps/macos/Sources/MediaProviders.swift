import AppKit
import CoreGraphics
import CoreImage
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
            name: "第三方图像生成（ComfyUI API）",
            capabilities: [.textToImage, .imageToImage],
            available: true,
            note: "ComfyUI 兼容 API，支持文生图与参考图风格生成，需先在设置中填写地址"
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

    /// 通过 ComfyUI 兼容 API 按参考图风格生成新图（img2img）；未配置时返回 nil，由调用方引导律师接入。
    static func generateReferenceStyleImage(
        prompt: String,
        negative: String,
        referenceImageData: Data,
        width: Int = 896,
        height: Int = 1120
    ) -> URL? {
        guard ComfyImageStore.isConfigured else { return nil }
        return ComfyImageClient.generate(
            prompt: prompt,
            negative: negative,
            width: width,
            height: height,
            referenceImageData: referenceImageData
        )
    }

    /// Routes to the selected engine. Remote ComfyUI is preferred for pure
    /// text-to-image; local cover engine remains the offline fallback.
    static func generateImage(prompt: String, source: NSImage?) -> URL? {
        if source == nil, MediaProviderStore.selected(.textToImage) == MediaProviderStore.comfyImage {
            if let url = ComfyImageClient.generate(
                prompt: visualPrompt(prompt),
                negative: "文字, 水印, logo, 低清晰度, 变形, 血腥",
                width: 896,
                height: 1120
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

    /// Turns a short Chinese brief into a visual-only prompt. The model must
    /// never be asked to draw words: it renders Chinese text as garbage, so we
    /// map the topic to a scene and forbid lettering explicitly.
    static func visualPrompt(_ prompt: String) -> String {
        let scene = VisualScene.forText(prompt)
        return """
        深色极简商业摄影，电影级侧光，低饱和灰蓝调，浅景深，大面积留白便于排版。
        画面主体：\(scene)。
        纯视觉画面，画面中不得出现任何文字、汉字、字母、数字、标志、水印、排版稿。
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
                 x: 90,
                 top: CGFloat(height) * 0.36,
                 width: 900,
                 fontSize: 76,
                 weight: .semibold,
                 color: CGColor(red: 1, green: 1, blue: 1, alpha: 1),
                 context: ctx,
                 canvasHeight: CGFloat(height))

        drawText("AI 生成封面",
                 x: 90,
                 top: CGFloat(height) - 130,
                 width: 600,
                 fontSize: 28,
                 weight: .regular,
                 color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.45),
                 context: ctx,
                 canvasHeight: CGFloat(height))

        guard let image = ctx.makeImage() else { return nil }
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let url = outputDirectory.appendingPathComponent("cover-\(Int(Date().timeIntervalSince1970)).png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? url : nil
    }

    /// Composites our own typography over an AI background so the poster is
    /// readable and never shows model-generated glyphs.
    static func composeCover(background: URL,
                             title: String,
                             subtitle: String,
                             footer: String = "",
                             qrPayload: String? = nil) -> URL? {
        guard let source = CGImageSourceCreateWithURL(background as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        let width = image.width
        let height = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: width, height: height,
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }

        let bounds = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
        ctx.draw(image, in: bounds)

        // Bottom scrim so the type stays legible on any photo.
        let scrimHeight = CGFloat(height) * 0.52
        let colors = [
            CGColor(red: 0, green: 0, blue: 0, alpha: 0.0),
            CGColor(red: 0, green: 0, blue: 0, alpha: 0.88)
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(gradient,
                                   start: CGPoint(x: 0, y: scrimHeight),
                                   end: CGPoint(x: 0, y: 0),
                                   options: [])
        }

        let margin: CGFloat = CGFloat(width) * 0.085
        let contentWidth = CGFloat(width) - margin * 2
        let canvasH = CGFloat(height)

        // Accent rule sits above the headline.
        ctx.setFillColor(CGColor(red: 0.55, green: 0.62, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: margin,
                        y: canvasH * 0.536,
                        width: CGFloat(width) * 0.14,
                        height: 6))

        drawText(title,
                 x: margin,
                 top: canvasH * 0.485,
                 width: contentWidth,
                 fontSize: CGFloat(width) * 0.085,
                 weight: .semibold,
                 color: CGColor(red: 1, green: 1, blue: 1, alpha: 1),
                 context: ctx,
                 canvasHeight: canvasH)

        if !subtitle.isEmpty {
            drawText(subtitle,
                     x: margin,
                     top: canvasH * 0.665,
                     width: contentWidth,
                     fontSize: CGFloat(width) * 0.038,
                     weight: .regular,
                     color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.80),
                     context: ctx,
                     canvasHeight: canvasH)
        }

        if !footer.isEmpty {
            drawText(footer,
                     x: margin,
                     top: canvasH * 0.915,
                     width: contentWidth,
                     fontSize: CGFloat(width) * 0.026,
                     weight: .regular,
                     color: CGColor(red: 1, green: 1, blue: 1, alpha: 0.45),
                     context: ctx,
                     canvasHeight: canvasH)
        }

        if let qrPayload, !qrPayload.isEmpty, let qrImage = makeQRCodeImage(qrPayload) {
            let qrSize = min(CGFloat(width) * 0.19, canvasH * 0.16)
            let pad = CGFloat(width) * 0.014
            let captionFont = CGFloat(width) * 0.026
            let captionHeight = captionFont * 1.35
            let gap = CGFloat(width) * 0.008
            let cardW = qrSize + pad * 2
            let cardH = pad + qrSize + gap + captionHeight + pad
            let cardX = CGFloat(width) - margin - cardW
            let cardTop = canvasH * 0.685
            let cardRect = CGRect(x: cardX,
                                  y: canvasH - cardTop - cardH,
                                  width: cardW,
                                  height: cardH)
            let cardPath = CGPath(roundedRect: cardRect,
                                  cornerWidth: pad,
                                  cornerHeight: pad,
                                  transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18,
                          color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.38))
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.97))
            ctx.addPath(cardPath)
            ctx.fillPath()
            ctx.restoreGState()

            let qrRect = CGRect(x: cardX + pad,
                                y: cardRect.maxY - pad - qrSize,
                                width: qrSize,
                                height: qrSize)
            ctx.interpolationQuality = .none
            ctx.draw(qrImage, in: qrRect)
            ctx.interpolationQuality = .default

            drawText("扫码查看 H5",
                     x: cardX + pad,
                     top: cardTop + pad + qrSize + gap,
                     width: qrSize,
                     fontSize: captionFont,
                     weight: .semibold,
                     color: CGColor(red: 0.07, green: 0.09, blue: 0.13, alpha: 1),
                     context: ctx,
                     canvasHeight: canvasH)
        }

        guard let composed = ctx.makeImage() else { return nil }
        try? FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let url = outputDirectory.appendingPathComponent("poster-\(Int(Date().timeIntervalSince1970)).png")
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, composed, nil)
        return CGImageDestinationFinalize(dest) ? url : nil
    }

    /// Generate a local QR code image without any third-party service.
    private static func makeQRCodeImage(_ payload: String) -> CGImage? {
        guard let data = payload.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext(options: nil)
        return context.createCGImage(scaled, from: scaled.extent)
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

    /// Draws a paragraph whose first line starts `top` points below the canvas
    /// top edge. CoreText flows downward from a rect's maxY, so the path spans
    /// from the bottom of the canvas up to that line.
    private static func drawText(_ text: String,
                                 x: CGFloat,
                                 top: CGFloat,
                                 width: CGFloat,
                                 fontSize: CGFloat,
                                 weight: NSFont.Weight,
                                 color: CGColor,
                                 context ctx: CGContext,
                                 canvasHeight: CGFloat) {
        guard width > 0, top < canvasHeight else { return }
        let font = NSFont(name: weight == .semibold ? "PingFangSC-Semibold" : "PingFangSC-Regular",
                          size: fontSize)
            ?? NSFont.systemFont(ofSize: fontSize, weight: weight)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = fontSize * 0.28
        style.lineBreakMode = .byWordWrapping
        let attributed = NSAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: NSColor(cgColor: color) ?? .white,
            .paragraphStyle: style
        ])

        let framesetter = CTFramesetterCreateWithAttributedString(attributed as CFAttributedString)
        let rect = CGRect(x: x, y: 0, width: width, height: canvasHeight - top)
        let path = CGPath(rect: rect, transform: nil)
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

enum VisualScene {
    private static let table: [(keys: [String], scene: String)] = [
        (["劳动", "工伤", "工资", "辞退", "裁员", "试用期", "社保"],
         "一间安静的现代办公室，空着的办公椅与深色桌面，窗外是写字楼玻璃幕墙"),
        (["合同", "协议", "条款", "违约", "签署"],
         "深色木桌上合着的皮质文件夹与一支金属钢笔，窗边自然光，背景虚化"),
        (["公司", "股权", "股东", "上市", "并购", "董事"],
         "现代写字楼玻璃幕墙仰拍，冷调光线，几何线条"),
        (["婚姻", "离婚", "子女", "抚养", "继承", "遗嘱"],
         "傍晚客厅的一束光落在空沙发上，安静克制"),
        (["交通事故", "赔偿", "车", "醉驾"],
         "夜晚城市道路的长曝光光轨，湿漉漉的沥青反光"),
        (["刑事", "辩护", "取保", "诈骗", "判刑"],
         "昏暗法庭里的木质法台与法槌特写，背景虚化"),
        (["知识产权", "商标", "专利", "侵权", "著作权"],
         "创意工作室的桌面，设计稿与铅笔，暖色台灯"),
        (["房产", "租赁", "物业", "买房", "二手房"],
         "住宅楼道里的一扇门与一串钥匙特写，自然光"),
        (["债", "欠款", "执行", "借贷", "担保"],
         "账本、计算器与一叠整齐的文件，桌面俯拍"),
        (["网络", "数据", "隐私", "信息", "算法", "AI"],
         "服务器机房的冷光通道，细密的数据光线"),
        (["谣言", "辟谣", "转发", "舆论", "热搜"],
         "手机屏幕的冷光映在深色桌面上，背景虚化的城市夜景"),
        (["税务", "发票", "合规", "监管"],
         "办公桌上摊开的票据与放大镜，俯拍，冷调"),
        (["医疗", "医院", "事故", "鉴定"],
         "医院走廊的尽头一束光，安静无人"),
        (["涉外", "跨境", "出海", "海关"],
         "港口集装箱与远处的货轮，清晨薄雾")
    ]

    static func forText(_ text: String) -> String {
        for entry in table where entry.keys.contains(where: { text.contains($0) }) {
            return entry.scene
        }
        return "抽象的金属天平与柔和光带，深色背景，几何构图"
    }
}
