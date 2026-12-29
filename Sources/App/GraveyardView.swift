import AppKit

/// The sky stays in place while the graveyard scrolls past it. Covers only what shows above the hills, to save memory.
final class SkyView: NSView {
    static let share: CGFloat = 0.36 // of the window's height
    override var isFlipped: Bool { true }
    override init(frame: NSRect) { super.init(frame: frame); clipsToBounds = true }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        let full = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height / Self.share)
        Landscape.sky(in: NSRect(x: 0, y: 0, width: full.width, height: full.height * 0.62), moon: NSPoint(x: bounds.width - 130, y: 104), moonRadius: 44)
        Landscape.hill(in: full, crest: full.height * 0.25, wave: 18, phase: 2.2, top: .hex(0x34325F), bottom: .hex(0x2A2950))
    }
}

/// Three rows of stones on three hills, oldest on the left.
final class GraveyardView: NSView {
    private var stones: [StoneView] = []
    override var isFlipped: Bool { true }
    var open: (Grave) -> Void = { _ in }
    static let frontHill: CGFloat = 0.695, frontWave: CGFloat = 9, frontPhase: CGFloat = 2.3

    static func width(count: Int, height: CGFloat) -> CGFloat { step(height) * (CGFloat(count) + 2.4) }
    private static func step(_ height: CGFloat) -> CGFloat { height * 0.078 }

    /// The stone's place in a graveyard of this height.
    static func place(_ index: Int, height: CGFloat) -> NSRect {
        // Nearer rows are a little larger.
        let row = index % 3, size = NSSize(width: height * [0.205, 0.212, 0.22][row], height: height * [0.2, 0.21, 0.22][row])
        let x = step(height) * (CGFloat(index) + 1.7), base = height * [0.4, 0.655, 0.92][row]
        return NSRect(x: x - size.width / 2, y: base - size.height, width: size.width, height: size.height)
    }

    func show(_ graves: [Grave], animated: Bool) {
        stones.forEach { $0.removeFromSuperview() }
        stones = graves.map { grave in StoneView(grave) { [weak self] in self?.open(grave) } }
        stones.forEach(addSubview)
        layoutStones()
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        for (i, stone) in stones.enumerated() {
            let end = stone.frame.origin
            stone.alphaValue = 0
            stone.setFrameOrigin(NSPoint(x: end.x, y: end.y + 46))
            DispatchQueue.main.asyncAfter(deadline: .now() + min(0.09 * Double(i), 1.6)) {
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.55
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    stone.animator().alphaValue = 1
                    stone.animator().setFrameOrigin(end)
                }
            }
        }
    }

    /// Fills the window's height, and at least its width.
    func fit(_ visible: NSSize) {
        let size = NSSize(width: max(visible.width, Self.width(count: stones.count, height: visible.height)), height: visible.height)
        guard size != frame.size else { return }
        setFrameSize(size)
        layoutStones()
    }

    private func layoutStones() {
        let shift = max(0, (bounds.width - Self.width(count: stones.count, height: bounds.height)) / 2)
        for (i, stone) in stones.enumerated() { stone.place(Self.place(i, height: bounds.height).offsetBy(dx: shift, dy: 0)) }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let h = bounds.height
        for (i, x) in stride(from: 0.12 * h, to: bounds.width, by: 1.45 * h).enumerated() {
            Landscape.tree(foot: NSPoint(x: x, y: h * 0.33), height: h * 0.32, color: .hex(0x14152E), seed: UInt64(i + 3))
        }
        Landscape.hill(in: bounds, crest: h * 0.29, wave: 12, phase: 0.4, top: .hex(0x2B395D), bottom: .hex(0x16233A))
        Landscape.hill(in: bounds, crest: h * 0.44, wave: 9, phase: 1.3, top: .hex(0x253557), bottom: .hex(0x101C2F))
        Landscape.hill(in: bounds, crest: h * Self.frontHill, wave: Self.frontWave, phase: Self.frontPhase, top: .hex(0x203050), bottom: .hex(0x0B1523))
        for stone in stones where stone.grave.returnedAs != nil { StoneArt.light(behind: stone.stone) }
    }
}

/// Lets an ordinary mouse wheel walk through the graveyard.
final class SidewaysScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        guard abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX), let page = documentView else { return super.scrollWheel(with: event) }
        let move = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 24)
        let x = min(max(0, contentView.bounds.minX - move), max(0, page.frame.width - contentView.bounds.width))
        contentView.scroll(to: NSPoint(x: x, y: 0))
        reflectScrolledClipView(contentView)
    }
}
