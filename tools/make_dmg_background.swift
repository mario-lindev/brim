import AppKit

let width = 660, height = 400, scale = 2
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale, pixelsHigh: height * scale,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: bitmap)!
NSGraphicsContext.current = context
context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
let rect = NSRect(x: 0, y: 0, width: width, height: height)
NSGradient(colors: [NSColor(red: 0.91, green: 0.96, blue: 1, alpha: 1), NSColor(white: 0.99, alpha: 1)])!.draw(in: rect, angle: 90)
let paragraph = NSMutableParagraphStyle()
paragraph.alignment = .center
func label(_ string: String, y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .paragraphStyle: paragraph]
    (string as NSString).draw(in: NSRect(x: 30, y: y, width: 600, height: size * 2), withAttributes: attributes)
}
label("Make yourself at home.", y: 327, size: 24, weight: .semibold, color: NSColor(red: 0.06, green: 0.15, blue: 0.29, alpha: 1))
label("Drag Brim into Applications to install.", y: 296, size: 14, weight: .regular, color: NSColor(red: 0.29, green: 0.38, blue: 0.5, alpha: 1))
let arrow = NSBezierPath()
arrow.lineWidth = 4
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
arrow.move(to: NSPoint(x: 299, y: 193))
arrow.line(to: NSPoint(x: 359, y: 193))
arrow.move(to: NSPoint(x: 347, y: 205))
arrow.line(to: NSPoint(x: 359, y: 193))
arrow.line(to: NSPoint(x: 347, y: 181))
NSColor(red: 0.20, green: 0.48, blue: 0.82, alpha: 1).setStroke()
arrow.stroke()
label("Open Brim from Applications after installing.", y: 33, size: 12, weight: .regular, color: NSColor(red: 0.35, green: 0.43, blue: 0.53, alpha: 1))
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
