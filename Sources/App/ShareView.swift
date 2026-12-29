import AppKit
import UniformTypeIdentifiers

/// Shows exactly the picture that will be shared, with a switch for each private project in it.
final class ShareView: NSView {
    private struct Choice { let project: Project, box: NSButton, dead: Project? }

    private let graves: [Grave]
    private let close: () -> Void
    private let preview = NSImageView()
    private var choices: [Choice] = []
    private(set) var png = Data()

    init(_ graves: [Grave], close: @escaping () -> Void) {
        self.graves = graves
        self.close = close
        super.init(frame: NSRect(x: 0, y: 0, width: 760, height: 620))
        preview.imageScaling = .scaleProportionallyUpOrDown
        preview.frame = NSRect(x: 20, y: 20, width: 435, height: 580)
        preview.setAccessibilityLabel("The picture that will be shared")
        addSubview(preview)

        func offer(_ project: Project, after dead: Project?) {
            guard !project.isPublic || (dead == nil && project.lastWords != project.githubWords) else { return }
            let name = Epitaph.clean(project.name) ?? "?"
            let box = NSButton(checkboxWithTitle: dead == nil ? name : "now \(name)", target: self, action: #selector(switched))
            box.toolTip = project.remote ?? project.path // tells projects with the same name apart
            box.lineBreakMode = .byTruncatingTail
            box.widthAnchor.constraint(lessThanOrEqualToConstant: 240).isActive = true
            choices.append(Choice(project: project, box: box, dead: dead))
        }
        for grave in Graveyard.forPicture(graves).shown {
            offer(grave.project, after: nil)
            if let next = grave.returnedAs { offer(next, after: grave.project) }
        }
        let title = NSTextField(labelWithString: "Private projects")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.frame = NSRect(x: 475, y: 578, width: 265, height: 20)
        let note = NSTextField(wrappingLabelWithString: choices.isEmpty ? "Everything in this picture is public."
            : "Hidden in the picture. Switch one on to show its name and last words.")
        note.textColor = .secondaryLabelColor
        note.font = .systemFont(ofSize: 12)
        note.frame = NSRect(x: 475, y: 540, width: 265, height: 34)
        addSubview(title)
        addSubview(note)

        let list = NSStackView(views: choices.map(\.box))
        list.orientation = .vertical
        list.alignment = .leading
        list.spacing = 8
        let height = list.fittingSize.height, scroll = NSScrollView(frame: NSRect(x: 475, y: 110, width: 265, height: 420))
        let page = Page(frame: NSRect(x: 0, y: 0, width: 250, height: max(420, height)))
        list.frame = NSRect(x: 2, y: 0, width: 246, height: height)
        page.addSubview(list)
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.documentView = page
        addSubview(scroll)

        let share = NSButton(title: "Share…", target: self, action: #selector(shareClicked)), done = NSButton(title: "Done", target: self, action: #selector(doneClicked))
        let save = NSButton(title: "Save…", target: self, action: #selector(saveClicked)), copy = NSButton(title: "Copy", target: self, action: #selector(copyClicked))
        share.sendAction(on: .leftMouseDown)
        done.keyEquivalent = "\u{1b}"
        for (i, button) in [share, save, copy, done].enumerated() {
            button.frame = NSRect(x: 471 + CGFloat(i % 2) * 136, y: 58 - CGFloat(i / 2) * 36, width: 132, height: 30)
            button.bezelStyle = .rounded
            addSubview(button)
        }
        render()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private final class Page: NSView { override var isFlipped: Bool { true } }

    @objc private func switched(_ box: NSButton) {
        // One project can have come back from two graves, and then has two switches.
        if let project = choices.first(where: { $0.box === box })?.project {
            for choice in choices where choice.project == project { choice.box.state = box.state }
        }
        render()
    }
    private func render() {
        let on = Set(choices.filter { $0.box.state == .on }.map(\.project))
        // A new name shows only on a stone whose old name shows.
        for choice in choices { if let dead = choice.dead { choice.box.isEnabled = dead.isPublic || on.contains(dead) } }
        png = Picture(graves, revealed: on).png()
        preview.image = NSImage(data: png)
    }
    @objc private func shareClicked(_ button: NSButton) {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("herelives.png")
        guard (try? png.write(to: file)) != nil else { return NSSound.beep() }
        NSSharingServicePicker(items: [file]).show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
    @objc private func saveClicked() {
        guard let window else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "herelives.png"
        panel.allowedContentTypes = [.png]
        panel.beginSheetModal(for: window) { [png] answer in
            guard answer == .OK, let url = panel.url else { return }
            do { try png.write(to: url) } catch { NSAlert(error: error).runModal() }
        }
    }
    @objc private func copyClicked() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
    }
    @objc private func doneClicked() { close() }
}
