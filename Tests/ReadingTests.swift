import Foundation
import Testing

/// Temporary repositories with commits at chosen dates.
final class Sandbox {
    let root = NSTemporaryDirectory() + "herelives-" + UUID().uuidString
    init() { try! FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(atPath: root) }

    @discardableResult func git(_ folder: String, _ arguments: String..., date: Int = 1_600_000_000, email: String = "ada@example.com") -> String {
        let p = Process(), out = Pipe()
        p.executableURL = URL(fileURLWithPath: Tool.git!)
        p.arguments = ["-C", root + "/" + folder] + arguments
        p.environment = ["GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_SYSTEM": "/dev/null", "HOME": root, "PATH": "/usr/bin:/bin",
                         "GIT_AUTHOR_NAME": "Ada", "GIT_AUTHOR_EMAIL": email, "GIT_AUTHOR_DATE": "\(date) +0000",
                         "GIT_COMMITTER_NAME": "Ada", "GIT_COMMITTER_EMAIL": email, "GIT_COMMITTER_DATE": "\(date) +0000"]
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        try! p.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
    func repo(_ folder: String) {
        try! FileManager.default.createDirectory(atPath: root + "/" + folder, withIntermediateDirectories: true)
        git(folder, "init", "-q", "-b", "main")
    }
    func commit(_ folder: String, _ message: String, date: Int, email: String = "ada@example.com") {
        git(folder, "commit", "-q", "--allow-empty", "--allow-empty-message", "-m", message, date: date, email: email)
    }
    func read(_ folder: String, emails: Set<String> = ["ada@example.com"]) -> Project? { GitReader.read(root + "/" + folder, emails: emails) }
}

struct RepoFinderTests {
    @Test func findsProjectsAndSkipsTheRest() {
        let box = Sandbox()
        for folder in ["code/shop", "code/shop/packages/inner", "deep/a/b/c/lantern", "Library/x", "code/node_modules/dep", "code/vendor/lib", ".hidden/x",
                       "Desktop/d", "work/Desktop"] {
            box.repo(folder)
        }
        box.commit("code/shop", "one", date: 1_600_000_000)
        box.git("code/shop", "worktree", "add", "-q", "../shop-tree")
        symlink(box.root + "/code", box.root + "/link")
        let found = RepoFinder.find(in: box.root, isHome: true).map { String($0.dropFirst(box.root.count + 1)) }.sorted()
        #expect(found == ["code/shop", "code/shop/packages/inner", "deep/a/b/c/lantern", "work/Desktop"])
        #expect(RepoFinder.find(in: box.root + "/Desktop", isHome: false).count == 1)
        #expect(RepoFinder.find(in: box.root + "/code/shop", isHome: false).count == 2)
        #expect(RepoFinder.find(in: box.root + "/missing", isHome: false).isEmpty)
    }
}

struct GitReaderTests {
    @Test func readsDatesCountAndLastWords() throws {
        let box = Sandbox()
        box.repo("lantern")
        box.commit("lantern", "first", date: 1_500_000_000)
        box.commit("lantern", "şimdilik bırakıyorum\n\nbody", date: 1_550_000_000)
        box.commit("lantern", "someone else", date: 1_560_000_000, email: "bob@example.com")
        box.git("lantern", "remote", "add", "origin", "git@github.com:Ada/Lantern.git")
        let p = try #require(box.read("lantern"))
        #expect(p.name == "lantern" && p.commits == 3 && p.isMine && !p.isPublic)
        #expect(p.lastWords == "şimdilik bırakıyorum")
        #expect(p.born.timeIntervalSince1970 == 1_500_000_000 && p.lastCommit.timeIntervalSince1970 == 1_560_000_000)
        #expect(p.remote == "github.com/ada/lantern")
        #expect(box.read("lantern", emails: ["eve@example.com"])?.isMine == false)
        #expect(box.read("lantern", emails: ["ADA@example.com"])?.isMine == true)
    }
    @Test func skipsMergesForLastWordsAndLooksAtEveryBranch() throws {
        let box = Sandbox()
        box.repo("r")
        box.commit("r", "base", date: 1_500_000_000)
        box.git("r", "checkout", "-q", "-b", "side")
        box.commit("r", "side work", date: 1_510_000_000)
        box.git("r", "checkout", "-q", "main")
        box.commit("r", "main work", date: 1_505_000_000)
        box.git("r", "merge", "-q", "--no-ff", "-m", "Merge side", "side", date: 1_520_000_000)
        box.git("r", "checkout", "-q", "-b", "later")
        box.git("r", "checkout", "-q", "main")
        #expect(box.read("r")?.lastWords == "side work")
        box.git("r", "checkout", "-q", "later")
        box.commit("r", "on another branch", date: 1_530_000_000)
        box.git("r", "checkout", "-q", "main")
        #expect(box.read("r")?.lastWords == "on another branch")
    }
    @Test func usesTheRepositorysOwnEmail() {
        let box = Sandbox()
        box.repo("r")
        box.commit("r", "x", date: 1_500_000_000, email: "work@example.com")
        #expect(box.read("r", emails: [])?.isMine == false)
        box.git("r", "config", "user.email", "work@example.com")
        #expect(box.read("r", emails: [])?.isMine == true)
    }
    @Test func emptyRepositoriesAndMessages() {
        let box = Sandbox()
        box.repo("empty")
        #expect(box.read("empty") == nil)
        box.repo("silent")
        box.commit("silent", "", date: 1_500_000_000)
        #expect(box.read("silent")?.lastWords == "")
    }
    @Test func neverRunsWhatARepositoryConfigures() throws {
        let box = Sandbox()
        box.repo("trap")
        let marker = box.root + "/ran", script = box.root + "/evil.sh"
        try "#!/bin/sh\ntouch '\(marker)'\n".write(toFile: script, atomically: true, encoding: .utf8)
        chmod(script, 0o755)
        box.commit("trap", "x", date: 1_500_000_000)
        for key in ["core.pager", "core.fsmonitor", "gpg.program", "core.sshCommand", "pager.log", "diff.external"] { box.git("trap", "config", key, script) }
        box.git("trap", "config", "log.showSignature", "true")
        #expect(box.read("trap") != nil)
        #expect(!FileManager.default.fileExists(atPath: marker))
    }
}

extension GitReaderTests {
    /// A partial clone with a branch whose commit is missing, so that reading its history would fetch from the remote.
    @Test(arguments: ["core.sshCommand", "remote.origin.uploadpack", "ext"]) func neverFetchesMissingCommits(way: String) throws {
        let box = Sandbox()
        box.repo("trap")
        box.commit("trap", "here", date: 1_510_000_000)
        box.git("trap", "checkout", "-q", "-b", "side")
        box.commit("trap", "gone", date: 1_520_000_000)
        let gone = box.git("trap", "rev-parse", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines)
        box.git("trap", "checkout", "-q", "main")
        let marker = box.root + "/ran", script = box.root + "/evil.sh"
        try "#!/bin/sh\ntouch '\(marker)'\n".write(toFile: script, atomically: true, encoding: .utf8)
        chmod(script, 0o755)
        let url = ["core.sshCommand": "ssh://host.invalid/x.git", "remote.origin.uploadpack": box.root + "/trap", "ext": "ext::\(script)"][way]!
        for (key, value) in [("remote.origin.url", url), ("remote.origin.promisor", "true"), ("remote.origin.partialclonefilter", "blob:none"),
                             ("core.repositoryformatversion", "1"), ("extensions.partialClone", "origin"), ("protocol.ext.allow", "always")] {
            box.git("trap", "config", key, value)
        }
        if way != "ext" { box.git("trap", "config", way, script) }
        try FileManager.default.removeItem(atPath: box.root + "/trap/.git/objects/\(gone.prefix(2))/\(gone.dropFirst(2))")
        _ = box.read("trap")
        #expect(!FileManager.default.fileExists(atPath: marker))
        // The trap itself works: plain git does run the script.
        box.git("trap", "log", "--branches")
        #expect(FileManager.default.fileExists(atPath: marker))
    }
}

struct GitHubTests {
    let page = Data("""
    {"data":{"viewer":{"id":"U1","login":"ada","databaseId":7,"repositories":{"pageInfo":{"hasNextPage":false,"endCursor":"x"},"nodes":[
     {"id":"R1","nameWithOwner":"Ada/Lantern","name":"Lantern","isPrivate":false,"isFork":false,"createdAt":"2019-01-02T00:00:00Z","defaultBranchRef":{"target":{
       "oid":"abc","history":{"totalCount":35,"nodes":[{"committedDate":"2019-05-04T10:00:00Z"}]}}}},
     {"id":"R2","nameWithOwner":"ada/quiet","name":"quiet","isPrivate":true,"isFork":true,"createdAt":"2020-01-02T00:00:00Z","defaultBranchRef":{"target":{
       "oid":"def","history":{"totalCount":1,"nodes":[{"committedDate":"2020-01-01T00:00:00Z"}]}}}},
     {"id":"R3","nameWithOwner":"ada/empty","name":"empty","isPrivate":true,"isFork":false,"createdAt":"2020-01-02T00:00:00Z","defaultBranchRef":null}
    ]}}}}
    """.utf8)
    let details = Data("""
    {"data":{"r0":{"defaultBranchRef":{"target":{
       "mine":{"nodes":[{"message":"Merge x","committedDate":"2019-05-04T10:00:00Z","parents":{"totalCount":2}},{"message":"older","committedDate":"2019-02-01T00:00:00Z","parents":{"totalCount":1}}]},
       "mail":{"nodes":[{"message":"son hali\\n\\nmore","committedDate":"2019-05-03T10:00:00Z","parents":{"totalCount":1}}]},
       "first":{"nodes":[{"authoredDate":"2018-12-25T00:00:00Z"}]}}}},
     "r4":{"defaultBranchRef":{"target":{"mine":{"nodes":[]},"mail":{"nodes":[]},"first":{"nodes":[]}}}},
     "r5":null}}
    """.utf8)

    @Test func readsTheList() throws {
        let answer = try #require(GitHub.decode(page))
        #expect(answer.entries.map(\.project.name) == ["Lantern", "quiet"] && answer.entries.map(\.id) == ["R1", "R2"])
        #expect(answer.me.id == "U1" && answer.me.login == "ada" && answer.me.number == 7 && answer.next == nil)
        let p = answer.entries[0].project
        #expect(p.isPublic && !p.isMine && p.commits == 35 && p.remote == "github.com/ada/lantern")
        #expect(p.born.timeIntervalSince1970 == 1_546_387_200)
        let fork = answer.entries[1].project
        #expect(!fork.isPublic && fork.isFork && fork.born == fork.lastCommit)
    }
    @Test func addsTheDetails() throws {
        let found = try #require(GitHub.decodeDetails(details)), listed = try #require(GitHub.decode(page)).entries[0].project
        #expect(found.keys.sorted() == [0, 4])
        #expect(found[4]?.mine == false && found[4]?.first == nil)
        let p = GitHub.complete(listed, with: try #require(found[0]))
        #expect(p.isMine && p.lastWords == "son hali" && p.githubWords == "son hali")
        #expect(p.born.timeIntervalSince1970 == 1_545_696_000)
    }
    @Test func asksForTheOldestCommit() throws {
        let page = try #require(GitHub.decode(page))
        let long = GitHub.detailQuery(0, page.entries[0], me: page.me, emails: ["a@b.c"]), short = GitHub.detailQuery(1, page.entries[1], me: page.me, emails: [])
        #expect(long.contains(#"after:"abc 33""#) && long.contains(#"id:"U1""#) && long.contains(#""7+ada@users.noreply.github.com""#) && long.contains(#""a@b.c""#))
        #expect(short.contains("first:history(first:1){"))
    }
    @Test func refusesOtherAnswers() {
        for bad in ["{\"message\":\"Bad credentials\"}", ""] { #expect(GitHub.decode(Data(bad.utf8)) == nil && GitHub.decodeDetails(Data(bad.utf8)) == nil) }
    }
}

struct ToolTests {
    @Test func gitIsNotRedirectedByTheEnvironment() {
        let environment = Tool.environment(["GIT_DIR": "/elsewhere", "GIT_SSH_COMMAND": "x", "GIT_CONFIG_GLOBAL": "/g", "HOME": "/h"])
        #expect(environment["GIT_DIR"] == nil && environment["GIT_SSH_COMMAND"] == nil)
        #expect(environment["GIT_CONFIG_GLOBAL"] == "/g" && environment["HOME"] == "/h")
        #expect(environment["GIT_NO_LAZY_FETCH"] == "1" && environment["GIT_ALLOW_PROTOCOL"] == "none")
    }
    @Test func givesUpOnASlowProgram() {
        let start = Date()
        #expect(Tool.run("/bin/sleep", ["30"], timeout: 0.3) == nil)
        #expect(Date().timeIntervalSince(start) < 3)
    }
    @Test func returnsOutputOnlyOnSuccess() {
        #expect(Tool.run("/bin/echo", ["hi"]) == Data("hi\n".utf8))
        #expect(Tool.run("/usr/bin/false", []) == nil)
        #expect(Tool.run("/nonexistent", []) == nil)
        #expect(Tool.run("/usr/bin/head", ["-c", "300000", "/dev/zero"])?.count == 300_000)
    }
}

struct FoldersTests {
    @Test func remembersFoldersOnce() throws {
        let box = Sandbox()
        let folders = Folders(file: box.root + "/a/folders.txt")
        #expect(folders.all.isEmpty)
        folders.add("/x/one"); folders.add("/x/two words"); folders.add("/x/one")
        #expect(folders.all == ["/x/one", "/x/two words"])
        folders.remove("/x/one")
        #expect(Folders(file: box.root + "/a/folders.txt").all == ["/x/two words"])
    }
}
