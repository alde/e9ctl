import ArgumentParser
import E9Kit
import TerminalKit

struct Reset: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Restore the mouse's factory settings.")

    @Flag(help: "Confirm the reset; it wipes buttons, macros and settings.")
    var yes = false

    func run() throws {
        guard yes else { throw ValidationError("This wipes the mouse's settings. Re-run with --yes.") }
        let reporter = ProgramIdentity.statusReporter()
        reporter.reportIdleOnInterrupt()
        reporter.report(.working, message: "Resetting to factory settings")
        try reportingFailure(to: reporter) { try E9Device(transport: try IOKitTransport()).factoryReset() }
        reporter.report(.done, message: "Reset to factory settings")
        print("mouse reset")
    }
}
