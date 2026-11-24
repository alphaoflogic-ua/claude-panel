// Draws Support/AppIcon.icns: three session rows, the first one waiting. Run: swift scripts/icon.swift
import AppKit

func draw(_ size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let unit = CGFloat(size) / 1024

    func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x * unit, y: y * unit, width: w * unit, height: h * unit),
                     xRadius: r * unit, yRadius: r * unit)
    }
    NSGradient(starting: NSColor(srgbRed: 0.20, green: 0.23, blue: 0.30, alpha: 1),
               ending: NSColor(srgbRed: 0.10, green: 0.11, blue: 0.16, alpha: 1))!
        .draw(in: rounded(100, 100, 824, 824, 185), angle: -90)

    let orange = NSColor(srgbRed: 1.0, green: 0.62, blue: 0.25, alpha: 1)
    let gray = NSColor(srgbRed: 0.55, green: 0.60, blue: 0.70, alpha: 1)
    for (y, color, width) in [(640.0, orange, 400.0), (452.0, gray, 460.0), (264.0, gray, 320.0)] {
        color.setFill()
        rounded(220, y, 120, 120, 60).fill()
        color.withAlphaComponent(0.85).setFill()
        rounded(390, y + 28, width * 0.95, 64, 32).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try draw(base).write(to: set.appending(path: "icon_\(base)x\(base).png"))
    try draw(base * 2).write(to: set.appending(path: "icon_\(base)x\(base)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(filePath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", "Support/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
