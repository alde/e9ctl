import Foundation

public enum E9Error: Error, CustomStringConvertible {
    case commandRejected(opcode: UInt8)
    case noStatusReport

    public var description: String {
        switch self {
        case let .commandRejected(opcode):
            return "Mouse did not acknowledge command 0x\(String(opcode, radix: 16)) after retries."
        case .noStatusReport:
            return "Mouse sent no status report."
        }
    }
}

/// Pauses the protocol needs between steps. The vendor driver uses these values;
/// the firmware appears to need the breathing room. Tests use `.immediate`.
public struct ProtocolTiming: Sendable {
    /// Before each send attempt; grows by `retryBackoff` per retry.
    public var beforeSend: Double
    public var retryBackoff: Double
    /// Between sending a command and reading its acknowledgement.
    public var beforeAck: Double
    public var statusTimeout: Double

    public static let vendor = ProtocolTiming(beforeSend: 0.100, retryBackoff: 0.050, beforeAck: 0.060, statusTimeout: 1.0)
    public static let immediate = ProtocolTiming(beforeSend: 0, retryBackoff: 0, beforeAck: 0, statusTimeout: 0)
}

/// The E9's configuration protocol on top of a raw HID transport.
public final class E9Device {
    static let statusReportID: UInt8 = 0x04
    static let wakeReportID: UInt8 = 0x05
    static let reportLength = 31
    static let ackSuccess: UInt8 = 1
    static let maxAttempts = 3
    static let factoryResetCommand = Command(opcode: Opcode.factoryReset, arguments: [1, 0xFF], padding: 0)

    private let transport: HIDTransport
    private let timing: ProtocolTiming
    private var sequence: UInt8

    /// The firmware appears to treat a repeated sequence number as a retransmit: it acks
    /// the command without applying it. Each process starts somewhere random so a new run
    /// is unlikely to reuse the number the previous run ended on.
    public init(transport: HIDTransport, timing: ProtocolTiming = .vendor, initialSequence: UInt8 = .random(in: 0...UInt8.max)) {
        self.transport = transport
        self.timing = timing
        self.sequence = initialSequence
    }

    /// Sends each command in order, stopping at the first one the firmware rejects.
    /// `acknowledged` is called with each frame once the firmware has accepted it.
    public func send(_ commands: [Command], acknowledged: (CommandFrame) -> Void = { _ in }) throws {
        for command in commands { acknowledged(try send(command)) }
    }

    /// Sends a command and waits for the firmware to acknowledge it, retrying as the vendor driver does.
    @discardableResult
    public func send(_ command: Command) throws -> CommandFrame {
        let frame = CommandFrame(
            opcode: command.opcode, sequence: nextSequence(), arguments: command.arguments, padding: command.padding)
        for attempt in 0..<Self.maxAttempts {
            pause(timing.beforeSend + Double(attempt) * timing.retryBackoff)
            try transport.sendFeatureReport(id: CommandFrame.reportID, payload: frame.bytes)
            pause(timing.beforeAck)
            if try isAcknowledged() { return frame }
        }
        throw E9Error.commandRejected(opcode: command.opcode)
    }

    /// Reads the firmware's status report. Reading feature report 0x05 prompts the mouse to send it.
    public func status() throws -> DeviceStatus {
        _ = try transport.receiveFeatureReport(id: Self.wakeReportID, length: Self.reportLength)
        guard let report = try transport.nextInputReport(id: Self.statusReportID, timeout: timing.statusTimeout),
              let status = DeviceStatus(report: report)
        else { throw E9Error.noStatusReport }
        return status
    }

    /// Validates a config against what the mouse reports and returns the sections to send.
    public func plan(_ config: E9Config) throws -> [PlannedSection] {
        try ConfigPlanner(status: try status()).sections(for: config)
    }

    public func factoryReset() throws {
        try send(Self.factoryResetCommand)
    }

    /// The status is the first payload byte. The vendor reads index 1 because WebHID's
    /// receiveFeatureReport keeps the report ID; this transport strips it.
    private func isAcknowledged() throws -> Bool {
        let ack = try transport.receiveFeatureReport(id: CommandFrame.reportID, length: Self.reportLength)
        return ack.first == Self.ackSuccess
    }

    private func nextSequence() -> UInt8 {
        defer { sequence &+= 1 }
        return sequence
    }

    private func pause(_ seconds: Double) {
        if seconds > 0 { Thread.sleep(forTimeInterval: seconds) }
    }
}
