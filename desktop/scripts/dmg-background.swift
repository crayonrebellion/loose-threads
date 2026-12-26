// Draws the background of the disk image window. Usage: swift dmg-background.swift <folder>
import AppKit

// Finder does not scale the picture. The extra height fills the area behind optional Finder bars.
let width: CGFloat = 640, height: CGFloat = 484
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }

func draw(scale: CGFloat, to file: String) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let g = NSGraphicsContext.current!.cgContext
    // The coordinates below start at the upper left corner, as in Finder.
    g.translateBy(x: 0, y: height); g.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: true)

    // Finder draws dark icon names on this window, so the cloth is pale linen.
    color(0.93, 0.90, 0.83).setFill(); NSRect(x: 0, y: 0, width: width, height: height).fill()
    for i in stride(from: CGFloat(-480), to: width, by: 5) {
        let line = NSBezierPath(); line.move(to: NSPoint(x: i, y: height)); line.line(to: NSPoint(x: i + height, y: 0))
        line.lineWidth = 1; color(0.80, 0.75, 0.65, 0.28).setStroke(); line.stroke()
    }
    let seam = NSBezierPath(roundedRect: NSRect(x: 16, y: 16, width: width - 32, height: 368), xRadius: 14, yRadius: 14)
    seam.lineWidth = 2; seam.lineCapStyle = .round; seam.setLineDash([9, 8], count: 2, phase: 0)
    color(0.70, 0.45, 0.16).setStroke(); seam.stroke()

    // One thread goes from the app to the Applications folder, with one skipped stitch.
    func thread(_ from: NSPoint, _ to: NSPoint, _ c1: NSPoint, _ c2: NSPoint) {
        let p = NSBezierPath(); p.move(to: from); p.curve(to: to, controlPoint1: c1, controlPoint2: c2)
        p.lineCapStyle = .round; p.lineWidth = 7; color(0.80, 0.22, 0.19).setStroke(); p.stroke()
        p.lineCapStyle = .butt; p.setLineDash([1.4, 4.6], count: 2, phase: 0); color(0, 0, 0, 0.22).setStroke(); p.stroke()
    }
    thread(NSPoint(x: 252, y: 200), NSPoint(x: 302, y: 178), NSPoint(x: 268, y: 210), NSPoint(x: 284, y: 180))
    thread(NSPoint(x: 324, y: 184), NSPoint(x: 356, y: 192), NSPoint(x: 336, y: 194), NSPoint(x: 346, y: 197))
    let needle = NSBezierPath()
    needle.move(to: NSPoint(x: 352, y: 187)); needle.line(to: NSPoint(x: 396, y: 184)); needle.line(to: NSPoint(x: 354, y: 197))
    needle.close(); color(0.42, 0.46, 0.55).setFill(); needle.fill()

    func text(_ string: String, _ font: NSFont, _ ink: NSColor, _ y: CGFloat) {
        let s = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: ink])
        s.draw(at: NSPoint(x: (width - s.size().width) / 2, y: y))
    }
    text("Loose Threads", NSFont(name: "Rockwell-Bold", size: 30)!, color(0.10, 0.15, 0.27), 44)
    text("Drag the game to the Applications folder.", NSFont(name: "AvenirNext-Medium", size: 15)!, color(0.28, 0.31, 0.40), 322)
    NSGraphicsContext.current!.flushGraphics()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}

let folder = CommandLine.arguments[1]
draw(scale: 1, to: folder + "/background.png")
draw(scale: 2, to: folder + "/background@2x.png")
