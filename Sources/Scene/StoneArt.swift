import AppKit

/// Draws one gravestone. Measures are for a stone 300 wide, then scaled.
enum StoneArt {
    static func draw(_ epitaph: Epitaph, in rect: NSRect, tilt: Bool = true) {
        let unit = rect.width / 300, height = rect.height / unit
        var dice = Dice(epitaph.seed)
        Ink.keepingState {
            let move = NSAffineTransform()
            move.translateX(by: rect.midX, yBy: rect.maxY)
            if tilt { move.rotate(byDegrees: dice.roll(-1.6...1.6)) }
            move.scale(by: unit)
            move.translateX(by: -150, yBy: -height)
            move.concat()
            let shape = outline(Int(dice.next() % 5), height)
            body(shape, height, &dice, warm: epitaph.hasReturned)
            engrave(epitaph, height)
        }
    }

    /// The light behind a project that came back. Drawn before any stone, so that it falls on none of them.
    static func light(behind rect: NSRect) {
        Ink.keepingState {
            let move = NSAffineTransform()
            move.translateX(by: rect.minX, yBy: rect.minY)
            move.scale(by: rect.width / 300)
            move.concat()
            rays(from: NSPoint(x: 150, y: rect.height / rect.width * 300 * 0.45))
        }
    }

    private static func rays(from center: NSPoint) {
        Ink.glow(center, 290, [.hex(0xFFE3A0, 0.85), .hex(0xFFC35A, 0.4), .hex(0xFFB347, 0)])
        for i in 0..<18 {
            let ray = NSBezierPath(), angle = CGFloat(i) / 18 * 2 * .pi, spread: CGFloat = 0.05
            ray.move(to: center)
            for a in [angle - spread, angle + spread] { ray.line(to: NSPoint(x: center.x + cos(a) * 270, y: center.y + sin(a) * 270)) }
            ray.close()
            Ink.keepingState {
                ray.addClip()
                Ink.glow(center, 270, [.hex(0xFFF0C0, 0.45), .hex(0xFFD98A, 0)])
            }
        }
    }

    private static func outline(_ kind: Int, _ height: CGFloat) -> NSBezierPath {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: 8, y: height))
        func curve(_ x: CGFloat, _ y: CGFloat, _ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat)) {
            p.curve(to: NSPoint(x: x, y: y), controlPoint1: NSPoint(x: a.0, y: a.1), controlPoint2: NSPoint(x: b.0, y: b.1))
        }
        func line(_ x: CGFloat, _ y: CGFloat) { p.line(to: NSPoint(x: x, y: y)) }
        switch kind {
        case 0: // round
            line(8, 86); curve(150, 0, (8, 28), (72, 0)); curve(292, 86, (228, 0), (292, 28))
        case 1: // pointed
            line(8, 78); curve(150, 0, (40, 48), (104, 26)); curve(292, 78, (196, 26), (260, 48))
        case 2: // shouldered
            line(8, 46); line(46, 46); curve(150, 0, (52, 16), (96, 0)); curve(254, 46, (204, 0), (248, 16)); line(292, 46)
        case 3: // slab
            line(8, 28); curve(32, 6, (8, 14), (18, 6)); line(268, 6); curve(292, 28, (282, 6), (292, 14))
        default: // scrolled
            line(8, 62); curve(58, 34, (8, 36), (34, 28)); curve(150, 0, (90, 40), (100, 0)); curve(242, 34, (200, 0), (210, 40)); curve(292, 62, (266, 28), (292, 36))
        }
        line(292, height)
        p.close()
        return p
    }

    private static func body(_ shape: NSBezierPath, _ height: CGFloat, _ dice: inout Dice, warm: Bool) {
        // The side facing away from the moon.
        let side = shape.copy() as! NSBezierPath
        side.transform(using: AffineTransform(translationByX: -9, byY: 3))
        NSColor.hex(0x3B4656).setFill()
        side.fill()

        let shades = [(0xDCE3EA, 0xA3AFBD), (0xD5DEE3, 0x9BABB4), (0xE0E0E4, 0xA9A9B8), (0xD3DBE8, 0x98A5BD)][Int(dice.next() % 4)]
        Ink.keepingState {
            shape.addClip()
            NSGradient(starting: warm ? .hex(0xF6EBD2) : .hex(shades.0), ending: warm ? .hex(0xC2B08E) : .hex(shades.1))!
                .draw(in: NSRect(x: 0, y: 0, width: 300, height: height), angle: 105)
            for _ in 0..<150 {
                let r = dice.roll(0.5...1.7)
                NSColor.hex(dice.roll(0...1) > 0.5 ? 0x2B3645 : 0xFFFFFF, dice.roll(0.06...0.2)).setFill()
                NSBezierPath(ovalIn: NSRect(x: dice.roll(8...292), y: dice.roll(0...height), width: r * 2, height: r * 2)).fill()
            }
            // Moss creeps up from the ground, away from the words.
            for _ in 0..<26 {
                let left = dice.roll(0...1) > 0.5, r = dice.roll(5...15), away = dice.roll(0...54)
                NSColor.hex(0x4F6B3C, 0.32).setFill()
                NSBezierPath(ovalIn: NSRect(x: (left ? 8 + away : 292 - away) - r, y: height - dice.roll(0...max(6, 40 - away * 0.6)) - r, width: r * 2, height: r * 1.7)).fill()
            }
            // A crack from one edge.
            let crack = NSBezierPath(), right = dice.roll(0...1) > 0.5
            var point = NSPoint(x: right ? 292 : 8, y: height * dice.roll(0.62...0.8))
            crack.move(to: point)
            for _ in 0..<4 {
                point.x += (right ? -1 : 1) * dice.roll(3...8)
                point.y += dice.roll(4...13)
                crack.line(to: point)
            }
            crack.lineWidth = 1.6
            NSColor.hex(0x2B3645, 0.5).setStroke()
            crack.stroke()
        }
        // Moonlight on the edge.
        shape.lineWidth = 2
        NSColor.hex(0xFFFFFF, 0.55).setStroke()
        Ink.keepingState { shape.addClip(); shape.lineWidth = 4; shape.stroke() }
    }

    private static let ink = NSColor.hex(0x18202B)

    private static func carve(_ text: Ink.Fitted, top: CGFloat, width: CGFloat, alpha: CGFloat = 1) {
        Ink.Fitted(text: text.text.colored(.hex(0xFFFFFF, 0.55 * alpha)), size: text.size).draw(centeredAt: 150, top: top + 1.3, width: width)
        Ink.Fitted(text: text.text.colored(ink.withAlphaComponent(alpha)), size: text.size).draw(centeredAt: 150, top: top, width: width)
    }

    private static func engrave(_ e: Epitaph, _ height: CGFloat) {
        let width: CGFloat = 256
        hereLies(at: 32, returned: e.hasReturned)

        let plaque = e.hasReturned ? 40.0 : 0, bottom = height - 16 - plaque
        let name = Ink.fit(e.name.map(Ink.breakable) ?? "Unnamed", largest: 42, smallest: 19, width: width, lines: 2, height: 74) {
            Ink.serif($0, e.isHidden ? .medium : .bold, italic: e.isHidden)
        }
        let facts = Ink.fit("\(e.years)  ·  \(e.commitCount)", largest: 20, smallest: 14, width: width, lines: 1) { Ink.serif($0, .semibold) }
        let room = bottom - 60 - name.size.height - facts.size.height - 14
        let words = e.words.map { Ink.fit("“\($0)”", largest: $0.count < 4 ? 40 : 27, smallest: 19, width: width - 8, lines: 5, height: room, closing: "”") { Ink.serif($0, .medium, italic: true) } }
        let last = words?.size.height ?? 26
        // What is left over opens the lines up a little and centers the rest.
        let spare = max(0, bottom - 60 - name.size.height - facts.size.height - last), gap = min(20, spare / 4)
        var y = 60 + (spare - 2 * gap) * 0.38

        carve(name, top: y, width: width + 4, alpha: e.isHidden ? 0.62 : 1)
        y += name.size.height + gap * 0.45
        carve(facts, top: y, width: width + 4, alpha: 0.88)
        y += facts.size.height + gap * 1.2
        if let words { carve(words, top: y, width: width) } else if e.isHidden { wornLines(at: y + 6) }
        if e.hasReturned { returnedPlaque(e, height) }
    }

    /// "HERE LIES"; for a project that came back, someone has squeezed in a V.
    private static func hereLies(at y: CGFloat, returned: Bool) {
        func text(_ s: String) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: Ink.serif(18, .bold), .kern: 4]) }
        func put(_ s: String, _ x: CGFloat) {
            text(s).colored(.hex(0xFFFFFF, 0.5)).draw(at: NSPoint(x: x, y: y + 1.2))
            text(s).colored(ink).draw(at: NSPoint(x: x, y: y))
        }
        let before = text("HERE LI").size().width, after = text("ES").size().width, gap: CGFloat = returned ? 19 : 0
        let start = 150 - (before + gap + after - 4) / 2
        put("HERE LI", start)
        put("ES", start + before + gap)
        guard returned else { return }
        let x = start + before + gap / 2 - 2, red = NSColor.hex(0xC2341D)
        let marks = NSBezierPath()
        marks.move(to: NSPoint(x: x - 10, y: y - 9))
        marks.curve(to: NSPoint(x: x, y: y + 19), controlPoint1: NSPoint(x: x - 7, y: y + 2), controlPoint2: NSPoint(x: x - 3, y: y + 12))
        marks.curve(to: NSPoint(x: x + 12, y: y - 12), controlPoint1: NSPoint(x: x + 3, y: y + 8), controlPoint2: NSPoint(x: x + 6, y: y - 3))
        marks.lineWidth = 4.6
        marks.lineCapStyle = .round
        marks.lineJoinStyle = .round
        red.setStroke()
        marks.stroke()
    }

    /// Where a private project's words would be.
    private static func wornLines(at y: CGFloat) {
        for (i, width) in [150, 96].enumerated() {
            let line = NSBezierPath(roundedRect: NSRect(x: 150 - CGFloat(width) / 2, y: y + CGFloat(i) * 17, width: CGFloat(width), height: 7), xRadius: 3.5, yRadius: 3.5)
            ink.withAlphaComponent(0.2).setFill()
            line.fill()
        }
    }

    private static func returnedPlaque(_ e: Epitaph, _ height: CGFloat) {
        let year = e.returnedOn.map { ", \(Calendar(identifier: .gregorian).component(.year, from: $0))" } ?? ""
        let plate = NSRect(x: 16, y: height - 48, width: 268, height: 36)
        let path = NSBezierPath(roundedRect: plate, xRadius: 6, yRadius: 6)
        NSGradient(starting: .hex(0xFFE29A), ending: .hex(0xE0A23A))!.draw(in: path, angle: 90)
        NSColor.hex(0x8A5A12).setStroke()
        path.lineWidth = 1.5
        path.stroke()
        let text = Ink.fit((e.returnedAs.map { "now \($0)" } ?? "it came back") + year, largest: 21, smallest: 14, width: 252, lines: 1) { Ink.serif($0, .bold) }
        Ink.Fitted(text: text.text.colored(.hex(0x3E2606)), size: text.size).draw(centeredAt: 150, top: plate.midY - text.size.height / 2, width: 254)
    }
}
