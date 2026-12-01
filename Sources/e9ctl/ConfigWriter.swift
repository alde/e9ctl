import E9Kit
import Foundation
import TerminalKit

/// Validates or writes a config, reports progress over OSC 7501, prints the
/// kubectl-style result, and records what reached the mouse in the store.
struct ConfigWriter {
    /// Names the work in status reports, e.g. the config file or the setting.
    let label: String
    let dryRun: Bool
    let output: OutputFormat
    let store: ConfigStore

    func run(_ config: E9Config) throws {
        guard !dryRun else { return try plan(config).print(as: output) }
        // Read the saved config before touching the mouse, so a broken file stops us first.
        let saved = try store.load()
        let result = try write(config)
        try store.save(saved.merging(config.restricted(to: Set(result.sections.map(\.name)))))
        try result.print(as: output)
        if let failure = result.failure { throw failure }
    }

    /// Validates against the connected mouse when one is readable; never writes.
    private func plan(_ config: E9Config) throws -> ApplyResult {
        let status = (try? E9Device(transport: IOKitTransport()).status()) ?? .assumed
        let sections = try ConfigPlanner(status: status).sections(for: config)
        var sequence: UInt8 = 0
        let applied = sections.map { section in
            AppliedSection(name: section.name, frames: section.commands.map { command in
                sequence &+= 1
                return CommandFrame(opcode: command.opcode, sequence: sequence, arguments: command.arguments, padding: command.padding)
            })
        }
        return ApplyResult(dryRun: true, sections: applied, assumedStatus: status == .assumed)
    }

    private func write(_ config: E9Config) throws -> ApplyResult {
        let reporter = ProgramIdentity.statusReporter()
        reporter.reportIdleOnInterrupt()
        reporter.report(.working, message: "Applying \(label)")
        let device = E9Device(transport: try reportingFailure(to: reporter) { try IOKitTransport() })
        let sections = try reportingFailure(to: reporter) { try device.plan(config) }
        let result = SectionWriter(device: device, reporter: reporter).write(sections)
        if let failure = result.failure {
            reporter.report(.error, message: "\(failure)")
        } else {
            reporter.report(.done, message: "Applied \(label)")
        }
        return result
    }
}

/// Sends planned sections, reporting progress as each frame is acknowledged.
/// Stops at the first failure and keeps what was written, so the output shows it.
struct SectionWriter {
    let device: E9Device
    let reporter: ProgramStatusReporter

    func write(_ sections: [PlannedSection]) -> ApplyResult {
        let total = max(sections.reduce(0) { $0 + $1.commands.count }, 1)
        var sent = 0
        var applied: [AppliedSection] = []
        for section in sections {
            var frames: [CommandFrame] = []
            do {
                try device.send(section.commands) { frame in
                    frames.append(frame)
                    sent += 1
                    reporter.report(.working, progress: sent * 100 / total, message: "Writing \(section.name.rawValue)")
                }
            } catch {
                return ApplyResult(dryRun: false, sections: applied, failure: error)
            }
            applied.append(AppliedSection(name: section.name, frames: frames))
        }
        return ApplyResult(dryRun: false, sections: applied)
    }
}

struct AppliedSection {
    let name: PlannedSection.Name
    let frames: [CommandFrame]
}

struct ApplyResult {
    let dryRun: Bool
    let sections: [AppliedSection]
    var assumedStatus = false
    var failure: Error?

    struct Item: Encodable {
        let section: String
        let result: String
        let frames: [String]
    }

    struct Document: Encodable {
        let dryRun: Bool
        let items: [Item]
    }

    /// kubectl's apply style: one `<name> configured` line per section.
    func print(as format: OutputFormat) throws {
        let items = sections.map { Item(section: $0.name.rawValue, result: "configured", frames: $0.frames.map { hex($0.bytes) }) }
        switch format {
        case .table:
            if assumedStatus { FileHandle.standardError.write(Data("No mouse readable; validated against a 3395 sensor at up to 1000 Hz.\n".utf8)) }
            for item in items { Swift.print("\(item.section) \(item.result)\(dryRun ? " (dry run)" : "")") }
        case .json:
            try printJSON(Document(dryRun: dryRun, items: items))
        }
    }
}

/// Runs a step, reporting `error` to the terminal before rethrowing.
func reportingFailure<T>(to reporter: ProgramStatusReporter, _ step: () throws -> T) throws -> T {
    do {
        return try step()
    } catch {
        reporter.report(.error, message: "\(error)")
        throw error
    }
}

extension DeviceStatus {
    /// Stand-in for dry runs without a readable mouse: 3395 sensor (0x95), 1000 Hz ceiling (code 1).
    static let assumed = DeviceStatus(report: [1, 0, 1, 100, 0, 3, 0, 1, 0x95])!
}
