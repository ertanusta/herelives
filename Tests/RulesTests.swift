import Foundation
import Testing

let year = 365.25 * 86_400
let now = Date(timeIntervalSince1970: 1_798_000_000) // December 2026

func project(_ name: String, born: Double = 5, last: Double = 3, commits: Int = 10, words: String = "done",
             isPublic: Bool = false, mine: Bool = true, fork: Bool = false, remote: String? = nil, path: String? = nil) -> Project {
    Project(name: name, path: path, remote: remote, isPublic: isPublic, isFork: fork, isMine: mine,
            born: now.addingTimeInterval(-born * year), lastCommit: now.addingTimeInterval(-last * year), commits: commits, lastWords: words,
            githubWords: isPublic || (remote != nil && path == nil) ? words : nil)
}

struct RulesTests {
    func graves(_ p: [Project]) -> [Grave] { Graveyard.graves(from: p, now: now, deadAfter: .default) }

    @Test func deadAfterAYearWithoutCommits() {
        #expect(graves([project("a", last: 1.01), project("b", last: 0.98)]).map(\.project.name) == ["a"])
    }
    @Test func leavesOutForksAndOtherPeoplesProjects() {
        #expect(graves([project("a", mine: false), project("b", fork: true)]).isEmpty)
    }
    @Test func oldestDeathFirst() {
        #expect(graves([project("a", last: 2), project("b", last: 4), project("c", last: 3)]).map(\.project.name) == ["b", "c", "a"])
    }
    @Test func returnsUnderALongerName() {
        let g = graves([project("lantern", last: 3), project("lantern-app", born: 0.5, last: 0)])
        #expect(g.map(\.returnedAs?.name) == ["lantern-app"])
    }
    @Test func onlyWholeWordsAndLaterBirthsCount() {
        func back(_ dead: String, _ living: Project) -> Bool { graves([project(dead, last: 3), living])[0].returnedAs != nil }
        #expect(!back("lantern", project("lanterns", born: 0.5, last: 0)))
        #expect(!back("lantern", project("lantern-app", born: 4, last: 0)))
        #expect(!back("web", project("web-app", born: 0.5, last: 0)))
        #expect(!back("lantern", project("lantern-app", born: 0.5, last: 0, mine: false)))
        #expect(back("Recipe_Box", project("my-recipe-box2-recipe-box", born: 0.5, last: 0)))
        #expect(back("RecipeBox", project("recipe-box-ios", born: 0.5, last: 0)))
        #expect(back("lantern", project("Lantern", born: 0.5, last: 0)))
    }
    @Test func deadAfterReadsDurations() {
        #expect(DeadAfter("6m")?.before(now) == Calendar.current.date(byAdding: .month, value: -6, to: now))
        #expect(DeadAfter("90d") != nil && DeadAfter("2y") != nil && DeadAfter("3w") != nil)
        for bad in ["", "m", "0m", "-1y", "6", "6x", "99999999999999999999y", "1.5y"] { #expect(DeadAfter(bad) == nil) }
    }
}

struct MergeTests {
    @Test func remoteAddressesMeetInOneForm() {
        let key = "github.com/ada/lantern"
        for address in ["git@github.com:ada/lantern.git", "https://github.com/ada/lantern", "https://user:token@GitHub.com/Ada/lantern.git/",
                        "ssh://git@github.com:22/ada/lantern.git", "git://github.com/ada/lantern"] {
            #expect(Remote.key(address) == key)
        }
        #expect(Remote.key("/Volumes/backup/lantern.git") == nil)
        #expect(Remote.key("../lantern") == nil)
        #expect(Remote.key("") == nil)
    }
    @Test func newerCopyWinsAndGitHubDecidesWhatIsPublic() throws {
        let local = project("folder", born: 4, last: 1.5, commits: 40, words: "newer", remote: "github.com/ada/lantern", path: "/x")
        let hub = project("lantern", born: 5, last: 3, commits: 9, words: "older", isPublic: true, remote: "github.com/ada/lantern")
        for order in [[local, hub], [hub, local]] {
            let merged = Graveyard.merge(order)
            let one = try #require(merged.first)
            #expect(merged.count == 1)
            #expect(one.name == "lantern" && one.path == "/x" && one.isPublic)
            #expect(one.lastWords == "newer" && one.commits == 40)
            #expect(one.born == hub.born && one.lastCommit == local.lastCommit)
        }
    }
    /// A public project on GitHub, and work in local clones that was never pushed.
    func words(_ copies: [Project], revealed: Bool = false) -> [String?] {
        let orders = [copies, copies.reversed(), Array(copies.dropFirst()) + copies.prefix(1)]
        return orders.map {
            let one = Graveyard.merge($0)[0]
            return Epitaph(Grave(project: one, returnedAs: nil), revealed: revealed ? [one] : []).words
        }
    }
    let remote = "github.com/ada/lantern"

    @Test func unpushedWordsNeverReachThePicture() {
        let hub = project("lantern", last: 3, words: "published", isPublic: true, remote: remote)
        let clone = project("lantern", last: 1.5, words: "secret", remote: remote, path: "/x")
        let second = project("lantern", last: 1.2, words: "another secret", remote: remote, path: "/y")
        #expect(words([clone, hub]).allSatisfy { $0 == "published" })
        #expect(words([hub, clone, second]).allSatisfy { $0 == "published" })
        #expect(words([hub, clone, second], revealed: true).allSatisfy { $0 == "another secret" })
    }
    @Test func privateWordsDoNotStandInForMissingPublicOnes() {
        let hub = project("lantern", last: 1.5, words: "", isPublic: true, remote: remote)
        let clone = project("lantern", last: 3, words: "secret", remote: remote, path: "/x")
        #expect(words([clone, hub]).allSatisfy { $0 == nil })
    }
    @Test func aForkOnGitHubMakesItsCloneAFork() {
        let merged = Graveyard.merge([project("x", remote: "github.com/a/x", path: "/x"), project("x", mine: false, fork: true, remote: "github.com/a/x")])
        #expect(merged.count == 1 && merged[0].isFork)
    }
    @Test func projectsWithoutAnAddressStayApart() { #expect(Graveyard.merge([project("a", path: "/1/a"), project("a", path: "/2/a")]).count == 2) }
}

struct EpitaphTests {
    @Test func hidesEverythingTellingAboutAPrivateProject() {
        let g = Grave(project: project("secret", words: "password is x"), returnedAs: project("secret-two"))
        let e = Epitaph(g, revealed: [])
        #expect(e.name == nil && e.words == nil && e.returnedAs == nil && e.hasReturned && e.isHidden)
        #expect(e.commits == 10)
        #expect(!String(describing: e).contains("secret") && !String(describing: e).contains("password"))
    }
    @Test func findsProjectsToRevealByNameOrAddress() {
        let a = project("Api", remote: "github.com/ada/api"), b = project("api", last: 2, remote: "github.com/bob/api"), c = project("api-two")
        let graves = [Grave(project: a, returnedAs: c), Grave(project: b, returnedAs: c)]
        #expect(Graveyard.projects(called: "aPI", in: graves) == [a, b])
        #expect(Graveyard.projects(called: "Bob/api", in: graves) == [b])
        #expect(Graveyard.projects(called: "api-two", in: graves) == [c])
        #expect(Graveyard.projects(called: "nope", in: graves).isEmpty)
    }
    @Test func revealsOnlyTheGivenProjects() {
        let g = Grave(project: project("Secret"), returnedAs: project("secret-two"))
        let e = Epitaph(g, revealed: [g.project])
        #expect(e.name == "Secret" && e.words == "done" && !e.isHidden)
        #expect(e.returnedAs == nil)
        #expect(Epitaph(g, revealed: [g.project, g.returnedAs!]).returnedAs == "secret-two")
    }
    @Test func aHiddenStoneDoesNotNameItsPublicSuccessor() {
        let g = Grave(project: project("secret"), returnedAs: project("secret-app", isPublic: true))
        let e = Epitaph(g, revealed: [])
        #expect(e.name == nil && e.returnedAs == nil && e.hasReturned)
        #expect(Epitaph(g, revealed: [g.returnedAs!]).returnedAs == nil)
        #expect(Epitaph(g, revealed: [g.project]).returnedAs == "secret-app")
    }
    @Test func aPublicStoneDoesNotNameItsPrivateSuccessor() {
        let e = Epitaph(Grave(project: project("lantern", isPublic: true), returnedAs: project("lantern-app")), revealed: [])
        #expect(e.name == "lantern" && e.returnedAs == nil && e.hasReturned)
    }
    @Test func cleansOnlyControlCharacters() {
        func words(_ w: String) -> String? { Epitaph(Grave(project: project("a", words: w, isPublic: true), returnedAs: nil), revealed: []).words }
        #expect(words(".") == ".")
        #expect(words("giriş şimdilik İĞÜ") == "giriş şimdilik İĞÜ")
        #expect(words("a\u{1b}[31mb\u{202e}") == "a[31mb")
        #expect(words("  ") == nil)
    }
    @Test func aCrowdKeepsReturnedThenPublicThenBiggest() {
        var all = (0..<28).map { Grave(project: project("p\($0)", last: 20 - Double($0) / 2, commits: $0 + 1), returnedAs: nil) }
        all[0] = Grave(project: project("back", last: 21, commits: 1), returnedAs: project("back-2"))
        all[1] = Grave(project: project("open", last: 20.5, commits: 1, isPublic: true), returnedAs: nil)
        let (shown, more) = Graveyard.forPicture(all)
        #expect(shown.count == 20 && more == 8)
        #expect(shown.map(\.project.name) == ["back", "open"] + (10..<28).map { "p\($0)" })
    }
}
