import AppKit

@MainActor
final class MainWindow: NSObject, NSWindowDelegate, NSToolbarDelegate, NSToolbarItemValidation, NSMenuItemValidation {
    let window: NSWindow
    private let content = NSView(frame: NSRect(x: 0, y: 0, width: 1120, height: 700))
    private let sky = SkyView(), scroll = SidewaysScrollView(), graveyard = GraveyardView()
    private let message = NSTextField(wrappingLabelWithString: ""), hint = NSTextField(labelWithString: "")
    private let walk = WalkView()
    private var detail: DetailView?
    private var graves: [Grave] = []
    private var scanning = false

    override init() {
        window = NSWindow(contentRect: content.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
        super.init()
        window.title = "Here Lives"
        window.appearance = NSAppearance(named: .darkAqua)
        window.titlebarAppearsTransparent = true
        window.depthLimit = .twentyfourBitRGB // deeper color doubles the memory and adds nothing here
        window.minSize = NSSize(width: 780, height: 640)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .hex(0x0B1523) // shows below the graveyard when macOS keeps the scroll bar visible
        window.contentView = content
        window.delegate = self
        let toolbar = NSToolbar(identifier: "main")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar

        scroll.drawsBackground = false
        scroll.hasHorizontalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.verticalScrollElasticity = .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = graveyard
        graveyard.open = { [weak self] in self?.bringForward($0) }
        scroll.frame = content.bounds
        scroll.autoresizingMask = [.width, .height]
        for view in [sky, scroll, walk] as [NSView] { content.addSubview(view) }
        message.alignment = .center
        message.font = Ink.serif(24, .medium)
        message.textColor = .hex(0xF6EBCB)
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .hex(0xB9C2E0)
        hint.alignment = .center
        content.addSubview(message)
        content.addSubview(hint)
        layout()
    }

    func windowDidResize(_ notification: Notification) { layout() }
    private func layout() {
        let size = content.bounds.size
        let height = (size.height * SkyView.share).rounded(.up)
        sky.frame = NSRect(x: 0, y: size.height - height, width: size.width, height: height)
        walk.frame = content.bounds
        graveyard.fit(scroll.contentSize)
        message.frame = NSRect(x: size.width / 2 - 260, y: size.height * 0.62, width: 520, height: 70)
        hint.frame = NSRect(x: 20, y: 18, width: size.width - 40, height: 18)
        detail?.frame = content.bounds
    }

    func scan() {
        guard !scanning else { return }
        putBack()
        graves = []
        graveyard.show([], animated: false)
        hint.stringValue = ""
        guard Tool.git != nil else { return say("git is missing. Install it by running xcode-select --install in Terminal.") }
        scanning = true
        say("Walking among your projects…")
        walk.start()
        let started = Date()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Scan.run(folder: nil, github: true)
            // Long enough for the walk not to be a flash.
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, 1.2 + started.timeIntervalSinceNow)) {
                self.scanning = false
                self.walk.stop()
                malloc_zone_pressure_relief(nil, 0) // gives back what reading the histories took
                self.show(result, animated: true)
            }
        }
    }

    func show(_ result: ScanResult, animated: Bool) {
        graves = Graveyard.graves(from: result.projects, now: Date(), deadAfter: .default)
        let isLost = !result.projects.contains { $0.isMine && !$0.isFork }
        say(graves.isEmpty ? Graveyard.noGraves(result.projects) + (isLost ? " Use Add Folder to show where they are." : "") : "")
        hint.stringValue = switch result.github {
        case .noTool: "To include your GitHub projects, run in Terminal: brew install gh && gh auth login"
        case .noAnswer: "GitHub did not answer, so only projects on this Mac are here. To check, run in Terminal: gh auth status"
        case .included, .notAsked: ""
        }
        graveyard.show(graves, animated: animated)
        layout()
        window.toolbar?.validateVisibleItems()
    }
    private func say(_ text: String) { message.stringValue = text; message.isHidden = text.isEmpty }

    private func bringForward(_ grave: Grave) {
        putBack()
        let view = DetailView(grave) { [weak self] in self?.putBack() }
        view.frame = content.bounds
        content.addSubview(view)
        detail = view
        window.makeFirstResponder(view)
    }
    private func putBack() { detail?.removeFromSuperview(); detail = nil }

    @objc func sharePicture() {
        guard !graves.isEmpty, window.attachedSheet == nil else { return }
        let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 620), styleMask: [.titled], backing: .buffered, defer: true)
        sheet.isReleasedWhenClosed = false
        sheet.contentView = ShareView(graves) { [weak self, weak sheet] in if let sheet { self?.window.endSheet(sheet) } }
        window.beginSheet(sheet)
    }
    @objc func addFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.message = "Choose a folder that holds your projects."
        panel.beginSheetModal(for: window) { [weak self] answer in
            guard answer == .OK else { return }
            panel.urls.forEach { Folders.shared.add($0.path) }
            self?.scan()
        }
    }
    @objc func scanAgain() { scan() }

    // MARK: Toolbar and menus

    private static let items: [(id: String, label: String, icon: String, action: Selector)] = [
        ("add", "Add Folder", "folder.badge.plus", #selector(addFolder)),
        ("scan", "Scan Again", "arrow.clockwise", #selector(scanAgain)),
        ("share", "Share Picture", "square.and.arrow.up", #selector(sharePicture)),
    ]
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [.flexibleSpace] + Self.items.map { .init($0.id) } }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let entry = Self.items.first(where: { $0.id == id.rawValue }) else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = entry.label
        item.toolTip = entry.label
        item.image = NSImage(systemSymbolName: entry.icon, accessibilityDescription: entry.label)
        item.target = self
        item.action = entry.action
        item.isBordered = true
        return item
    }
    func validateToolbarItem(_ item: NSToolbarItem) -> Bool { isPossible(item.action) }
    func validateMenuItem(_ item: NSMenuItem) -> Bool { isPossible(item.action) }
    private func isPossible(_ action: Selector?) -> Bool { !scanning && (action != #selector(sharePicture) || !graves.isEmpty) }
}
