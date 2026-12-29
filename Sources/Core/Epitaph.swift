import Foundation

/// What a stone may say. Anything private is already gone here, so drawing code cannot leak it.
struct Epitaph: Equatable, Sendable {
    /// nil when hidden.
    let name: String?
    let words: String?
    let born: Date
    let died: Date
    let commits: Int
    let hasReturned: Bool
    let returnedAs: String?
    let returnedOn: Date?
    /// Decides the stone's shape; says nothing about the name.
    let seed: UInt64
    var isHidden: Bool { name == nil }

    /// - Parameter revealed: names of private projects to show, in any case.
    init(_ grave: Grave, revealed: Set<String>) {
        let revealed = Set(revealed.map { $0.lowercased() }), project = grave.project
        func isRevealed(_ p: Project) -> Bool { revealed.contains(p.name.lowercased()) }
        let isShown = project.isPublic || isRevealed(project)
        // A clone can hold words that were never pushed; a public project shows only what GitHub shows.
        let words = isRevealed(project) ? project.lastWords : project.isPublic ? project.githubWords : nil
        // The new name contains the old one, so it would give away a hidden project.
        let successor = isShown && (grave.returnedAs.map { $0.isPublic || isRevealed($0) } ?? false)
        self.init(project, grave.returnedAs, name: isShown, words: words, successor: successor)
    }

    /// Everything, for the user's own eyes.
    init(uncensored grave: Grave) { self.init(grave.project, grave.returnedAs, name: true, words: grave.project.lastWords, successor: true) }

    private init(_ project: Project, _ living: Project?, name: Bool, words: String?, successor: Bool) {
        self.name = name ? Self.clean(project.name) ?? "?" : nil
        self.words = words.flatMap(Self.clean)
        born = min(project.born, project.lastCommit)
        died = project.lastCommit
        commits = project.commits
        hasReturned = living != nil
        returnedAs = successor ? living.flatMap { Self.clean($0.name) } : nil
        returnedOn = living?.born
        seed = UInt64(bitPattern: Int64(project.lastCommit.timeIntervalSince1970)) &* 0x9E37_79B9_7F4A_7C15
    }

    var years: String {
        let calendar = Calendar(identifier: .gregorian)
        return "\(calendar.component(.year, from: born)) – \(calendar.component(.year, from: died))"
    }
    var commitCount: String { commits == 1 ? "1 commit" : "\(commits.formatted(.number.locale(Locale(identifier: "en_US")))) commits" }

    /// Drops characters that would control a terminal or turn the text around; keeps the rest as written.
    static func clean(_ text: String) -> String? {
        let hidden: Set<UInt32> = Set(0x202A...0x202E).union(0x2066...0x2069).union([0x200E, 0x200F])
        let kept = String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.properties.generalCategory != .control && !hidden.contains($0.value) }))
            .trimmingCharacters(in: .whitespaces)
        return kept.isEmpty ? nil : kept
    }
}
