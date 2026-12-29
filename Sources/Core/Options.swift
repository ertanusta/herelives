import Foundation

struct Options {
    struct Mistake: Error { let text: String }
    static let help = """
    herelives finds your abandoned git projects and draws their graveyard.

    Usage: herelives [folder] [options]

      folder            look only in this folder, and on GitHub
      --only NAME       a picture of this one stone
      --after TIME      how long without a commit is dead: 90d, 6m, 2y (default 1y)
      --reveal NAME     show this private project in the picture; can be repeated
      --out FILE        where to save the picture (default ~/herelives.png)
      --no-github       do not contact GitHub
      --help, --version

    Private projects are always shown here and always hidden in the picture.
    """

    var folder: String?
    var only: String?
    var after = DeadAfter.default
    var reveal: Set<String> = []
    var out = NSHomeDirectory() + "/herelives.png"
    var github = true

    init(_ arguments: [String]) throws {
        var rest = arguments[...]
        func value(_ name: String) throws -> String {
            guard let value = rest.popFirst() else { throw Mistake(text: "\(name) needs a value.") }
            return value
        }
        while let argument = rest.popFirst() {
            switch argument {
            case "--only": only = try value(argument)
            case "--reveal": reveal.insert(try value(argument))
            case "--out": out = try value(argument)
            case "--no-github": github = false
            case "--after":
                let text = try value(argument)
                guard let time = DeadAfter(text) else { throw Mistake(text: "\"\(text)\" is not a time. Try 90d, 6m or 2y.") }
                after = time
            case let option where option.hasPrefix("-"): throw Mistake(text: "Unknown option \(option). See herelives --help.")
            default:
                guard folder == nil else { throw Mistake(text: "Name one folder only.") }
                var isFolder: ObjCBool = false
                guard FileManager.default.fileExists(atPath: argument, isDirectory: &isFolder), isFolder.boolValue else { throw Mistake(text: "There is no folder at \(argument).") }
                folder = URL(fileURLWithPath: argument).resolvingSymlinksInPath().path
            }
        }
    }
}
