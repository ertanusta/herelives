import AppKit

/// The picture to share: 1080 points wide, drawn at 1.5 times that to stay under 5 MB.
struct Picture {
    let epitaphs: [Epitaph]
    let more: Int

    /// - Parameter revealed: private projects to name.
    init(_ graves: [Grave], revealed: Set<Project>) {
        let (shown, more) = Graveyard.forPicture(graves)
        epitaphs = shown.map { Epitaph($0, revealed: revealed) }
        self.more = more
    }

    var hidden: Int { epitaphs.count(where: \.isHidden) }
    private var total: Int { epitaphs.count + more }
    private var columns: Int { [1, 1, 2, 2, 2, 2, 2][safe: epitaphs.count] ?? 3 }
    private var rows: Int { max(1, (epitaphs.count + columns - 1) / columns) }
    var size: NSSize { NSSize(width: 1080, height: rows > 3 ? 1440 : 1350) }

    /// On the main thread only: text drawn on several threads at once does not come out the same every time.
    @MainActor func png(scale: CGFloat = 1.5) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
        context.translateBy(x: 0, y: size.height * scale)
        context.scaleBy(x: scale, y: -scale)
        let saved = NSGraphicsContext.current
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        draw()
        NSGraphicsContext.current = saved
        return rep.representation(using: .png, properties: [:])!
    }

    /// Where each stone stands, in a context whose y axis points down.
    func stones() -> [NSRect] {
        let top: CGFloat = 226, bottom = size.height - 74, cell = NSSize(width: (size.width - 60) / CGFloat(columns), height: (bottom - top) / CGFloat(rows))
        // One or two rows of stones would look lost at full height.
        let height = min(cell.height - 24, rows == 1 ? 640 : 470), width = min(cell.width - 34, height * (rows > 3 ? 1.14 : 0.98))
        return epitaphs.indices.map { i in
            let row = i / columns, inRow = min(columns, epitaphs.count - row * columns)
            let x = size.width / 2 + (CGFloat(i % columns) - CGFloat(inRow - 1) / 2) * cell.width
            let base = bottom - CGFloat(rows - 1 - row) * cell.height - (rows == 1 ? 90 : 0)
            var dice = Dice(epitaphs[i].seed ^ 99)
            return NSRect(x: x - width / 2 + dice.roll(-5...5), y: base - height + dice.roll(-4...4), width: width, height: height)
        }
    }

    func draw() {
        let all = NSRect(origin: .zero, size: size), places = stones()
        Landscape.sky(in: NSRect(x: 0, y: 0, width: size.width, height: size.height * 0.62), moon: NSPoint(x: 948, y: 150), moonRadius: 64)
        let firstBase = places.first.map { $0.maxY } ?? 600, firstHeight = places.first?.height ?? 300
        Landscape.hill(in: all, crest: firstBase - firstHeight * 0.62, wave: 34, phase: 1, top: .hex(0x34325F), bottom: .hex(0x2A2950))
        Landscape.tree(foot: NSPoint(x: 64, y: firstBase - firstHeight * 0.32 + 60), height: 400, color: .hex(0x14152E), seed: 5)
        for row in 0..<rows {
            let members = places.indices.filter { $0 / columns == row }
            guard let base = members.map({ places[$0].maxY }).max() else { continue }
            let depth = CGFloat(row + 1) / CGFloat(rows)
            let crest = row == 0 ? base - firstHeight * 0.32 : base - places[members[0]].height - 6
            Landscape.hill(in: all, crest: crest, wave: row == 0 ? 20 : 9, phase: CGFloat(row) * 1.9 + 0.4,
                           top: NSColor.hex(0x2C3A5E).blended(withFraction: depth * 0.7, of: .hex(0x17263A))!, bottom: .hex(0x0C1624))
        }
        for i in places.indices where epitaphs[i].hasReturned { StoneArt.light(behind: places[i]) }
        for i in places.indices {
            let r = places[i]
            NSGradient(starting: .hex(0x000000, 0.45), ending: .hex(0x000000, 0))!
                .draw(in: NSBezierPath(ovalIn: NSRect(x: r.minX - 26, y: r.maxY - 16, width: r.width + 40, height: 34)), relativeCenterPosition: .zero)
            StoneArt.draw(epitaphs[i], in: r)
            Landscape.grass(at: r.maxY + 3, from: r.minX - 12, to: r.maxX + 12, size: 17, color: .hex(0x1D3A33), seed: epitaphs[i].seed)
            Landscape.grass(at: r.maxY + 7, from: r.minX - 6, to: r.maxX + 6, size: 11, color: .hex(0x2F5745), seed: epitaphs[i].seed ^ 3)
        }
        header()
        signature()
    }

    /// The iron gate, with the count on it.
    private func header() {
        let iron = NSColor.hex(0x05070F), lit = NSColor.hex(0x8D96C4, 0.5), y: CGFloat = 58, plate: CGFloat = 82
        let title = Ink.fit(total == 1 ? "HERE LIES 1 PROJECT" : "HERE LIE \(total) PROJECTS", largest: 58, smallest: 30, width: 640, lines: 1) { Ink.serif($0, .bold) }
        let board = NSRect(x: 540 - title.size.width / 2 - 34, y: y, width: title.size.width + 68, height: plate)
        // Spikes along the top.
        iron.setFill()
        for x in stride(from: board.minX + 14, through: board.maxX - 14, by: (board.width - 28) / 16) {
            let spike = NSBezierPath()
            spike.move(to: NSPoint(x: x - 5, y: y)); spike.line(to: NSPoint(x: x - 3, y: y - 14)); spike.line(to: NSPoint(x: x - 8, y: y - 18))
            spike.line(to: NSPoint(x: x, y: y - 36)); spike.line(to: NSPoint(x: x + 8, y: y - 18)); spike.line(to: NSPoint(x: x + 3, y: y - 14)); spike.line(to: NSPoint(x: x + 5, y: y))
            spike.close()
            spike.fill()
        }
        let path = NSBezierPath(roundedRect: board, xRadius: 8, yRadius: 8)
        path.fill()
        path.lineWidth = 2
        lit.setStroke()
        path.stroke()
        Ink.Fitted(text: title.text.colored(.hex(0xF6EBCB)), size: title.size).draw(centeredAt: 540, top: board.midY - title.size.height / 2, width: 700)
        guard more > 0 else { return }
        let note = Ink.fit("and \(more) more beyond the hill", largest: 27, smallest: 20, width: 400, lines: 1) { Ink.serif($0, .medium, italic: true) }
        let sign = NSRect(x: 540 - note.size.width / 2 - 22, y: board.maxY + 16, width: note.size.width + 44, height: 44)
        iron.setStroke()
        for x in [sign.minX + 26, sign.maxX - 26] {
            let chain = NSBezierPath()
            chain.move(to: NSPoint(x: x, y: board.maxY)); chain.line(to: NSPoint(x: x, y: sign.minY))
            chain.lineWidth = 4
            chain.stroke()
        }
        iron.setFill()
        let small = NSBezierPath(roundedRect: sign, xRadius: 6, yRadius: 6)
        small.fill()
        lit.setStroke()
        small.stroke()
        Ink.Fitted(text: note.text.colored(.hex(0xD9D3F0)), size: note.size).draw(centeredAt: 540, top: sign.midY - note.size.height / 2, width: 420)
    }

    private func signature() {
        let text = NSMutableAttributedString(string: "herelives", attributes: [.font: Ink.serif(26, .semibold), .foregroundColor: NSColor.hex(0xAFC0D8), .kern: 1])
        text.addAttribute(.foregroundColor, value: Ink.gold, range: NSRange(location: 6, length: 1))
        text.draw(at: NSPoint(x: 540 - text.size().width / 2, y: size.height - 46))
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
