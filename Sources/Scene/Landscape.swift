import AppKit

enum Landscape {
    static func sky(in rect: NSRect, moon: NSPoint, moonRadius: CGFloat, seed: UInt64 = 7) {
        NSGradient(colorsAndLocations: (.hex(0x070B1F), 0), (.hex(0x141C45), 0.35), (.hex(0x3A3A70), 0.7), (.hex(0x7D5E8C), 1))!.draw(in: rect, angle: 90)
        var dice = Dice(seed)
        for _ in 0..<Int(rect.width * rect.height / 5200) {
            let r = dice.roll(0.5...1.7), x = dice.roll(rect.minX...rect.maxX), y = rect.minY + pow(dice.roll(0...1), 1.4) * rect.height * 0.8
            NSColor.hex(0xFFFFFF, dice.roll(0.25...0.95)).setFill()
            NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)).fill()
        }
        Ink.glow(moon, moonRadius * 4.2, [.hex(0xFFF4D6, 0.42), .hex(0xE9D7FF, 0.13), .hex(0xE9D7FF, 0)])
        let disc = NSBezierPath(ovalIn: NSRect(x: moon.x - moonRadius, y: moon.y - moonRadius, width: 2 * moonRadius, height: 2 * moonRadius))
        Ink.keepingState {
            disc.addClip()
            NSGradient(starting: .hex(0xFFFBEE), ending: .hex(0xEEDFB9))!.draw(in: disc, angle: 60)
            for (dx, dy, r) in [(-0.35, -0.2, 0.22), (0.3, 0.28, 0.28), (0.12, -0.45, 0.13), (-0.2, 0.45, 0.15), (0.5, -0.12, 0.1)] as [(CGFloat, CGFloat, CGFloat)] {
                NSColor.hex(0xC9B88D, 0.38).setFill()
                let c = r * moonRadius
                NSBezierPath(ovalIn: NSRect(x: moon.x + dx * moonRadius - c, y: moon.y + dy * moonRadius - c, width: 2 * c, height: 2 * c)).fill()
            }
        }
    }

    /// A hill across `rect` whose crest waves around `crest`.
    static func hill(in rect: NSRect, crest: CGFloat, wave: CGFloat, phase: CGFloat, top: NSColor, bottom: NSColor) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX, y: rect.maxY))
        for x in stride(from: rect.minX, through: rect.maxX + 12, by: 12) { path.line(to: NSPoint(x: x, y: crest + sway(x, phase) * wave)) }
        path.line(to: NSPoint(x: rect.maxX + 12, y: rect.maxY))
        path.close()
        NSGradient(starting: top, ending: bottom)!.draw(in: path, angle: 90)
        path.lineWidth = 2
        NSColor.hex(0xC8D4FF, 0.14).setStroke()
        path.stroke()
    }
    static func sway(_ x: CGFloat, _ phase: CGFloat) -> CGFloat { sin(x / 260 + phase) * 0.65 + sin(x / 97 + phase * 2.3) * 0.35 }

    static func fog(in rect: NSRect) {
        NSGradient(colorsAndLocations: (.hex(0xC9C6F2, 0), 0), (.hex(0xC9C6F2, 0.2), 0.5), (.hex(0xC9C6F2, 0), 1))!.draw(in: rect, angle: 90)
    }

    static func grass(at y: CGFloat, from start: CGFloat, to end: CGFloat, size: CGFloat, color: NSColor, seed: UInt64) {
        var dice = Dice(seed)
        color.setFill()
        var x = start
        while x < end {
            let tall = dice.roll(0.45...1) * size, lean = dice.roll(-0.35...0.35) * size, width = size * 0.13
            let blade = NSBezierPath()
            blade.move(to: NSPoint(x: x - width, y: y + size * 0.3))
            blade.curve(to: NSPoint(x: x + lean, y: y - tall), controlPoint1: NSPoint(x: x - width, y: y - tall * 0.3), controlPoint2: NSPoint(x: x + lean * 0.4, y: y - tall * 0.7))
            blade.curve(to: NSPoint(x: x + width, y: y + size * 0.3), controlPoint1: NSPoint(x: x + lean * 0.4 + width, y: y - tall * 0.5), controlPoint2: NSPoint(x: x + width, y: y - tall * 0.2))
            blade.fill()
            x += dice.roll(0.14...0.4) * size
        }
    }

    /// A bare tree growing up from `foot`.
    static func tree(foot: NSPoint, height: CGFloat, color: NSColor, seed: UInt64) {
        var dice = Dice(seed)
        color.setStroke()
        func branch(_ from: NSPoint, _ angle: CGFloat, _ length: CGFloat, _ width: CGFloat, _ level: Int) {
            let to = NSPoint(x: from.x + cos(angle) * length, y: from.y + sin(angle) * length)
            let bend = dice.roll(-0.18...0.18) * length, path = NSBezierPath()
            path.move(to: from)
            path.curve(to: to, controlPoint1: NSPoint(x: from.x + cos(angle) * length * 0.4 - sin(angle) * bend, y: from.y + sin(angle) * length * 0.4 + cos(angle) * bend),
                       controlPoint2: NSPoint(x: from.x + cos(angle) * length * 0.7 - sin(angle) * bend, y: from.y + sin(angle) * length * 0.7 + cos(angle) * bend))
            path.lineWidth = width
            path.lineCapStyle = .round
            path.stroke()
            guard level > 0 else { return }
            for side in [-1, 1] as [CGFloat] { branch(to, angle + side * dice.roll(0.25...0.75), length * dice.roll(0.62...0.82), width * 0.64, level - 1) }
        }
        branch(foot, -.pi / 2 + dice.roll(-0.1...0.1), height * 0.3, height * 0.055, 6)
    }
}
