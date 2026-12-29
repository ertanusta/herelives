import Foundation

/// Reads the user's own repositories through their `gh` login.
enum GitHub {
    enum Failure: Error { case noTool, noAnswer }

    /// A repository from the list. Forks and empty ones are dropped or left without details.
    struct Entry { var project: Project; let id: String; let head: String }
    struct Page { let me: Me, entries: [Entry], next: String? }
    struct Me { let id: String, login: String, number: Int }
    struct Details { let mine: Bool, words: String, first: Date? }

    /// First one light list, then the histories in small groups at the same time: GitHub takes long to search a history.
    static func projects(emails: Set<String>) throws -> [Project] {
        guard let gh = Tool.gh else { throw Failure.noTool }
        @Sendable func ask(_ query: String, _ variables: [String: String] = [:]) -> Data? {
            Tool.run(gh, ["api", "graphql", "--hostname", "github.com", "-f", "query=\(query)"] + variables.sorted { $0.key < $1.key }.flatMap { ["-f", "\($0.key)=\($0.value)"] })
        }
        let query = """
        query($after:String){viewer{id login databaseId repositories(first:100,after:$after,ownerAffiliations:OWNER){pageInfo{hasNextPage endCursor}
        nodes{id name nameWithOwner isPrivate isFork createdAt defaultBranchRef{target{...on Commit{oid history(first:1){totalCount nodes{committedDate}}}}}}}}}
        """
        var entries: [Entry] = [], me: Me?, after: String?
        repeat {
            guard let data = ask(query, after.map { ["after": $0] } ?? [:]), let page = decode(data) else { throw Failure.noAnswer }
            entries += page.entries
            me = page.me
            after = page.next
        } while after != nil
        guard let me else { throw Failure.noAnswer }

        let wanted = entries.indices.filter { !entries[$0].project.isFork }
        let groups = stride(from: 0, to: wanted.count, by: 5).map { Array(wanted[$0..<min($0 + 5, wanted.count)]) }
        final class Box: @unchecked Sendable { let lock = NSLock(); var details: [Int: Details] = [:]; var failed = false }
        let box = Box(), list = entries
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 8
        for group in groups {
            queue.addOperation {
                let parts = group.map { detailQuery($0, list[$0], me: me, emails: emails) }
                let found = ask("{\(parts.joined(separator: " "))}").flatMap(decodeDetails)
                box.lock.withLock { if let found { box.details.merge(found) { $1 } } else { box.failed = true } }
            }
        }
        queue.waitUntilAllOperationsAreFinished()
        // Without its details a project would silently count as someone else's.
        guard !box.failed else { throw Failure.noAnswer }
        return entries.indices.map { i in box.details[i].map { complete(entries[i].project, with: $0) } ?? entries[i].project }
    }

    static func detailQuery(_ index: Int, _ entry: Entry, me: Me, emails: Set<String>) -> String {
        // GitHub does not connect every email to the account, so it is asked for these too.
        let addresses = emails.union(["\(me.number)+\(me.login)@users.noreply.github.com", "\(me.login)@users.noreply.github.com"]).sorted()
        let list = String(decoding: try! JSONEncoder().encode(addresses), as: UTF8.self)
        // An author filter takes either the account or the emails.
        func history(_ author: String) -> String { "history(first:20,author:{\(author)}){nodes{message committedDate parents{totalCount}}}" }
        // The oldest commit is at the end of the history.
        let first = entry.project.commits < 2 ? "" : ",after:\"\(entry.head) \(entry.project.commits - 2)\""
        return "r\(index):node(id:\"\(entry.id)\"){...on Repository{defaultBranchRef{target{...on Commit{mine:\(history("id:\"\(me.id)\"")) mail:\(history("emails:\(list)")) first:history(first:1\(first)){nodes{authoredDate}}}}}}}"
    }

    static func complete(_ project: Project, with details: Details) -> Project {
        var project = project
        project.isMine = details.mine
        project.lastWords = details.words
        project.githubWords = details.words
        if let first = details.first { project.born = min(first, project.lastCommit) }
        return project
    }

    static func decode(_ data: Data) -> Page? {
        struct Answer: Decodable { let data: Body }
        struct Body: Decodable { let viewer: Viewer }
        struct Viewer: Decodable { let id: String, login: String, databaseId: Int, repositories: Repositories }
        struct Repositories: Decodable { let pageInfo: PageInfo, nodes: [Repository] }
        struct PageInfo: Decodable { let hasNextPage: Bool, endCursor: String? }
        struct Repository: Decodable { let id: String, name: String, nameWithOwner: String, isPrivate: Bool, isFork: Bool, createdAt: Date, defaultBranchRef: Branch? }
        struct Branch: Decodable { let target: Target }
        struct Target: Decodable { let oid: String?, history: History? }
        struct History: Decodable { let totalCount: Int, nodes: [Commit] }
        struct Commit: Decodable { let committedDate: Date }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let viewer = (try? decoder.decode(Answer.self, from: data))?.data.viewer else { return nil }
        let entries = viewer.repositories.nodes.compactMap { repository -> Entry? in
            guard let target = repository.defaultBranchRef?.target, let head = target.oid, let history = target.history, let last = history.nodes.first?.committedDate else { return nil }
            // The creation date stands in until the first commit is known.
            let project = Project(name: repository.name, path: nil, remote: Remote.key("https://github.com/\(repository.nameWithOwner)"), isPublic: !repository.isPrivate,
                                  isFork: repository.isFork, isMine: false, born: min(repository.createdAt, last), lastCommit: last, commits: history.totalCount,
                                  lastWords: "", githubWords: "")
            return Entry(project: project, id: repository.id, head: head)
        }
        let page = viewer.repositories.pageInfo
        return Page(me: Me(id: viewer.id, login: viewer.login, number: viewer.databaseId), entries: entries, next: page.hasNextPage ? page.endCursor : nil)
    }

    static func decodeDetails(_ data: Data) -> [Int: Details]? {
        struct Answer: Decodable { let data: [String: Node?] }
        struct Node: Decodable { let defaultBranchRef: Branch? }
        struct Branch: Decodable { let target: Target }
        struct Target: Decodable { let mine: History, mail: History, first: Oldest }
        struct History: Decodable { let nodes: [Commit] }
        struct Commit: Decodable { let message: String, committedDate: Date, parents: Count }
        struct Count: Decodable { let totalCount: Int }
        struct Oldest: Decodable { let nodes: [First] }
        struct First: Decodable { let authoredDate: Date }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let answer = try? decoder.decode(Answer.self, from: data) else { return nil }
        var result: [Int: Details] = [:]
        for (key, node) in answer.data {
            guard let index = Int(key.dropFirst()), let target = node?.defaultBranchRef?.target else { continue }
            // Both lists come newest first; a stable sort puts them together.
            let mine = (target.mine.nodes + target.mail.nodes).enumerated()
                .sorted { ($1.element.committedDate, $0.offset) < ($0.element.committedDate, $1.offset) }.map(\.element)
            let words = mine.first { $0.parents.totalCount < 2 } ?? mine.first
            let text = words?.message.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
            result[index] = Details(mine: words != nil, words: text, first: target.first.nodes.first?.authoredDate)
        }
        return result
    }
}
