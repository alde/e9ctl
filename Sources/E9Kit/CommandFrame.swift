/// One command sent to the mouse in feature report 0x06.
///
/// Wire layout (31 bytes): `[opcode, seq, arg0, checksum, arg1, arg2, ...]`.
/// The unchecksummed frame is padded to 30 bytes first, so the pad byte counts
/// towards the checksum. The vendor driver seeds the sum with 6, the report ID.
public struct CommandFrame: Equatable, Sendable {
    public static let reportID: UInt8 = 0x06
    public static let length = 31
    private static let unchecksummedLength = length - 1
    private static let checksumIndex = 3

    public let opcode: UInt8
    public let sequence: UInt8
    public let arguments: [UInt8]
    public let padding: UInt8

    public init(opcode: UInt8, sequence: UInt8, arguments: [UInt8], padding: UInt8) {
        precondition(arguments.count <= Self.unchecksummedLength - 2, "command arguments exceed frame size")
        self.opcode = opcode
        self.sequence = sequence
        self.arguments = arguments
        self.padding = padding
    }

    public var bytes: [UInt8] {
        var frame = [opcode, sequence] + arguments
        frame += Array(repeating: padding, count: Self.unchecksummedLength - frame.count)
        frame.insert(frame.reduce(Self.reportID, &+), at: Self.checksumIndex)
        return frame
    }
}

/// A command before it is given a sequence number.
public struct Command: Equatable, Sendable {
    public let opcode: UInt8
    public let arguments: [UInt8]
    public let padding: UInt8

    public init(opcode: UInt8, arguments: [UInt8], padding: UInt8 = 0xFF) {
        self.opcode = opcode
        self.arguments = arguments
        self.padding = padding
    }
}

/// Wire opcodes, named after what the vendor driver does with them.
public enum Opcode {
    public static let buttonMap: UInt8 = 0x01
    public static let dpiStages: UInt8 = 0x02
    public static let pollingRate: UInt8 = 0x04
    public static let liftOff: UInt8 = 0x05
    public static let lighting: UInt8 = 0x06
    public static let power: UInt8 = 0x07
    public static let sensorTuning: UInt8 = 0x08
    public static let factoryReset: UInt8 = 0x0F
    public static let writeMacroChunk: UInt8 = 0x10
    public static let eraseMacros: UInt8 = 0x11
}
