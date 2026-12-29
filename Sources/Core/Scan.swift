import Foundation

struct ScanResult: Sendable {
    var projects: [Project] = []
    var github: GitHubState = .notAsked
    enum GitHubState: Sendable { case notAsked, included, noTool, noAnswer }
}

enum Scan {
    /// Where to look: the named folder, or home and the folders the user added.
    static func run(folder: String?, github: Bool, home: String = NSHomeDirectory(), added: [String] = Folders.shared.all) -> ScanResult {
        var paths: [String] = []
        for (root, isHome) in folder.map({ [($0, $0 == home)] }) ?? [(home, true)] + added.map({ ($0, false) }) {
            for path in RepoFinder.find(in: root, isHome: isHome) where !paths.contains(path) { paths.append(path) }
        }
        let emails = GitReader.globalEmails()

        final class Box: @unchecked Sendable { let lock = NSLock(); var found: [Int: Project] = [:]; var hub: Result<[Project], Error>? }
        let box = Box(), group = DispatchGroup()
        if github {
            DispatchQueue.global().async(group: group) {
                let answer = Result { try GitHub.projects(emails: emails) }
                box.lock.withLock { box.hub = answer }
            }
        }
        let list = paths
        DispatchQueue.concurrentPerform(iterations: list.count) { index in
            guard let project = autoreleasepool(invoking: { GitReader.read(list[index], emails: emails) }) else { return }
            box.lock.withLock { box.found[index] = project }
        }
        group.wait()

        var result = ScanResult(projects: list.indices.compactMap { box.found[$0] })
        switch box.hub {
        case .success(let projects)?: result.projects += projects; result.github = .included
        case .failure(GitHub.Failure.noTool)?: result.github = .noTool
        case .failure?: result.github = .noAnswer
        case nil: break
        }
        result.projects = Graveyard.merge(result.projects)
        return result
    }
}
