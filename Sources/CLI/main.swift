import Foundation

let version = "0.1.0"
func complain(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }
func short(_ path: String) -> String { path.hasPrefix(NSHomeDirectory() + "/") ? "~" + path.dropFirst(NSHomeDirectory().count) : path }

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.contains("--help") || arguments.contains("-h") { print(Options.help); exit(0) }
if arguments.contains("--version") { print(version); exit(0) }

let options: Options
do { options = try Options(arguments) } catch { complain((error as? Options.Mistake)?.text ?? "\(error)"); exit(2) }
guard Tool.git != nil else { complain("git is missing. Install it with: xcode-select --install"); exit(1) }

let isTerminal = isatty(STDOUT_FILENO) == 1
if isatty(STDERR_FILENO) == 1 { FileHandle.standardError.write(Data("Walking among your projects…".utf8)) }
let scan = Scan.run(folder: options.folder, github: options.github)
if isatty(STDERR_FILENO) == 1 { FileHandle.standardError.write(Data("\r\u{1b}[K".utf8)) }

switch scan.github {
case .noTool: complain("Only projects on this Mac: to include GitHub, install gh (brew install gh) and run gh auth login.\n")
case .noAnswer: complain("Only projects on this Mac: GitHub did not answer. Check gh auth status.\n")
case .included, .notAsked: break
}

var graves = Graveyard.graves(from: scan.projects, now: Date(), deadAfter: options.after)
if let only = options.only {
    graves = graves.filter { $0.project.name.lowercased() == only.lowercased() }
    if graves.isEmpty { complain("No grave is called \(only)."); exit(1) }
}
var revealed: Set<Project> = []
for name in options.reveal.sorted() {
    let found = Graveyard.projects(called: name, in: graves)
    switch found.count {
    case 0: complain("Nothing to reveal: no grave is called \(name).")
    case 1: revealed.insert(found[0])
    default:
        complain("Not revealed: \(found.count) projects are called \(name). Use owner/name for the ones on GitHub:")
        for project in found { complain("  " + (project.remote ?? project.path.map(short) ?? project.name)) }
    }
}
if graves.isEmpty {
    print(Graveyard.noGraves(scan.projects))
    exit(0)
}

var window = winsize()
let width = isTerminal && ioctl(STDOUT_FILENO, UInt(TIOCGWINSZ), &window) == 0 && window.ws_col > 40 ? Int(window.ws_col) : 200
Table.lines(graves, width: width).forEach { print($0) }

let picture = Picture(graves, revealed: revealed)
do { try picture.png().write(to: URL(fileURLWithPath: options.out)) } catch { complain("\nThe picture could not be saved at \(short(options.out))."); exit(1) }
let count = graves.count == 1 ? "1 grave" : "\(graves.count) graves"
let hidden = picture.hidden == 0 ? "" : " (\(picture.hidden) private \(picture.hidden == 1 ? "name" : "names") hidden)"
print("\n\(count). Picture saved: \(short(URL(fileURLWithPath: options.out).path))\(hidden)")
