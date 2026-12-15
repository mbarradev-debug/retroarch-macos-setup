// Build an .iconset from RetroArch's icon with an "ARCADE" band across the bottom.
//   swift make-icon.swift <RetroArch AppIcon.icns> <out.iconset>
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let base = NSImage(contentsOfFile: args[1]) else { print("usage: make-icon <icns> <out.iconset>"); exit(1) }
let out = URL(fileURLWithPath: args[2])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for (points, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for scale in scales {
        let px = points * scale
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { exit(1) }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let s = CGFloat(px)
        base.draw(in: NSRect(x: 0, y: 0, width: s, height: s))
        // Red band in the lower part of the icon's rounded square (macOS icon grid: ~10 % margin).
        let band = NSRect(x: s * 0.12, y: s * 0.13, width: s * 0.76, height: s * 0.22)
        NSColor(calibratedRed: 0.85, green: 0.10, blue: 0.12, alpha: 1).setFill()
        NSBezierPath(roundedRect: band, xRadius: s * 0.04, yRadius: s * 0.04).fill()
        if px >= 32 {
            let font = NSFont.systemFont(ofSize: s * 0.15, weight: .heavy)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white, .kern: s * 0.008]
            let text = NSAttributedString(string: "ARCADE", attributes: attrs)
            let size = text.size()
            text.draw(at: NSPoint(x: band.midX - size.width / 2, y: band.midY - size.height / 2))
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = scale == 1 ? "icon_\(points)x\(points).png" : "icon_\(points)x\(points)@2x.png"
        try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
    }
}
