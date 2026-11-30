// Draws the app icon and writes Resources/AppIcon.icns.
// Usage: swift tools/make-icon.swift   (from the repo root)
import AppKit

func draw(size s: CGFloat) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(s), pixelsHigh: Int(s),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: s, height: s)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let u = s / 1024 // design on a 1024 grid

    // Background tile (macOS icon grid: 824pt tile centred in 1024)
    let tile = NSRect(x: 100 * u, y: 100 * u, width: 824 * u, height: 824 * u)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185 * u, yRadius: 185 * u)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowOffset = NSSize(width: 0, height: -10 * u)
    shadow.shadowBlurRadius = 24 * u
    shadow.set()
    NSColor(calibratedRed: 0.10, green: 0.13, blue: 0.18, alpha: 1).setFill()
    tilePath.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(calibratedRed: 0.20, green: 0.25, blue: 0.33, alpha: 1),
               ending: NSColor(calibratedRed: 0.07, green: 0.09, blue: 0.13, alpha: 1))!
        .draw(in: tilePath, angle: -90)

    // Battery body
    let body = NSRect(x: 250 * u, y: 330 * u, width: 470 * u, height: 364 * u)
    let bodyPath = NSBezierPath(roundedRect: body, xRadius: 64 * u, yRadius: 64 * u)
    bodyPath.lineWidth = 34 * u
    NSColor(calibratedWhite: 0.92, alpha: 1).setStroke()
    bodyPath.stroke()
    // Terminal
    NSColor(calibratedWhite: 0.92, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 742 * u, y: 440 * u, width: 46 * u, height: 144 * u),
                 xRadius: 20 * u, yRadius: 20 * u).fill()

    // Charge fill (green gradient)
    let fillRect = body.insetBy(dx: 44 * u, dy: 44 * u)
    let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 30 * u, yRadius: 30 * u)
    NSGradient(starting: NSColor(calibratedRed: 0.36, green: 0.90, blue: 0.47, alpha: 1),
               ending: NSColor(calibratedRed: 0.12, green: 0.68, blue: 0.33, alpha: 1))!
        .draw(in: fillPath, angle: -90)

    // Lightning bolt, cut out of the fill
    let cx = body.midX, cy = body.midY
    let bolt = NSBezierPath()
    let pts: [(CGFloat, CGFloat)] = [(24, 118), (-66, -8), (-4, -8), (-24, -118), (66, 8), (4, 8)]
    for (i, p) in pts.enumerated() {
        let pt = NSPoint(x: cx + p.0 * u, y: cy + p.1 * u)
        i == 0 ? bolt.move(to: pt) : bolt.line(to: pt)
    }
    bolt.close()
    bolt.lineJoinStyle = .round
    bolt.lineWidth = 22 * u
    NSColor(calibratedRed: 0.10, green: 0.13, blue: 0.18, alpha: 1).setStroke()
    bolt.stroke()
    NSColor.white.setFill()
    bolt.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        let png = draw(size: CGFloat(base * scale)).representation(using: .png, properties: [:])!
        try png.write(to: iconset.appendingPathComponent(name))
    }
}
try draw(size: 1024).representation(using: .png, properties: [:])!
    .write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))

let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try p.run(); p.waitUntilExit()
print(p.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
