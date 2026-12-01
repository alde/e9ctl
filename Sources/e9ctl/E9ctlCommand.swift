import ArgumentParser
import E9Kit
import TerminalKit

@main
struct E9ctlCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "e9ctl",
        abstract: "Configure the SOLAKAKA E9 MMO mouse on macOS.",
        subcommands: [Get.self, SetCommand.self, Apply.self, Defaults.self, Reset.self]
    )
}

/// Identifies this program in OSC 7501 status reports.
enum ProgramIdentity {
    static let app = "e9ctl"
    static let title = "E9 mouse"

    static func statusReporter() -> ProgramStatusReporter {
        .standardError(app: app, title: title)
    }
}
