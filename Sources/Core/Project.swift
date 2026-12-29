import Foundation

struct Project: Hashable, Sendable {
    var name: String
    var path: String?
    /// "github.com/owner/name", from `Remote.key`.
    var remote: String?
    /// True only when GitHub says so.
    var isPublic: Bool
    var isFork: Bool
    /// Has at least one commit by the user.
    var isMine: Bool
    var born: Date
    var lastCommit: Date
    var commits: Int
    /// First line of the user's last commit that is not a merge, as written.
    var lastWords: String
    /// The last words exist only on this computer, although the project is public.
    var wordsAreUnpublished = false
}

struct Grave: Hashable, Sendable {
    let project: Project
    let returnedAs: Project?
}

/// How long without a commit counts as dead: "90d", "3w", "6m" or "2y".
struct DeadAfter: Sendable {
    private let unit: Calendar.Component
    private let count: Int
    static let `default` = DeadAfter("1y")!

    init?(_ text: String) {
        let units: [Character: (Calendar.Component, Int)] = ["d": (.day, 1), "w": (.day, 7), "m": (.month, 1), "y": (.year, 1)]
        guard let last = text.last, let (unit, factor) = units[last], let count = Int(text.dropLast()), (1...10_000).contains(count) else { return nil }
        self.unit = unit
        self.count = count * factor
    }

    func before(_ now: Date) -> Date { Calendar.current.date(byAdding: unit, value: -count, to: now) ?? .distantPast }
}

enum Remote {
    /// One form for the SSH and HTTPS addresses of a repository, or nil for a folder on disk.
    static func key(_ address: String) -> String? {
        var rest = address.trimmingCharacters(in: .whitespaces)
        if let scheme = rest.range(of: "://") {
            guard !rest.hasPrefix("file:") else { return nil }
            rest = String(rest[scheme.upperBound...])
        } else if let colon = rest.firstIndex(of: ":"), !rest[..<colon].contains("/") {
            rest.replaceSubrange(colon...colon, with: "/")
        } else {
            return nil
        }
        guard let slash = rest.firstIndex(of: "/") else { return nil }
        let host = rest[..<slash].split(separator: "@").last?.split(separator: ":").first ?? ""
        var path = rest[slash...].trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if path.hasSuffix(".git") { path.removeLast(4) }
        return host.isEmpty || path.isEmpty ? nil : "\(host)/\(path)".lowercased()
    }
}
