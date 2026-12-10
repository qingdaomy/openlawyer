import AppKit

let W: CGFloat = 1080
let H: CGFloat = 1920
let outDir = URL(fileURLWithPath: "/tmp/transformer_slides")
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let slides: [(String, String)] = [
    ("30 秒看懂\nTransformer", "从注意力机制开始"),
    ("什么是\nTransformer？", ""),
    ("2017 年，\nGoogle 提出", "《Attention Is All You Need》"),
    ("不再逐字阅读", "而是用注意力同时看整句话"),
    ("注意力机制", "每个词都在判断：\n该关注谁？"),
    ("GPT、DeepSeek", "底层都是 Transformer"),
    ("一句话", "让模型学会看上下文"),
    ("OpenLawyer", "把重复劳动交出去")
]

func font(_ name: String, _ size: CGFloat) -> NSFont {
    NSFont(name: name, size: size) ?? NSFont.systemFont(ofSize: size, weight: .semibold)
}

func draw(_ text: String, in rect: NSRect, font: NSFont, color: NSColor, lineSpacing: CGFloat = 14) {
    let style = NSMutableParagraphStyle()
    style.lineSpacing = lineSpacing
    style.alignment = .left
    let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: color,
        .paragraphStyle: style
    ]
    (text as NSString).draw(in: rect, withAttributes: attributes)
}

for (index, slide) in slides.enumerated() {
    let image = NSImage(size: NSSize(width: W, height: H))
    image.lockFocus()

    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.055, green: 0.065, blue: 0.09, alpha: 1),
        NSColor(calibratedRed: 0.09, green: 0.105, blue: 0.15, alpha: 1)
    ])!
    gradient.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: 90)

    NSColor(calibratedRed: 0.545, green: 0.616, blue: 1.0, alpha: 0.10).setFill()
    NSBezierPath(ovalIn: NSRect(x: W - 420, y: H - 520, width: 720, height: 720)).fill()

    NSColor(calibratedRed: 0.545, green: 0.616, blue: 1.0, alpha: 0.9).setFill()
    NSBezierPath(roundedRect: NSRect(x: 96, y: 300, width: 6, height: 560), xRadius: 3, yRadius: 3).fill()

    draw("30 秒 AI 课 · 001", in: NSRect(x: 96, y: H - 190, width: 600, height: 50),
         font: font("PingFangSC-Medium", 30),
         color: NSColor(calibratedRed: 0.545, green: 0.616, blue: 1.0, alpha: 0.95))

    let titleSize: CGFloat = index == 0 ? 112 : (index == 7 ? 104 : 84)
    draw(slide.0, in: NSRect(x: 130, y: 860, width: 820, height: 420),
         font: font("PingFangSC-Semibold", titleSize),
         color: NSColor(calibratedRed: 0.94, green: 0.95, blue: 0.97, alpha: 1),
         lineSpacing: 22)

    if !slide.1.isEmpty {
        draw(slide.1, in: NSRect(x: 134, y: 660, width: 800, height: 220),
             font: font("PingFangSC-Regular", 50),
             color: NSColor(calibratedRed: 0.62, green: 0.66, blue: 0.74, alpha: 1),
             lineSpacing: 16)
    }

    draw("OpenLawyer", in: NSRect(x: 96, y: 110, width: 400, height: 40),
         font: font("PingFangSC-Medium", 28),
         color: NSColor(calibratedRed: 0.42, green: 0.46, blue: 0.55, alpha: 1))

    draw("\(index + 1) / \(slides.count)", in: NSRect(x: W - 220, y: 110, width: 130, height: 40),
         font: font("PingFangSC-Regular", 26),
         color: NSColor(calibratedRed: 0.36, green: 0.40, blue: 0.48, alpha: 1))

    image.unlockFocus()

    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("render failed")
    }
    try! png.write(to: outDir.appendingPathComponent("slide\(index).png"))
}

print("rendered \(slides.count) slides")
