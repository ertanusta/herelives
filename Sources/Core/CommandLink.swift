import Foundation

/// Makes the terminal tool inside the app available as `herelives`.
enum CommandLink {
    struct NoPlace: Error {}

    /// Links the tool in the first folder that can be written to. Replaces an older link, never a file.
    static func install(tool: String, folders: [String]) throws -> String {
        let files = FileManager.default
        for folder in folders where files.isWritableFile(atPath: folder) {
            let link = folder + "/herelives"
            if (try? files.destinationOfSymbolicLink(atPath: link)) != nil { try? files.removeItem(atPath: link) }
            if (try? files.createSymbolicLink(atPath: link, withDestinationPath: tool)) != nil { return link }
        }
        throw NoPlace()
    }
    static func byHand(_ tool: String) -> String {
        "sudo mkdir -p /usr/local/bin && sudo ln -sf '\(tool.replacingOccurrences(of: "'", with: "'\\''"))' /usr/local/bin/herelives"
    }
}
