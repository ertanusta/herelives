import Darwin
import Foundation

enum RepoFinder {
    private static let depth = 8
    private static let skipped: Set = ["node_modules", "vendor", "Pods"]
    /// macOS asks for permission in the first group; the rest hold no projects.
    private static let skippedInHome: Set = ["Desktop", "Documents", "Downloads", "Pictures", "Movies", "Music", "Library", "Applications", "Public"]

    /// Folders that contain a repository. Links and other disks are not followed.
    static func find(in root: String, isHome: Bool) -> [String] {
        var info = stat()
        guard stat(root, &info) == 0 else { return [] }
        var found: [String] = []
        walk(root, device: info.st_dev, level: 0, isHome: isHome, into: &found)
        return found
    }

    private static func walk(_ folder: String, device: dev_t, level: Int, isHome: Bool, into found: inout [String]) {
        guard let directory = opendir(folder) else { return }
        var folders: [String] = []
        while let entry = readdir(directory) {
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { String(cString: $0) }
            }
            // A .git file marks a worktree or submodule, which belongs to another repository.
            guard entry.pointee.d_type == DT_DIR else { continue }
            if name == ".git" {
                if access("\(folder)/.git/HEAD", F_OK) == 0 { found.append(folder) }
            } else if !name.hasPrefix("."), !skipped.contains(name), !(isHome && level == 0 && skippedInHome.contains(name)),
                      !name.hasSuffix(".app"), !name.hasSuffix("library") {
                folders.append(name)
            }
        }
        closedir(directory)
        guard level < depth else { return }
        for name in folders.sorted() {
            let path = "\(folder)/\(name)"
            var info = stat()
            if lstat(path, &info) == 0, info.st_dev == device { walk(path, device: device, level: level + 1, isHome: isHome, into: &found) }
        }
    }
}
