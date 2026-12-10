import AppKit
import CoreGraphics

let size: CGFloat = 1024
let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func render(_ name: String, _ draw: (CGContext) -> Void) {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size),
        pixelsHigh: Int(size),
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { fatalError("bitmap") }

    guard let context = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("context") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    context.cgContext.setAllowsAntialiasing(true)
    context.cgContext.setShouldAntialias(true)
    draw(context.cgContext)
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else { fatalError("png") }
    try! data.write(to: outDir.appendingPathComponent("\(name).png"))
}

func background(_ cg: CGContext, top: UInt32, bottom: UInt32) {
    let space = CGColorSpaceCreateDeviceRGB()
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [color(top), color(bottom)] as CFArray,
        locations: [0, 1]
    )!
    cg.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: size),
        end: CGPoint(x: 0, y: 0),
        options: []
    )
}

func glow(_ cg: CGContext, center: CGPoint, radius: CGFloat, tint: CGColor) {
    let space = CGColorSpaceCreateDeviceRGB()
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [
            tint.copy(alpha: 0.30)!,
            tint.copy(alpha: 0.10)!,
            tint.copy(alpha: 0.0)!
        ] as CFArray,
        locations: [0, 0.55, 1]
    )!
    cg.drawRadialGradient(
        gradient,
        startCenter: center,
        startRadius: 0,
        endCenter: center,
        endRadius: radius,
        options: []
    )
}

func drawScales(_ cg: CGContext, tint: CGColor, line: CGFloat, shadow: Bool = true) {
    cg.saveGState()
    if shadow {
        cg.setShadow(offset: .zero, blur: 46, color: tint.copy(alpha: 0.35))
    }
    cg.setStrokeColor(tint)
    cg.setFillColor(tint)
    cg.setLineWidth(line)
    cg.setLineCap(.round)
    cg.setLineJoin(.round)

    // central stem
    cg.move(to: CGPoint(x: 512, y: 306))
    cg.addLine(to: CGPoint(x: 512, y: 704))
    cg.strokePath()

    // base
    cg.move(to: CGPoint(x: 404, y: 296))
    cg.addLine(to: CGPoint(x: 620, y: 296))
    cg.strokePath()

    // beam
    cg.move(to: CGPoint(x: 316, y: 704))
    cg.addLine(to: CGPoint(x: 708, y: 704))
    cg.strokePath()

    // pivot
    cg.fillEllipse(in: CGRect(x: 492, y: 724, width: 40, height: 40))

    // pans
    for x in [356.0, 668.0] {
        cg.move(to: CGPoint(x: x, y: 704))
        cg.addLine(to: CGPoint(x: x, y: 646))
        cg.strokePath()

        cg.move(to: CGPoint(x: x - 92, y: 646))
        cg.addQuadCurve(to: CGPoint(x: x + 92, y: 646), control: CGPoint(x: x, y: 520))
        cg.strokePath()
    }

    cg.restoreGState()
}

func drawSpark(_ cg: CGContext, center: CGPoint, radius: CGFloat, tint: CGColor, shadow: Bool = false) {
    let path = CGMutablePath()
    let pinch: CGFloat = 0.16
    path.move(to: CGPoint(x: center.x, y: center.y + radius))
    path.addQuadCurve(
        to: CGPoint(x: center.x + radius, y: center.y),
        control: CGPoint(x: center.x + radius * pinch, y: center.y + radius * pinch)
    )
    path.addQuadCurve(
        to: CGPoint(x: center.x, y: center.y - radius),
        control: CGPoint(x: center.x + radius * pinch, y: center.y - radius * pinch)
    )
    path.addQuadCurve(
        to: CGPoint(x: center.x - radius, y: center.y),
        control: CGPoint(x: center.x - radius * pinch, y: center.y - radius * pinch)
    )
    path.addQuadCurve(
        to: CGPoint(x: center.x, y: center.y + radius),
        control: CGPoint(x: center.x - radius * pinch, y: center.y + radius * pinch)
    )
    path.closeSubpath()

    cg.saveGState()
    if shadow {
        cg.setShadow(offset: .zero, blur: 40, color: tint.copy(alpha: 0.55))
    }
    cg.setFillColor(tint)
    cg.addPath(path)
    cg.fillPath()
    cg.restoreGState()
}

// A. 深墨底 + 白金天平 + 蓝紫星火
render("icon-a") { cg in
    background(cg, top: 0x1A1F2E, bottom: 0x07080C)
    glow(cg, center: CGPoint(x: 512, y: 760), radius: 420, tint: color(0x8B9DFF))
    drawScales(cg, tint: color(0xF2F4F8), line: 28)
    drawSpark(cg, center: CGPoint(x: 748, y: 806), radius: 48, tint: color(0x8B9DFF), shadow: true)
    drawSpark(cg, center: CGPoint(x: 812, y: 730), radius: 22, tint: color(0xB49BFF))
}

// B. 蓝紫渐变底 + 白色天平
render("icon-b") { cg in
    background(cg, top: 0x9AA8FF, bottom: 0x5566E0)
    glow(cg, center: CGPoint(x: 512, y: 720), radius: 420, tint: color(0xFFFFFF))
    drawScales(cg, tint: color(0xFFFFFF), line: 28, shadow: false)
    drawSpark(cg, center: CGPoint(x: 748, y: 806), radius: 48, tint: color(0xFFFFFF), shadow: false)
    drawSpark(cg, center: CGPoint(x: 812, y: 730), radius: 22, tint: color(0xDFE4FF), shadow: false)
}

// C. 墨黑底 + 金色细线天平
render("icon-c") { cg in
    background(cg, top: 0x14110C, bottom: 0x060607)
    glow(cg, center: CGPoint(x: 512, y: 740), radius: 400, tint: color(0xE3B341))
    drawScales(cg, tint: color(0xE8C877), line: 22)
    drawSpark(cg, center: CGPoint(x: 752, y: 802), radius: 40, tint: color(0xE3B341), shadow: true)
}

print("icons written to \(outDir.path)")

func drawScalesBig(_ cg: CGContext, tint: CGColor, line: CGFloat) {
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: 24, color: tint.copy(alpha: 0.22))
    cg.setStrokeColor(tint)
    cg.setFillColor(tint)
    cg.setLineWidth(line)
    cg.setLineCap(.round)
    cg.setLineJoin(.round)

    cg.move(to: CGPoint(x: 512, y: 250))
    cg.addLine(to: CGPoint(x: 512, y: 690))
    cg.strokePath()

    cg.move(to: CGPoint(x: 390, y: 240))
    cg.addLine(to: CGPoint(x: 634, y: 240))
    cg.strokePath()

    cg.move(to: CGPoint(x: 210, y: 690))
    cg.addLine(to: CGPoint(x: 814, y: 690))
    cg.strokePath()

    cg.fillEllipse(in: CGRect(x: 488, y: 714, width: 48, height: 48))

    for x in [286.0, 738.0] {
        cg.move(to: CGPoint(x: x, y: 690))
        cg.addLine(to: CGPoint(x: x, y: 628))
        cg.strokePath()

        cg.move(to: CGPoint(x: x - 112, y: 628))
        cg.addQuadCurve(to: CGPoint(x: x + 112, y: 628), control: CGPoint(x: x, y: 472))
        cg.strokePath()
    }

    cg.restoreGState()
}

render("icon-a2") { cg in
    background(cg, top: 0x1C2230, bottom: 0x08090D)
    glow(cg, center: CGPoint(x: 512, y: 720), radius: 460, tint: color(0x8B9DFF))
    drawScalesBig(cg, tint: color(0xFFFFFF), line: 38)
    drawSpark(cg, center: CGPoint(x: 846, y: 806), radius: 50, tint: color(0x8B9DFF), shadow: true)
    drawSpark(cg, center: CGPoint(x: 908, y: 724), radius: 20, tint: color(0xB49BFF))
}

render("icon-a3") { cg in
    background(cg, top: 0x1C2230, bottom: 0x08090D)
    glow(cg, center: CGPoint(x: 512, y: 720), radius: 460, tint: color(0x8B9DFF))

    let white = color(0xFFFFFF)
    cg.setStrokeColor(white)
    cg.setFillColor(white)
    cg.setLineWidth(38)
    cg.setLineCap(.round)
    cg.setLineJoin(.round)

    cg.move(to: CGPoint(x: 512, y: 250))
    cg.addLine(to: CGPoint(x: 512, y: 690))
    cg.strokePath()

    cg.move(to: CGPoint(x: 390, y: 240))
    cg.addLine(to: CGPoint(x: 634, y: 240))
    cg.strokePath()

    cg.move(to: CGPoint(x: 210, y: 690))
    cg.addLine(to: CGPoint(x: 814, y: 690))
    cg.strokePath()

    cg.fillEllipse(in: CGRect(x: 488, y: 714, width: 48, height: 48))

    for x in [286.0, 738.0] {
        cg.move(to: CGPoint(x: x, y: 690))
        cg.addLine(to: CGPoint(x: x, y: 628))
        cg.strokePath()

        let bowl = CGMutablePath()
        bowl.move(to: CGPoint(x: x - 110, y: 628))
        bowl.addQuadCurve(to: CGPoint(x: x + 110, y: 628), control: CGPoint(x: x, y: 408))
        bowl.closeSubpath()
        cg.addPath(bowl)
        cg.fillPath()
    }

    drawSpark(cg, center: CGPoint(x: 846, y: 806), radius: 50, tint: color(0x8B9DFF), shadow: true)
    drawSpark(cg, center: CGPoint(x: 908, y: 724), radius: 20, tint: color(0xB49BFF))
}
