import Foundation

/// Folders the user added, one path on each line, shared by the app and the terminal tool.
struct Folders {
    static let shared = Folders(file: NSHomeDirectory() + "/Library/Application Support/herelives/folders.txt")
    let file: String

    var all: [String] { ((try? String(contentsOfFile: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init) }
    func add(_ path: String) { if !all.contains(path) { save(all + [path]) } }
    func remove(_ path: String) { save(all.filter { $0 != path }) }

    private func save(_ paths: [String]) {
        try? FileManager.default.createDirectory(atPath: (file as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try? (paths.joined(separator: "\n") + "\n").write(toFile: file, atomically: true, encoding: .utf8)
    }
}
