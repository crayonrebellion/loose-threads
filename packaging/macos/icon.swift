// Draws the large icon. Usage: swift packaging/macos/icon.swift crates/app/assets/icon.png
import AppKit

let side: CGFloat = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let g = NSGraphicsContext.current!.cgContext
func rgb(_ r: CGFloat, _ gr: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: gr, blue: b, alpha: a) }

let plate = CGRect(x: 100, y: 100, width: 824, height: 824)
let patch = CGPath(roundedRect: plate, cornerWidth: 185, cornerHeight: 185, transform: nil)
g.saveGState()
g.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0, 0, 0, 0.4))
g.addPath(patch); g.setFillColor(rgb(0.10, 0.15, 0.27)); g.fillPath()
g.restoreGState()

g.saveGState()
g.addPath(patch); g.clip()
let shade = CGGradient(colorsSpace: nil, colors: [rgb(0.17, 0.25, 0.42), rgb(0.07, 0.10, 0.19)] as CFArray, locations: [0, 1])!
g.drawLinearGradient(shade, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
g.setStrokeColor(rgb(0.45, 0.56, 0.78, 0.17)); g.setLineWidth(5)
for i in stride(from: -900, to: 1100, by: 15) {
    g.move(to: CGPoint(x: CGFloat(i), y: 90)); g.addLine(to: CGPoint(x: CGFloat(i) + 850, y: 940))
}
g.strokePath()
g.restoreGState()

g.addPath(CGPath(roundedRect: plate.insetBy(dx: 44, dy: 44), cornerWidth: 145, cornerHeight: 145, transform: nil))
g.setStrokeColor(rgb(0.90, 0.65, 0.29)); g.setLineWidth(13); g.setLineCap(.round); g.setLineDash(phase: 0, lengths: [36, 31]); g.strokePath()
g.setLineDash(phase: 0, lengths: [])

func thread(_ path: CGPath, _ color: CGColor) {
    g.saveGState(); g.translateBy(x: 7, y: -13); g.addPath(path)
    g.setLineCap(.round); g.setStrokeColor(rgb(0.02, 0.03, 0.07, 0.7)); g.setLineWidth(58); g.strokePath(); g.restoreGState()
    g.addPath(path); g.setLineCap(.round); g.setLineWidth(54); g.setStrokeColor(color); g.strokePath()
    // The plies of the twisted thread.
    g.saveGState()
    g.addPath(path.copy(strokingWithWidth: 54, lineCap: .round, lineJoin: .round, miterLimit: 10)); g.clip()
    g.addPath(path); g.setLineCap(.butt); g.setLineWidth(54); g.setLineDash(phase: 0, lengths: [6, 24])
    g.setStrokeColor(rgb(0, 0, 0, 0.20)); g.strokePath()
    g.addPath(path); g.setLineDash(phase: 0, lengths: []); g.setLineWidth(15); g.setStrokeColor(rgb(1, 1, 1, 0.22)); g.strokePath()
    g.restoreGState()
}
let blue = CGMutablePath()
blue.move(to: CGPoint(x: 235, y: 330)); blue.addCurve(to: CGPoint(x: 560, y: 262), control1: CGPoint(x: 330, y: 240), control2: CGPoint(x: 450, y: 225))
blue.move(to: CGPoint(x: 680, y: 322)); blue.addCurve(to: CGPoint(x: 790, y: 470), control1: CGPoint(x: 735, y: 355), control2: CGPoint(x: 775, y: 400))
thread(blue, rgb(0.33, 0.68, 0.98))
let red = CGMutablePath()
red.move(to: CGPoint(x: 240, y: 520))
red.addCurve(to: CGPoint(x: 470, y: 715), control1: CGPoint(x: 210, y: 690), control2: CGPoint(x: 370, y: 790))
red.addCurve(to: CGPoint(x: 588, y: 556), control1: CGPoint(x: 560, y: 650), control2: CGPoint(x: 465, y: 520))
thread(red, rgb(0.95, 0.31, 0.27))

g.saveGState()
g.translateBy(x: 560, y: 548); g.rotate(by: 0.60)
g.setShadow(offset: CGSize(width: 8, height: -16), blur: 10, color: rgb(0, 0, 0, 0.55))
let needle = CGMutablePath()
needle.move(to: CGPoint(x: 0, y: 25)); needle.addQuadCurve(to: CGPoint(x: 0, y: -25), control: CGPoint(x: -34, y: 0))
needle.addLine(to: CGPoint(x: 330, y: 0)); needle.closeSubpath()
g.addPath(needle); g.setFillColor(rgb(0.90, 0.92, 0.96)); g.fillPath()
g.setShadow(offset: .zero, blur: 0, color: nil)
g.move(to: CGPoint(x: 0, y: -25)); g.addLine(to: CGPoint(x: 330, y: 0)); g.addLine(to: CGPoint(x: 0, y: 0)); g.closePath()
g.setFillColor(rgb(0.58, 0.62, 0.70)); g.fillPath()
g.addPath(CGPath(roundedRect: CGRect(x: 8, y: -7, width: 66, height: 14), cornerWidth: 7, cornerHeight: 7, transform: nil))
g.setFillColor(rgb(0.10, 0.14, 0.25)); g.fillPath()
g.restoreGState()

try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
