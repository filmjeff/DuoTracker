import AppKit

// Draws the Duo Tracker app icon (an open folding phone with a green "in stock" dot)
// at 1024×1024 and writes it as a PNG.  Usage: swift tools/make_icon.swift out.png
let size = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Background tile.
let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
NSGradient(starting: NSColor(red: 0.16, green: 0.20, blue: 0.42, alpha: 1),
           ending: NSColor(red: 0.05, green: 0.07, blue: 0.16, alpha: 1))!.draw(in: tile, angle: -90)

// Two screen halves of an open folding phone.
let glass = NSColor(red: 0.96, green: 0.95, blue: 0.92, alpha: 1)
for x in [262.0, 522.0] {
    let half = NSBezierPath(roundedRect: NSRect(x: x, y: 292, width: 240, height: 440), xRadius: 34, yRadius: 34)
    glass.setFill(); half.fill()
}
// Hinge.
NSColor(red: 0.05, green: 0.07, blue: 0.16, alpha: 0.35).setFill()
NSBezierPath(rect: NSRect(x: 506, y: 292, width: 12, height: 440)).fill()

// "In stock" dot with a ring matching the tile.
NSColor(red: 0.07, green: 0.09, blue: 0.20, alpha: 1).setFill()
NSBezierPath(ovalIn: NSRect(x: 628, y: 216, width: 196, height: 196)).fill()
NSColor(red: 0.20, green: 0.80, blue: 0.40, alpha: 1).setFill()
NSBezierPath(ovalIn: NSRect(x: 650, y: 238, width: 152, height: 152)).fill()
let check = NSBezierPath()
check.move(to: NSPoint(x: 690, y: 314)); check.line(to: NSPoint(x: 718, y: 286)); check.line(to: NSPoint(x: 766, y: 344))
check.lineWidth = 20; check.lineCapStyle = .round; check.lineJoinStyle = .round
NSColor.white.setStroke(); check.stroke()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
