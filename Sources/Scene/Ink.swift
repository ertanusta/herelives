import AppKit

/// The same seed always gives the same scene.
struct Dice {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func roll(_ range: ClosedRange<CGFloat>) -> CGFloat {
        range.lowerBound + CGFloat(next() >> 11) / CGFloat(1 << 53) * (range.upperBound - range.lowerBound)
    }
}

extension NSColor {
    static func hex(_ value: Int, _ alpha: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: alpha)
    }
}

/// All drawing uses a context whose y axis points down.
enum Ink {
    static let gold = NSColor.hex(0xFFCF6B)

    static func serif(_ size: CGFloat, _ weight: NSFont.Weight, italic: Bool = false) -> NSFont {
        var descriptor = NSFont.systemFont(ofSize: size, weight: weight).fontDescriptor.withDesign(.serif)!
        if italic { descriptor = descriptor.withSymbolicTraits(.italic) }
        return NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size, weight: weight)
    }

    static func keepingState(_ draw: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        draw()
        NSGraphicsContext.restoreGraphicsState()
    }

    static func glow(_ center: NSPoint, _ radius: CGFloat, _ colors: [NSColor]) {
        NSGradient(colors: colors)!.draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])
    }

    /// Text that shrinks from `largest` to `smallest` to fit, and is cut with "…" when that is not enough.
    struct Fitted {
        let text: NSAttributedString
        let size: NSSize
        func draw(centeredAt x: CGFloat, top: CGFloat, width: CGFloat) {
            text.draw(with: NSRect(x: x - width / 2, y: top, width: width, height: size.height + 2), options: [.usesLineFragmentOrigin])
        }
    }

    static func fit(_ string: String, largest: CGFloat, smallest: CGFloat, width: CGFloat, lines: Int, height: CGFloat = .infinity,
                    closing: String = "", font: (CGFloat) -> NSFont) -> Fitted {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        func text(_ s: String, _ size: CGFloat) -> NSAttributedString { NSAttributedString(string: s, attributes: [.font: font(size), .paragraphStyle: style]) }
        func measure(_ t: NSAttributedString) -> NSSize {
            t.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin]).size
        }
        func fits(_ s: String, _ size: CGFloat, wholeWords: Bool) -> Bool {
            let line = measure(text("Xg", size)).height, all = measure(text(s, size)).height
            guard all <= line * (CGFloat(lines) + 0.4), all <= height else { return false }
            return !wholeWords || s.split(whereSeparator: { $0 == " " || $0 == "\u{200B}" }).allSatisfy { text(String($0), size).size().width <= width }
        }
        var size = largest
        while size > smallest {
            if fits(string, size, wholeWords: true) { let t = text(string, size); return Fitted(text: t, size: measure(t)) }
            size -= max(0.25, largest / 40)
        }
        var shown = string
        if !fits(string, smallest, wholeWords: false) {
            let characters = Array(string.dropLast(closing.count))
            var low = 0, high = characters.count
            while low < high {
                let middle = (low + high + 1) / 2
                if fits(String(characters[..<middle]) + "…" + closing, smallest, wholeWords: false) { low = middle } else { high = middle - 1 }
            }
            shown = String(characters[..<low]).trimmingCharacters(in: .whitespaces) + "…" + closing
        }
        let t = text(shown, smallest)
        return Fitted(text: t, size: measure(t))
    }

    /// Lets long names break after a separator or before a capital.
    static func breakable(_ name: String) -> String {
        var result = "", previous: Character = " "
        for c in name {
            if c.isUppercase, previous.isLowercase { result.append("\u{200B}") }
            result.append(c)
            if "-_./".contains(c) { result.append("\u{200B}") }
            previous = c
        }
        return result
    }
}

extension NSAttributedString {
    func colored(_ color: NSColor) -> NSAttributedString {
        let copy = NSMutableAttributedString(attributedString: self)
        copy.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: length))
        return copy
    }
}
