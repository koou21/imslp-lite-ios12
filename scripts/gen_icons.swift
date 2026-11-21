import AppKit
import CoreGraphics
import Foundation

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

let specs: [(String, Int)] = [
    ("AppIcon60x60@2x.png", 120),
    ("AppIcon60x60@3x.png", 180),
    ("AppIcon76x76@2x~ipad.png", 152),
    ("AppIcon83.5x83.5@2x~ipad.png", 167),
]

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    let gctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = gctx
    let ctx = gctx.cgContext

    // Background gradient (deep royal navy to warm slate indigo)
    let cs = CGColorSpaceCreateDeviceRGB()
    let colors = [
        CGColor(colorSpace: cs, components: [0.09, 0.14, 0.28, 1.0])!,
        CGColor(colorSpace: cs, components: [0.16, 0.26, 0.50, 1.0])!
    ] as CFArray
    let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])

    // Subtle musical staff lines (5 lines across the icon)
    ctx.setStrokeColor(CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.16])!)
    ctx.setLineWidth(max(1.2, s * 0.012))
    let staffTop = s * 0.68
    let staffStep = s * 0.08
    for i in 0..<5 {
        let y = staffTop - CGFloat(i) * staffStep
        ctx.move(to: CGPoint(x: s * 0.08, y: y))
        ctx.addLine(to: CGPoint(x: s * 0.92, y: y))
    }
    ctx.strokePath()

    // Golden beamed eighth notes (clean vector drawing)
    let gold = CGColor(colorSpace: cs, components: [0.97, 0.80, 0.36, 1.0])!
    ctx.setFillColor(gold)
    ctx.setStrokeColor(gold)

    // Left note head
    ctx.saveGState()
    ctx.translateBy(x: s * 0.34, y: s * 0.34)
    ctx.rotate(by: 0.28)
    ctx.fillEllipse(in: CGRect(x: -s * 0.095, y: -s * 0.068, width: s * 0.19, height: s * 0.136))
    ctx.restoreGState()

    // Right note head
    ctx.saveGState()
    ctx.translateBy(x: s * 0.66, y: s * 0.40)
    ctx.rotate(by: 0.28)
    ctx.fillEllipse(in: CGRect(x: -s * 0.095, y: -s * 0.068, width: s * 0.19, height: s * 0.136))
    ctx.restoreGState()

    // Stems
    let stemW = max(3.0, s * 0.048)
    ctx.setLineWidth(stemW)
    ctx.setLineCap(.round)
    let x1 = s * 0.415
    let x2 = s * 0.735
    let top1 = s * 0.73
    let top2 = s * 0.80
    ctx.move(to: CGPoint(x: x1, y: s * 0.36))
    ctx.addLine(to: CGPoint(x: x1, y: top1))
    ctx.move(to: CGPoint(x: x2, y: s * 0.42))
    ctx.addLine(to: CGPoint(x: x2, y: top2))
    ctx.strokePath()

    // Top beam polygon
    let beamH = s * 0.095
    ctx.beginPath()
    ctx.move(to: CGPoint(x: x1 - stemW * 0.45, y: top1 + beamH * 0.4))
    ctx.addLine(to: CGPoint(x: x2 + stemW * 0.45, y: top2 + beamH * 0.4))
    ctx.addLine(to: CGPoint(x: x2 + stemW * 0.45, y: top2 - beamH * 0.6))
    ctx.addLine(to: CGPoint(x: x1 - stemW * 0.45, y: top1 - beamH * 0.6))
    ctx.closePath()
    ctx.fillPath()

    // Crisp "LITE" pill caption at bottom
    let attrs: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: s * 0.135, weight: .bold),
        .foregroundColor: NSColor(calibratedWhite: 1.0, alpha: 0.90),
    ]
    let str = NSAttributedString(string: "IMSLP", attributes: attrs)
    let tsize = str.size()
    str.draw(at: CGPoint(x: (s - tsize.width) / 2.0, y: s * 0.08))

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in specs {
    let data = renderIcon(size: px)
    let url = URL(fileURLWithPath: outDir).appendingPathComponent(name)
    try data.write(to: url)
    print("Generated \(name) (\(px)x\(px), \(data.count) bytes)")
}
