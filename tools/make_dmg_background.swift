import AppKit

// Draws the background of the dmg window: an arrow from the app icon to the Applications folder.
// The window is 600×400 points, drawn at 2× in the top-left corner of a much larger canvas,
// so the background still fills the window if Finder opens it bigger than designed.  Usage: swift tools/make_dmg_background.swift out.png
let width = 3600, height = 2400   // whole canvas, pixels
let design: CGFloat = 1200           // width of the designed area, pixels
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

NSGradient(starting: NSColor(red: 0.97, green: 0.97, blue: 0.99, alpha: 1),
           ending: NSColor(red: 0.90, green: 0.91, blue: 0.96, alpha: 1))!
    .draw(in: NSRect(x: 0, y: height - 800, width: width, height: 800), angle: -90)
NSColor(red: 0.90, green: 0.91, blue: 0.96, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: width, height: height - 800).fill()

// Everything below is laid out in the 1200×800 area at the top-left.
let shift = NSAffineTransform(); shift.translateX(by: 0, yBy: CGFloat(height - 800)); shift.concat()

func centered(_ text: String, y: CGFloat, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    let string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    string.draw(at: NSPoint(x: (design - string.size().width) / 2, y: y))
}
let ink = NSColor(red: 0.16, green: 0.20, blue: 0.42, alpha: 1)
centered("Drag Duo Tracker to Applications", y: 640, size: 46, weight: .semibold, color: ink)
centered("Then open it from Applications. It lives in your menu bar.", y: 110, size: 28, weight: .regular, color: ink.withAlphaComponent(0.65))

// Arrow between the two icons (icons sit at x = 150 and 450 points, y = 200 points from the top).
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: 470, y: 400)); arrow.line(to: NSPoint(x: 710, y: 400))
arrow.move(to: NSPoint(x: 670, y: 440)); arrow.line(to: NSPoint(x: 712, y: 400)); arrow.line(to: NSPoint(x: 670, y: 360))
arrow.lineWidth = 14; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
ink.withAlphaComponent(0.55).setStroke(); arrow.stroke()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
