import Foundation

enum Table {
    static func lines(_ graves: [Grave], width: Int) -> [String] {
        let rows = graves.map { Epitaph(uncensored: $0) }
        let names = rows.map { $0.name?.count ?? 0 }.max() ?? 0, counts = rows.map(\.commitCount.count).max() ?? 0
        return rows.flatMap { row in
            let name = row.name ?? ""
            var line = name + String(repeating: " ", count: names - name.count) + "  \(row.years)   "
                + String(repeating: " ", count: counts - row.commitCount.count) + row.commitCount
            if let words = row.words {
                let room = max(10, width - line.count - 5)
                line += "   \"" + (words.count > room ? words.prefix(room - 1) + "…" : words) + "\""
            }
            guard let next = row.returnedAs, let date = row.returnedOn else { return [line] }
            return [line, String(repeating: " ", count: names + 2) + "here lives: \(next), \(Calendar(identifier: .gregorian).component(.year, from: date))"]
        }
    }
}
