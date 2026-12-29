import Foundation
import Testing

struct OptionsTests {
    @Test func readsEverything() throws {
        let o = try Options(["/tmp", "--after", "6m", "--reveal", "a", "--reveal", "b", "--only", "x", "--no-github", "--out", "p.png"])
        #expect(o.folder == "/tmp" && o.reveal == ["a", "b"] && o.only == "x" && !o.github && o.out == "p.png")
        let d = try Options([])
        #expect(d.folder == nil && d.github && d.reveal.isEmpty && d.out == NSHomeDirectory() + "/herelives.png")
    }
    @Test func explainsMistakes() {
        for bad in [["--after"], ["--after", "soon"], ["--nope"], ["/tmp", "/usr"], ["/no/such/folder"], ["--reveal"]] {
            #expect(throws: Options.Mistake.self) { try Options(bad) }
        }
    }
}

struct TableTests {
    let words = "giriş sayfası da bitince çıkıyoruz işte ığ"
    @Test func alignsColumns() {
        let graves = [Grave(project: project("şeker", commits: 1200, words: "."), returnedAs: project("şeker-app", born: 0.5)),
                      Grave(project: project("a-longer-name", commits: 1, words: words), returnedAs: nil),
                      Grave(project: project("quiet", words: ""), returnedAs: nil)]
        #expect(Table.lines(graves, width: 200) == [
            "şeker          2021 – 2023   1,200 commits   \".\"",
            "               here lives: şeker-app, 2026",
            "a-longer-name  2021 – 2023        1 commit   \"\(words)\"",
            "quiet          2021 – 2023      10 commits",
        ])
    }
    @Test func cutsLongWordsToTheWindow() {
        let lines = Table.lines([Grave(project: project("a", words: String(repeating: "x", count: 300)), returnedAs: nil)], width: 80)
        #expect(lines[0].count == 80 && lines[0].hasSuffix("…\""))
    }
}
