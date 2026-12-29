import AppKit

/// One stone brought forward, over the darkened graveyard.
final class DetailView: NSView {
    private let grave: Grave
    private let close: () -> Void
    private let epitaph: Epitaph
    private let facts = NSTextField(wrappingLabelWithString: "")
    private let buttons = NSStackView()
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(_ grave: Grave, close: @escaping () -> Void) {
        self.grave = grave
        self.close = close
        epitaph = Epitaph(uncensored: grave)
        super.init(frame: .zero)
        func date(_ d: Date) -> String { d.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "en_GB"))) }
        var lines = ["First commit \(date(epitaph.born)), last commit \(date(epitaph.died))"]
        if let path = grave.project.path { lines.append((path as NSString).abbreviatingWithTildeInPath) }
        // The stone cuts long last words short.
        if let words = epitaph.words, words.count > 110 { lines.append("“\(words)”") }
        facts.stringValue = lines.joined(separator: "\n")
        facts.alignment = .center
        facts.textColor = .hex(0xD5DBF0)
        facts.font = .systemFont(ofSize: 13)
        facts.isSelectable = true
        facts.maximumNumberOfLines = 7

        func button(_ title: String, _ action: Selector) { buttons.addArrangedSubview(NSButton(title: title, target: self, action: action)) }
        if grave.project.path != nil { button("Show in Finder", #selector(showInFinder)) }
        if isOnGitHub(grave.project) { button("Open on GitHub", #selector(openGrave)) }
        if let next = grave.returnedAs, isOnGitHub(next) { button("Open \(epitaph.returnedAs ?? "")", #selector(openReturned)) }
        button("Close", #selector(closeClicked))
        addSubview(facts)
        addSubview(buttons)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func isOnGitHub(_ project: Project) -> Bool { project.remote?.hasPrefix("github.com/") == true }

    private var stone: NSRect {
        let height = min(bounds.height * 0.6, 460)
        return NSRect(x: bounds.midX - height * 0.49, y: bounds.height * 0.09 + 20, width: height * 0.98, height: height)
    }
    override func layout() {
        super.layout()
        let width = min(bounds.width - 60, 560), height = facts.sizeThatFits(NSSize(width: width, height: 200)).height
        facts.frame = NSRect(x: bounds.midX - width / 2, y: stone.maxY + 20, width: width, height: height)
        let size = buttons.fittingSize
        buttons.frame = NSRect(x: bounds.midX - size.width / 2, y: facts.frame.maxY + 14, width: size.width, height: size.height)
    }
    override func setFrameSize(_ size: NSSize) { super.setFrameSize(size); needsLayout = true; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.hex(0x050816, 0.93).setFill()
        bounds.fill()
        if epitaph.hasReturned { StoneArt.light(behind: stone) }
        StoneArt.draw(epitaph, in: stone, tilt: false)
    }

    private func open(_ project: Project?) {
        if let remote = project?.remote, let url = URL(string: "https://\(remote)") { NSWorkspace.shared.open(url) }
    }
    @objc private func openGrave() { open(grave.project) }
    @objc private func openReturned() { open(grave.returnedAs) }
    @objc private func showInFinder() {
        if let path = grave.project.path { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
    }
    @objc private func closeClicked() { close() }
    override func cancelOperation(_ sender: Any?) { close() }
    override func keyDown(with event: NSEvent) { if event.keyCode == 53 { close() } else { super.keyDown(with: event) } }
    override func mouseUp(with event: NSEvent) { if !stone.contains(convert(event.locationInWindow, from: nil)) { close() } }
    // Keeps clicks and scrolling from reaching the graveyard behind.
    override func mouseDown(with event: NSEvent) {}
    override func scrollWheel(with event: NSEvent) {}
}
