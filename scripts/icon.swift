// Draws the app icon: a gravestone whose LIES has been corrected to LIVES.
// scripts/icon.sh compiles this with Sources/Scene and writes assets/icon.png and assets/HereLives.icns.
import AppKit

/// Laid out on a 1024-point canvas whose y axis points down, with Apple's usual margin around the tile.
func drawIcon() {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    Ink.keepingState {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
        shadow.shadowOffset = NSSize(width: 0, height: -10)
        shadow.shadowBlurRadius = 20
        shadow.set()
        NSColor.hex(0x141C45).setFill()
        tile.fill()
    }
    tile.addClip()
    let all = NSRect(x: 100, y: 100, width: 824, height: 824)
    NSGradient(colorsAndLocations: (.hex(0x0A1030), 0), (.hex(0x2B2F66), 0.6), (.hex(0x7D5E8C), 1))!.draw(in: all, angle: 90)
    StoneArt.light(behind: NSRect(x: 262, y: 230, width: 500, height: 560))
    Landscape.hill(in: all, crest: 748, wave: 14, phase: 0.6, top: .hex(0x24345A), bottom: .hex(0x0C1624))

    let move = NSAffineTransform()
    move.translateX(by: 262, yBy: 232)
    move.scale(by: 500 / 300.0)
    Ink.keepingState {
        move.concat()
        let shape = StoneArt.outline(0, 338), side = shape.copy() as! NSBezierPath
        side.transform(using: AffineTransform(translationByX: -12, byY: 0))
        NSColor.hex(0x3B4656).setFill()
        side.fill()
        NSGradient(starting: .hex(0xF8EFDA), ending: .hex(0xC6B48F))!.draw(in: shape, angle: 105)
        func text(_ s: String) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: Ink.serif(80, .heavy), .foregroundColor: StoneArt.ink]) }
        let before = text("LI"), after = text("ES"), gap: CGFloat = 60, start = 150 - (before.size().width + gap + after.size().width) / 2
        before.draw(at: NSPoint(x: start, y: 126))
        after.draw(at: NSPoint(x: start + before.size().width + gap, y: 126))
        let x = start + before.size().width + gap / 2, v = NSBezierPath()
        v.move(to: NSPoint(x: x - 32, y: 92))
        v.curve(to: NSPoint(x: x, y: 206), controlPoint1: NSPoint(x: x - 22, y: 134), controlPoint2: NSPoint(x: x - 10, y: 174))
        v.curve(to: NSPoint(x: x + 38, y: 80), controlPoint1: NSPoint(x: x + 10, y: 164), controlPoint2: NSPoint(x: x + 20, y: 118))
        v.lineWidth = 21
        v.lineCapStyle = .round
        v.lineJoinStyle = .round
        NSColor.hex(0xD63A20).setStroke()
        v.stroke()
    }
    Landscape.grass(at: 800, from: 232, to: 792, size: 46, color: .hex(0x1D3A33), seed: 4)
    Landscape.grass(at: 808, from: 244, to: 780, size: 30, color: .hex(0x2F5745), seed: 9)
}

func png(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext, scale = CGFloat(pixels) / 1024
    context.translateBy(x: 0, y: CGFloat(pixels))
    context.scaleBy(x: scale, y: -scale)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    drawIcon()
    return rep.representation(using: .png, properties: [:])!
}

@main struct Icon {
    static func main() throws {
        let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("HereLives-\(getpid()).iconset")
        try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            try png(size).write(to: iconset.appendingPathComponent("icon_\(size)x\(size).png"))
            try png(size * 2).write(to: iconset.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
        }
        try png(512).write(to: URL(fileURLWithPath: "assets/icon.png"))
        let tool = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", iconset.path, "-o", "assets/HereLives.icns"])
        tool.waitUntilExit()
        try FileManager.default.removeItem(at: iconset)
        exit(tool.terminationStatus)
    }
}
