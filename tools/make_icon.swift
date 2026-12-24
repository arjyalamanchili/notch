// Draws the app icon and writes Resources/AppIcon.icns.
// Usage (from the project folder): swift tools/make_icon.swift
import AppKit
import SwiftUI

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, a])!
}
func gradient(_ c: [CGColor]) -> CGGradient { CGGradient(colorsSpace: space, colors: c as CFArray, locations: nil)! }

func draw(_ px: Int) -> Data {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // 1024-point canvas, origin top-left.
    ctx.scaleBy(x: CGFloat(px) / 1024, y: -CGFloat(px) / 1024)
    ctx.translateBy(x: 0, y: -1024)

    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = Path(roundedRect: tile, cornerRadius: 186, style: .continuous).cgPath

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(px) / 1024), blur: 24 * CGFloat(px) / 1024, color: color(0, 0.35))
    ctx.addPath(tilePath); ctx.setFillColor(color(0x7A3BFF)); ctx.fillPath()
    ctx.restoreGState()

    ctx.addPath(tilePath); ctx.clip()
    ctx.drawLinearGradient(gradient([color(0x5B3DF5), color(0xE0479E), color(0xFF9A4D)]),
                           start: CGPoint(x: 200, y: 100), end: CGPoint(x: 824, y: 924), options: [])

    // The notch: concave ears at the top edge, rounded bottom.
    let l: CGFloat = 290, r: CGFloat = 734, top: CGFloat = 100, bottom: CGFloat = 560, ear: CGFloat = 40, b: CGFloat = 120
    let notch = CGMutablePath()
    notch.move(to: CGPoint(x: l - ear, y: top))
    notch.addQuadCurve(to: CGPoint(x: l, y: top + ear), control: CGPoint(x: l, y: top))
    notch.addArc(tangent1End: CGPoint(x: l, y: bottom), tangent2End: CGPoint(x: r, y: bottom), radius: b)
    notch.addArc(tangent1End: CGPoint(x: r, y: bottom), tangent2End: CGPoint(x: r, y: top), radius: b)
    notch.addLine(to: CGPoint(x: r, y: top + ear))
    notch.addQuadCurve(to: CGPoint(x: r + ear, y: top), control: CGPoint(x: r, y: top))
    notch.closeSubpath()
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -14 * CGFloat(px) / 1024), blur: 50 * CGFloat(px) / 1024, color: color(0, 0.45))
    ctx.addPath(notch); ctx.setFillColor(color(0x08080A)); ctx.fillPath()
    ctx.restoreGState()

    // Visualizer bars.
    let heights: [CGFloat] = [110, 200, 270, 160, 90], w: CGFloat = 44, gap: CGFloat = 28
    var x = 512 - (w * 5 + gap * 4) / 2
    let bars = CGMutablePath()
    for h in heights {
        bars.addRoundedRect(in: CGRect(x: x, y: 335 - h / 2, width: w, height: h), cornerWidth: w / 2, cornerHeight: w / 2)
        x += w + gap
    }
    ctx.addPath(bars); ctx.clip()
    ctx.drawLinearGradient(gradient([color(0xB9A2FF), color(0xFF7DC0), color(0xFFC078)]),
                           start: CGPoint(x: 346, y: 0), end: CGPoint(x: 678, y: 0), options: [])

    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("Notch-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try draw(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try draw(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try p.run(); p.waitUntilExit()
if CommandLine.arguments.count > 1 { try draw(512).write(to: URL(fileURLWithPath: CommandLine.arguments[1])) }
if CommandLine.arguments.count > 2 { try draw(32).write(to: URL(fileURLWithPath: CommandLine.arguments[2])) }
try? FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
