import Testing
@testable import E9Kit

struct MacroTests {
    private func encode(_ text: String) throws -> [UInt8] {
        try MacroStep.parseSequence(text).flatMap(MacroEncoder.encode)
    }

    @Test func tapExpandsToPressAndReleaseSharingTheDelay() throws {
        #expect(try encode("tap:a@30") == [0x30, 0x1E, 0x04, 0xB0, 0x1E, 0x04])
    }

    @Test func modifiersEncodeAsBitmask() throws {
        #expect(try encode("down:shift") == [0x20, 0x00, 0x02])
        #expect(try encode("up:rcmd") == [0xA0, 0x00, 0x80])
    }

    @Test func mouseButtonsEncodeAsBitmask() throws {
        #expect(try encode("up:mouse-left") == [0x90, 0x00, 0x01])
        #expect(try encode("down:mouse-forward") == [0x10, 0x00, 0x10])
    }

    @Test func delaysSplitAcrossTwelveBits() throws {
        #expect(try encode("wheel:up@256") == [0x61, 0x00, 0x01])
        #expect(try encode("wheel:down@4095") == [0x6F, 0xFF, 0xFF])
    }

    @Test func rejectsDelaysTheFirmwareCannotStore() {
        #expect(throws: ParseError.self) { try MacroStep(parsing: "down:a@4096") }
    }

    @Test func shortMacroFitsOneChunk() throws {
        let macro = Macro(steps: try MacroStep.parseSequence("tap:a@30"))
        let chunks = MacroEncoder.commands(for: macro, slot: 5)
        #expect(chunks.map(\.arguments) == [[0x01, 0x07, 0x05, 0x30, 0x1E, 0x04, 0xB0, 0x1E, 0x04]])
    }

    @Test func longMacroSplitsIntoNumberedChunks() throws {
        let steps = try (0..<5).flatMap { _ in try MacroStep.parseSequence("tap:b") }
        let chunks = MacroEncoder.commands(for: Macro(steps: steps), slot: 13)
        // 30 bytes: one full 25-byte chunk, then 5 bytes.
        #expect(chunks.map { Array($0.arguments.prefix(3)) } == [[0x02, 26, 13], [0x12, 6, 13]])
        #expect(chunks.map(\.arguments.count) == [28, 8])
    }
}
