import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let main = MainWindow()
    private let folders = NSMenu(title: "Folders")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = menu()
        main.window.center()
        main.window.setFrameAutosaveName("main")
        main.window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        main.scan()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    private func menu() -> NSMenu {
        let bar = NSMenu()
        func add(_ menu: NSMenu, _ items: [NSMenuItem]) {
            items.forEach(menu.addItem)
            let holder = NSMenuItem()
            holder.submenu = menu
            bar.addItem(holder)
        }
        func item(_ title: String, _ action: Selector, _ key: String = "", _ target: AnyObject? = nil) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = target
            return item
        }
        add(NSMenu(), [item("About Here Lives", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), .separator(),
                       item("Install Terminal Command…", #selector(installCommand), "", self), .separator(),
                       item("Hide Here Lives", #selector(NSApplication.hide), "h"), item("Quit Here Lives", #selector(NSApplication.terminate), "q")])
        add(NSMenu(title: "File"), [item("Share Picture…", #selector(MainWindow.sharePicture), "s", main), item("Scan Again", #selector(MainWindow.scanAgain), "r", main),
                                    .separator(), item("Close Window", #selector(NSWindow.performClose), "w")])
        add(NSMenu(title: "Edit"), [item("Copy", #selector(NSText.copy(_:)), "c"), item("Select All", #selector(NSText.selectAll), "a")])
        folders.delegate = self
        add(folders, [])
        return bar
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let add = NSMenuItem(title: "Add Folder…", action: #selector(MainWindow.addFolder), keyEquivalent: "o")
        add.target = main
        menu.addItem(add)
        guard !Folders.shared.all.isEmpty else { return }
        menu.addItem(.separator())
        for path in Folders.shared.all {
            let item = NSMenuItem(title: "Stop Looking in \((path as NSString).abbreviatingWithTildeInPath)", action: #selector(removeFolder), keyEquivalent: "")
            item.target = self
            item.representedObject = path
            menu.addItem(item)
        }
    }
    @objc private func removeFolder(_ item: NSMenuItem) {
        guard let path = item.representedObject as? String else { return }
        Folders.shared.remove(path)
        main.scan()
    }

    @objc private func installCommand() {
        let alert = NSAlert(), tool = Bundle.main.bundlePath + "/Contents/Helpers/herelives"
        do {
            let link = try CommandLink.install(tool: tool, folders: ["/opt/homebrew/bin", "/usr/local/bin"])
            alert.messageText = "You can now run herelives in Terminal"
            alert.informativeText = "It is linked at \(link). If you move this app, install the command again."
            alert.runModal()
        } catch {
            alert.messageText = "The command could not be linked"
            alert.informativeText = "Run this in Terminal instead. Copy puts it on the clipboard.\n\n\(CommandLink.byHand(tool))"
            alert.addButton(withTitle: "Copy")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(CommandLink.byHand(tool), forType: .string)
        }
    }
}
