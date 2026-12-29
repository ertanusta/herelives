import Foundation

/// Reads the user's own repositories through their `gh` login.
enum GitHub {
    enum Failure: Error { case noTool, noAnswer }

    struct Page { let projects: [Project], next: String?, needsFirstCommit: [(index: Int, id: String, after: String)] }

    static func projects(emails: Set<String>) throws -> [Project] {
        guard let gh = Tool.gh else { throw Failure.noTool }
        func ask(_ query: String, _ variables: [String: String] = [:]) -> Data? {
            Tool.run(gh, ["api", "graphql", "--hostname", "github.com", "-f", "query=\(query)"] + variables.sorted { $0.key < $1.key }.flatMap { ["-f", "\($0.key)=\($0.value)"] })
        }
        struct Me: Decodable { struct D: Decodable { struct V: Decodable { let id: String, login: String, databaseId: Int }; let viewer: V }; let data: D }
        guard let data = ask("{viewer{id login databaseId}}"), let me = (try? JSONDecoder().decode(Me.self, from: data))?.data.viewer else { throw Failure.noAnswer }

        // GitHub does not connect every email to the account, so it is asked for these too.
        let addresses = emails.union(["\(me.databaseId)+\(me.login)@users.noreply.github.com", "\(me.login)@users.noreply.github.com"]).sorted()
        let list = String(decoding: try! JSONEncoder().encode(addresses), as: UTF8.self)
        // An author filter takes either the account or the emails.
        func history(_ author: String) -> String { "history(first:20,author:{\(author)}){totalCount nodes{message committedDate parents{totalCount}}}" }
        let query = """
        query($after:String){viewer{repositories(first:50,after:$after,ownerAffiliations:OWNER){pageInfo{hasNextPage endCursor}
        nodes{id name nameWithOwner isPrivate isFork createdAt defaultBranchRef{target{...on Commit{oid
        history(first:1){totalCount nodes{committedDate}} mine:\(history("id:\"\(me.id)\"")) mail:\(history("emails:\(list)"))}}}}}}}
        """
        var all: [Project] = [], after: String?
        repeat {
            guard let data = ask(query, after.map { ["after": $0] } ?? [:]), let page = decode(data) else { throw Failure.noAnswer }
            var projects = page.projects
            // The oldest commit is at the end of the history; the creation date stands in when this fails.
            let first = page.needsFirstCommit.map { "r\($0.index):node(id:\"\($0.id)\"){...on Repository{defaultBranchRef{target{...on Commit{history(first:1,after:\"\($0.after)\"){nodes{authoredDate}}}}}}}" }
            if !first.isEmpty, let data = ask("{\(first.joined(separator: " "))}") {
                for (index, date) in decodeFirstCommits(data) where projects.indices.contains(index) { projects[index].born = min(date, projects[index].lastCommit) }
            }
            all += projects
            after = page.next
        } while after != nil
        return all
    }

    static func decode(_ data: Data) -> Page? {
        struct Answer: Decodable { let data: Body }
        struct Body: Decodable { let viewer: Viewer }
        struct Viewer: Decodable { let repositories: Repositories }
        struct Repositories: Decodable { let pageInfo: PageInfo, nodes: [Repository] }
        struct PageInfo: Decodable { let hasNextPage: Bool, endCursor: String? }
        struct Repository: Decodable { let id: String?, name: String, nameWithOwner: String, isPrivate: Bool, isFork: Bool, createdAt: Date, defaultBranchRef: Branch? }
        struct Branch: Decodable { let target: Target }
        struct Target: Decodable { let oid: String?, history: History?, mine: History?, mail: History? }
        struct History: Decodable { let totalCount: Int, nodes: [Commit] }
        struct Commit: Decodable { let message: String?, committedDate: Date?, parents: Count? }
        struct Count: Decodable { let totalCount: Int }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let repositories = (try? decoder.decode(Answer.self, from: data))?.data.viewer.repositories else { return nil }
        var projects: [Project] = [], first: [(index: Int, id: String, after: String)] = []
        for repository in repositories.nodes {
            guard let target = repository.defaultBranchRef?.target, let history = target.history, let last = history.nodes.first?.committedDate else { continue }
            let mine = ((target.mine?.nodes ?? []) + (target.mail?.nodes ?? []))
            // Stable: nodes come newest first, and only the two lists need to be put in order.
            let ordered = mine.enumerated().sorted { ($1.element.committedDate ?? .distantPast, $0.offset) < ($0.element.committedDate ?? .distantPast, $1.offset) }.map(\.element)
            let words = ordered.first { ($0.parents?.totalCount ?? 0) < 2 } ?? ordered.first
            if history.totalCount > 1, let id = repository.id, let oid = target.oid {
                first.append((projects.count, id, history.totalCount == 2 ? "\(oid) 0" : "\(oid) \(history.totalCount - 2)"))
            }
            let text = words?.message?.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
            projects.append(Project(
                name: repository.name, path: nil, remote: Remote.key("https://github.com/\(repository.nameWithOwner)"), isPublic: !repository.isPrivate,
                isFork: repository.isFork, isMine: words != nil, born: min(repository.createdAt, last), lastCommit: last, commits: history.totalCount,
                lastWords: text, githubWords: text))
        }
        return Page(projects: projects, next: repositories.pageInfo.hasNextPage ? repositories.pageInfo.endCursor : nil, needsFirstCommit: first)
    }

    private static func decodeFirstCommits(_ data: Data) -> [Int: Date] {
        struct Answer: Decodable { let data: [String: Node?] }
        struct Node: Decodable { let defaultBranchRef: Branch? }
        struct Branch: Decodable { let target: Target }
        struct Target: Decodable { let history: History }
        struct History: Decodable { let nodes: [Commit] }
        struct Commit: Decodable { let authoredDate: Date }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var result: [Int: Date] = [:]
        for (key, node) in (try? decoder.decode(Answer.self, from: data))?.data ?? [:] {
            if let index = Int(key.dropFirst()), let date = node?.defaultBranchRef?.target.history.nodes.first?.authoredDate { result[index] = date }
        }
        return result
    }
}
