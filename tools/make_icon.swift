// Draws Brim's blue macOS app icon and notch motif.
import AppKit
let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let squircle = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow(); shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = s * 0.025; shadow.shadowOffset = NSSize(width: 0, height: -s * 0.012); shadow.set()
    NSGradient(colors: [NSColor(red: 0.06, green: 0.34, blue: 0.84, alpha: 1), NSColor(red: 0.28, green: 0.71, blue: 1.0, alpha: 1)])!.draw(in: squircle, angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()
    squircle.addClip()
    // Glow under the island.
    let glow = NSGradient(colors: [NSColor(red: 0.62, green: 0.86, blue: 1, alpha: 0.35), NSColor(red: 0.62, green: 0.86, blue: 1, alpha: 0)])!
    glow.draw(fromCenter: NSPoint(x: s / 2, y: body.maxY - body.height * 0.22), radius: 0,
              toCenter: NSPoint(x: s / 2, y: body.maxY - body.height * 0.22), radius: body.width * 0.5, options: [])
    // The island: flat top on the edge, rounded bottom.
    let w = body.width * 0.56, h = body.height * 0.2
    let island = NSRect(x: s / 2 - w / 2, y: body.maxY - h, width: w, height: h + h)
    NSColor(red: 0.025, green: 0.065, blue: 0.14, alpha: 1).setFill()
    NSBezierPath(roundedRect: island, xRadius: h * 0.8, yRadius: h * 0.8).fill()
    // Two small activity marks inside the island.
    NSColor(white: 1, alpha: 0.92).setFill()
    let dot = h * 0.42
    NSBezierPath(roundedRect: NSRect(x: island.minX + h * 0.45, y: body.maxY - h * 0.72, width: dot, height: dot), xRadius: dot * 0.3, yRadius: dot * 0.3).fill()
    for i in 0..<3 {
        let bh = dot * [0.6, 1.0, 0.75][i]
        NSBezierPath(roundedRect: NSRect(x: island.maxX - h * 0.45 - dot + CGFloat(i) * dot * 0.38, y: body.maxY - h * 0.72 + (dot - bh) / 2,
                                         width: dot * 0.22, height: bh), xRadius: dot * 0.11, yRadius: dot * 0.11).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! draw(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
