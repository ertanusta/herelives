import AppKit
import Testing

@MainActor struct PictureTests {
    func graves(_ count: Int) -> [Grave] { (0..<count).map { Grave(project: project("p\($0)", last: 30 - Double($0) / 2), returnedAs: nil) } }

    @Test(arguments: [1, 2, 3, 4, 5, 6, 7, 9, 10, 12, 13, 16, 17, 20, 40]) func stonesFitWithoutTouching(count: Int) {
        let picture = Picture(graves(count), revealed: [])
        let stones = picture.stones()
        #expect(stones.count == min(count, 20) && picture.more == max(0, count - 20))
        for (i, stone) in stones.enumerated() {
            #expect(stone.minX > 10 && stone.maxX < picture.size.width - 10 && stone.minY > 215 && stone.maxY < picture.size.height - 50)
            for other in stones[(i + 1)...] { #expect(!stone.intersects(other)) }
        }
    }
    @Test func savesAPictureThatCanBePosted() throws {
        let data = Picture(graves(18), revealed: []).png()
        let image = try #require(NSBitmapImageRep(data: data))
        #expect(image.pixelsWide == 1620 && image.pixelsHigh == 2160)
        #expect(data.count < 5_000_000)
    }
    @Test func hiddenProjectsWithTheSameFactsLookTheSame() {
        // If a hidden name or message reached the drawing, these two would differ.
        let a = Grave(project: project("alpha", words: "one"), returnedAs: project("alpha-2", born: 0.5))
        let b = Grave(project: project("completely different", words: "two words"), returnedAs: project("beta", born: 0.5, isPublic: true))
        #expect(Picture([a], revealed: []).png(scale: 0.5) == Picture([b], revealed: []).png(scale: 0.5))
        #expect(Picture([a], revealed: [a.project]).png(scale: 0.5) != Picture([a], revealed: []).png(scale: 0.5))
    }
}

@MainActor struct FitTests {
    func fit(_ s: String, lines: Int = 2, closing: String = "") -> String {
        Ink.fit(s, largest: 40, smallest: 20, width: 200, lines: lines, closing: closing) { Ink.serif($0, .regular) }.text.string
    }
    @Test func keepsWhatFitsAndCutsTheRest() {
        #expect(fit("short") == "short")
        let cut = fit("“" + String(repeating: "word ", count: 80) + "”", closing: "”")
        #expect(cut.hasSuffix("…”") && cut.count > 20 && cut.count < 60)
        #expect(fit(String(repeating: "x", count: 500)).hasSuffix("…"))
    }
}
