import AppKit
import Testing

struct CommandLinkTests {
    @Test func replacesALinkButNotAFile() throws {
        let box = Sandbox(), files = FileManager.default
        for folder in ["a", "b"] { try files.createDirectory(atPath: box.root + "/" + folder, withIntermediateDirectories: true) }
        try files.createSymbolicLink(atPath: box.root + "/a/herelives", withDestinationPath: "/old")
        #expect(try CommandLink.install(tool: "/new", folders: ["/nonexistent", box.root + "/a"]) == box.root + "/a/herelives")
        #expect(try files.destinationOfSymbolicLink(atPath: box.root + "/a/herelives") == "/new")
        try "mine".write(toFile: box.root + "/b/herelives", atomically: true, encoding: .utf8)
        #expect(throws: CommandLink.NoPlace.self) { try CommandLink.install(tool: "/new", folders: [box.root + "/b"]) }
        #expect(try String(contentsOfFile: box.root + "/b/herelives", encoding: .utf8) == "mine")
    }
}

/// Uses the real views without showing a window.
@MainActor @Suite(.serialized)
struct WindowTests {
    let main: MainWindow
    init() { _ = NSApplication.shared; main = MainWindow() }

    func all<T: NSView>(_ type: T.Type, in view: NSView?) -> [T] {
        guard let view else { return [] }
        return ((view as? T).map { [$0] } ?? []) + view.subviews.flatMap { all(type, in: $0) }
    }
    var content: NSView? { main.window.contentView }

    @Test func stonesStandApartAtEverySize() {
        for height in [450, 700, 1300] as [CGFloat] {
            let places = (0..<30).map { GraveyardView.place($0, height: height) }
            for (i, a) in places.enumerated() {
                #expect(a.minX > 0 && a.maxX < GraveyardView.width(count: 30, height: height) && a.maxY < height)
                for b in places[(i + 1)...] { #expect(!a.intersects(b)) }
            }
            #expect(zip(places, places.dropFirst()).allSatisfy { $0.midX < $1.midX })
        }
    }
    @Test func theKeeperWalksOnlyWhileScanning() {
        let walk = WalkView(frame: NSRect(x: 0, y: 0, width: 1120, height: 700))
        walk.start(moving: true)
        let keeper = walk.layer?.sublayers?.first
        #expect(walk.isWalking && keeper?.animation(forKey: "walk") != nil)
        #expect(walk.hitTest(NSPoint(x: 300, y: 200)) == nil)
        walk.start(moving: false) // with reduced motion the keeper stands still
        #expect(walk.layer?.sublayers?.count == 1 && walk.layer?.sublayers?.first?.animationKeys() == nil)
        walk.stop()
        #expect(!walk.isWalking)
    }
    @Test func eighteenStonesFitInANewWindow() { #expect(GraveyardView.width(count: 18, height: 700) <= 1120) }
    @Test func clickingAStoneBringsItForwardAndCloseReturnsIt() throws {
        main.show(ScanResult(projects: [project("old", last: 5), project("newer", last: 2, remote: "github.com/a/newer", path: "/x"), project("alive", last: 0)], github: .included), animated: false)
        let stones = all(StoneView.self, in: content)
        #expect(stones.map(\.grave.project.name) == ["old", "newer"])
        _ = stones[1].accessibilityPerformPress()
        let detail = try #require(all(DetailView.self, in: content).first)
        #expect(all(NSButton.self, in: detail).map(\.title) == ["Show in Finder", "Open on GitHub", "Close"])
        all(NSButton.self, in: detail).last?.performClick(nil)
        #expect(all(DetailView.self, in: content).isEmpty)
    }
    @Test func saysWhyTheGraveyardIsEmptyOrIncomplete() {
        func texts() -> String { all(NSTextField.self, in: content).filter { !$0.isHidden }.map(\.stringValue).joined(separator: "|") }
        main.show(ScanResult(projects: [project("alive", last: 0)], github: .noTool), animated: false)
        #expect(texts().contains("Your only project is alive") && texts().contains("gh auth login"))
        main.show(ScanResult(), animated: false)
        #expect(texts().contains("Add Folder"))
        #expect(!main.validateMenuItem(NSMenuItem(title: "", action: #selector(MainWindow.sharePicture), keyEquivalent: "")))
    }
    @Test func sharingStartsHiddenAndFollowsTheSwitches() throws {
        let graves = [Grave(project: project("secret"), returnedAs: project("secret-2", born: 0.5, last: 0)), Grave(project: project("open", isPublic: true), returnedAs: nil)]
        let view = ShareView(graves) {}
        #expect(view.png == Picture(graves, revealed: []).png())
        let boxes = all(NSButton.self, in: view).filter { !["Share…", "Save…", "Copy", "Done"].contains($0.title) }
        #expect(boxes.map(\.title) == ["secret", "now secret-2"])
        #expect(boxes.allSatisfy { $0.state == .off } && boxes.map(\.isEnabled) == [true, false])
        boxes[0].performClick(nil)
        #expect(boxes[1].isEnabled && view.png == Picture(graves, revealed: [graves[0].project]).png())
        boxes[0].performClick(nil)
        #expect(view.png == Picture(graves, revealed: []).png())
    }
    @Test func aSwitchRevealsOnlyItsOwnProjectAmongNamesakes() {
        let graves = [Grave(project: project("api", last: 4, words: "mine", path: "/1/api"), returnedAs: nil),
                      Grave(project: project("api", last: 3, words: "a client's", path: "/2/api"), returnedAs: nil)]
        let view = ShareView(graves) {}
        all(NSButton.self, in: view).first { $0.toolTip == "/1/api" }?.performClick(nil)
        #expect(view.png == Picture(graves, revealed: [graves[0].project]).png())
        #expect(view.png != Picture(graves, revealed: Set(graves.map(\.project))).png())
    }
}
