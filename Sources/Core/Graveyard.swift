import Foundation

enum Graveyard {
    static let pictureSize = 12

    /// The user's dead projects, oldest death first.
    static func graves(from projects: [Project], now: Date, deadAfter: DeadAfter) -> [Grave] {
        let limit = deadAfter.before(now)
        let mine = projects.filter { $0.isMine && !$0.isFork }
        let living = mine.filter { $0.lastCommit >= limit }.sorted { $0.born < $1.born }
        return mine.filter { $0.lastCommit < limit }
            .sorted { ($0.lastCommit, $0.name) < ($1.lastCommit, $1.name) }
            .map { dead in Grave(project: dead, returnedAs: living.first { returned($0, from: dead) }) }
    }

    private static func returned(_ living: Project, from dead: Project) -> Bool {
        let old = words(dead.name), new = words(living.name)
        guard dead.name.count >= 4, living.born > dead.lastCommit, !old.isEmpty, new.count >= old.count else { return false }
        return (0...(new.count - old.count)).contains { Array(new[$0..<($0 + old.count)]) == old }
    }

    /// "RecipeBox", "recipe-box" and "recipe_box" are the same two words.
    private static func words(_ name: String) -> [String] {
        var spaced = "", previous: Character = " "
        for c in name {
            if c.isUppercase, previous.isLowercase { spaced.append(" ") }
            spaced.append(c.isLetter || c.isNumber ? c : " ")
            previous = c
        }
        return spaced.lowercased().split(separator: " ").map(String.init)
    }

    /// Joins copies of one project: several clones, and the one on GitHub.
    static func merge(_ projects: [Project]) -> [Project] {
        var result: [Project] = [], places: [String: Int] = [:]
        for project in projects {
            guard let remote = project.remote else { result.append(project); continue }
            if let place = places[remote] {
                result[place] = join(result[place], project)
            } else {
                places[remote] = result.count
                result.append(project)
            }
        }
        return result
    }

    private static func join(_ a: Project, _ b: Project) -> Project {
        var one = a.lastCommit >= b.lastCommit ? a : b
        let other = a.lastCommit >= b.lastCommit ? b : a
        // The copy on GitHub names the project, also after it has been joined with a clone.
        if let hub = [a, b].first(where: { $0.githubWords != nil }) {
            one.name = hub.name
            one.githubWords = hub.githubWords
        }
        one.path = one.path ?? other.path
        one.isPublic = a.isPublic || b.isPublic
        one.isFork = a.isFork || b.isFork
        one.isMine = a.isMine || b.isMine
        one.born = min(a.born, b.born)
        one.commits = max(a.commits, b.commits)
        if one.lastWords.isEmpty { one.lastWords = other.lastWords }
        return one
    }

    /// The projects in these graves called this, in any case: "name", or "owner/name" as on GitHub.
    static func projects(called name: String, in graves: [Grave]) -> [Project] {
        let name = name.lowercased()
        let all = Set(graves.flatMap { [$0.project, $0.returnedAs].compactMap { $0 } })
        return all.filter { name.contains("/") ? $0.remote?.hasSuffix("/" + name) == true : $0.name.lowercased() == name }
            .sorted { ($0.remote ?? $0.path ?? "") < ($1.remote ?? $1.path ?? "") }
    }

    /// What to say when nothing is dead.
    static func noGraves(_ projects: [Project]) -> String {
        let alive = projects.filter { $0.isMine && !$0.isFork }.count
        return alive == 0 ? "No projects found." : alive == 1 ? "No graves. Your only project is alive." : "No graves. All \(alive) of your projects are alive."
    }

    /// The stones that fit in the picture, still oldest first, and how many do not.
    static func forPicture(_ graves: [Grave]) -> (shown: [Grave], more: Int) {
        func rank(_ index: Int) -> (Int, Int, Int) {
            let grave = graves[index]
            return (grave.returnedAs != nil ? 0 : grave.project.isPublic ? 1 : 2, -grave.project.commits, index)
        }
        let chosen = graves.indices.sorted { rank($0) < rank($1) }.prefix(pictureSize).sorted()
        return (chosen.map { graves[$0] }, graves.count - chosen.count)
    }
}
