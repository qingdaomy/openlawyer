import AppKit

// 用同一套品牌图形生成 macOS 图标：
// macOS 图标不是满幅方形，需要留白、圆角与轻微投影。

let file = "tools/icons/icon-a3.png"
guard let source = NSImage(contentsOfFile: file) else {
    fatalError("missing \(file)")
}

let canvasSize: CGFloat = 1024
let padding: CGFloat = 96
let rect = NSRect(
    x: padding,
    y: padding,
    width: canvasSize - padding * 2,
    height: canvasSize - padding * 2
)
let radius = rect.width * 0.2237
let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

let canvas = NSImage(size: NSSize(width: canvasSize, height: canvasSize))
canvas.lockFocus()
NSGraphicsContext.current?.imageInterpolation = .high

let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
shadow.shadowBlurRadius = 36
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.set()

NSColor.black.setFill()
path.fill()

NSGraphicsContext.saveGraphicsState()
path.addClip()
source.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
NSGraphicsContext.restoreGraphicsState()

NSColor.white.withAlphaComponent(0.10).setStroke()
path.lineWidth = 2
path.stroke()

canvas.unlockFocus()

guard let tiff = canvas.tiffRepresentation,
      let rep = NSBitmapImageRep(data: tiff),
      let data = rep.representation(using: .png, properties: [:]) else {
    fatalError("render failed")
}

let out = URL(fileURLWithPath: "apps/macos/Icon-1024.png")
try data.write(to: out)
print("written \(out.path)")
