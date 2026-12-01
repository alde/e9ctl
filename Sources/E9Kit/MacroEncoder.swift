/// Turns a macro into the firmware's 3-byte-per-step format and splits it into
/// write-chunk commands.
///
/// Step layout: `[flags | delayHigh4, delayLow8, value]` where flags are
/// 0x80 = release, 0x30 = key, 0x20 = modifier bitmask, 0x10 = mouse-button bitmask,
/// 0x60 = wheel. The delay is the pause *after* the step.
public enum MacroEncoder {
    static let chunkDataSize = 25
    /// The chunk header packs index and count into one nibble each.
    static let maxChunks = 15
    private static let bytesPerStep = 3
    public static let maxSteps = maxChunks * chunkDataSize / bytesPerStep

    /// Clears every stored macro; sent once before writing any.
    static let eraseCommand = Command(opcode: Opcode.eraseMacros, arguments: [1, 0xFF], padding: 0)

    private enum Flag {
        static let release: UInt8 = 0x80
        static let key: UInt8 = 0x30
        static let modifier: UInt8 = 0x20
        static let mouse: UInt8 = 0x10
        static let wheel: UInt8 = 0x60
    }
    private static let wheelUp: UInt8 = 0x01
    private static let wheelDown: UInt8 = 0xFF

    public static func encode(_ step: MacroStep) -> [UInt8] {
        let delayHigh = UInt8((step.delayMilliseconds >> 8) & 0x0F)
        let delayLow = UInt8(step.delayMilliseconds & 0xFF)
        let (flags, value) = flagsAndValue(for: step.action)
        return [flags | delayHigh, delayLow, value]
    }

    /// Write-chunk commands with arguments `[index<<4 | count, 1 + dataLength, slot, data...]`.
    static func commands(for macro: Macro, slot: UInt8) -> [Command] {
        precondition((1...maxSteps).contains(macro.steps.count), "macro must have 1–\(maxSteps) steps")
        let data = macro.steps.flatMap(encode)
        let pieces = stride(from: 0, to: data.count, by: chunkDataSize).map {
            Array(data[$0..<min($0 + chunkDataSize, data.count)])
        }
        return pieces.enumerated().map { index, piece in
            let header = [UInt8(index << 4 | pieces.count), UInt8(1 + piece.count), slot]
            return Command(opcode: Opcode.writeMacroChunk, arguments: header + piece, padding: 0)
        }
    }

    private static func flagsAndValue(for action: MacroAction) -> (UInt8, UInt8) {
        switch action {
        case let .key(key, pressed):
            let release = pressed ? 0 : Flag.release
            if let bit = key.modifierBit { return (Flag.modifier | release, 1 << bit) }
            return (Flag.key | release, key.usage)
        case let .mouse(button, pressed):
            return (Flag.mouse | (pressed ? 0 : Flag.release), 1 << button.rawValue)
        case let .wheel(up):
            return (Flag.wheel, up ? wheelUp : wheelDown)
        }
    }
}
