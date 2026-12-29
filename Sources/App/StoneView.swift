import AppKit

/// One stone in the window. Its frame leaves room around the stone for the tilt and the grass.
final class StoneView: NSView {
    private static let margin: CGFloat = 0.12 // of the stone's width
    let grave: Grave
    private(set) var stone = NSRect.zero // in the graveyard
    private let epitaph: Epitaph
    private let click: () -> Void
    private var hovered = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }

    init(_ grave: Grave, click: @escaping () -> Void) {
        self.grave = grave
        self.click = click
        epitaph = Epitaph(uncensored: grave)
        super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel([epitaph.name ?? "", epitaph.years, epitaph.commitCount, epitaph.words.map { "last words: \($0)" } ?? "",
                               epitaph.returnedAs.map { "here lives: \($0)" } ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    func place(_ stone: NSRect) {
        self.stone = stone
        frame = stone.insetBy(dx: -stone.width * Self.margin, dy: -stone.width * Self.margin)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let side = stone.width * Self.margin, size = stone.width / 17, ground = bounds.maxY - side
        let place = bounds.insetBy(dx: side, dy: side)
        StoneArt.draw(epitaph, in: place.offsetBy(dx: 0, dy: hovered ? -5 : 0))
        Landscape.grass(at: ground + 2, from: place.minX - 9, to: place.maxX + 9, size: size, color: .hex(0x1D3A33), seed: epitaph.seed)
        Landscape.grass(at: ground + 5, from: place.minX - 5, to: place.maxX + 5, size: size * 0.65, color: .hex(0x2F5745), seed: epitaph.seed ^ 3)
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func mouseEntered(with event: NSEvent) { hovered = true }
    override func mouseExited(with event: NSEvent) { hovered = false }
    override func mouseUp(with event: NSEvent) { if bounds.contains(convert(event.locationInWindow, from: nil)) { click() } }
    override func accessibilityPerformPress() -> Bool { click(); return true }
}
