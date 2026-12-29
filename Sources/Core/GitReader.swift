import Foundation

enum GitReader {
    static func globalEmails() -> Set<String> {
        guard let git = Tool.git, let data = Tool.run(git, ["config", "--global", "--get-all", "user.email"]) else { return [] }
        return Set(String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init))
    }

    /// Reads a repository without changing it. nil when it has no commits.
    static func read(_ path: String, emails: Set<String>) -> Project? {
        guard let git = Tool.git else { return nil }
        // Settings in a repository can name programs to run; these keep git from running them.
        let safe = ["-C", path, "--no-pager", "-c", "core.fsmonitor=false", "-c", "log.showSignature=false"]

        var mine = Set(emails.map { $0.lowercased() }), remotes: [String: String] = [:]
        let settings = Tool.run(git, safe + ["config", "-z", "--get-regexp", #"^(user\.email|remote\..*\.url)$"#]) ?? Data()
        for setting in settings.split(separator: 0) {
            let parts = String(decoding: setting, as: UTF8.self).split(separator: "\n", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            if parts[0] == "user.email" { mine.insert(parts[1].lowercased()) } else { remotes[parts[0]] = parts[1] }
        }

        guard let log = Tool.run(git, safe + ["log", "--no-show-signature", "--no-color", "--no-notes", "-z", "--format=%at%x1f%ct%x1f%ae%x1f%P%x1f%s",
                                              "--encoding=UTF-8", "--branches", "HEAD", "--"], timeout: 60) else { return nil }
        var born = Int.max, last = 0, count = 0, words: (text: String, time: Int)?, mergeWords: (text: String, time: Int)?
        for line in log.split(separator: 0) {
            let parts = line.split(separator: 0x1f, maxSplits: 4, omittingEmptySubsequences: false)
            guard parts.count == 5, let authored = Int(String(decoding: parts[0], as: UTF8.self)),
                  let committed = Int(String(decoding: parts[1], as: UTF8.self)) else { continue }
            count += 1
            if authored > 0 { born = min(born, authored) }
            last = max(last, committed)
            guard mine.contains(String(decoding: parts[2], as: UTF8.self).lowercased()) else { continue }
            let isMerge = parts[3].contains(0x20)
            let entry = (text: String(decoding: parts[4], as: UTF8.self), time: committed)
            if isMerge { if entry.time > mergeWords?.time ?? -1 { mergeWords = entry } }
            else if entry.time > words?.time ?? -1 { words = entry }
        }
        guard count > 0, last > 0 else { return nil }
        let remote = (remotes["remote.origin.url"] ?? remotes.sorted { $0.key < $1.key }.first?.value).flatMap(Remote.key)
        return Project(name: (path as NSString).lastPathComponent, path: path, remote: remote, isPublic: false, isFork: false,
                       isMine: words != nil || mergeWords != nil, born: Date(timeIntervalSince1970: Double(min(born, last))),
                       lastCommit: Date(timeIntervalSince1970: Double(last)), commits: count, lastWords: (words ?? mergeWords)?.text ?? "")
    }
}
