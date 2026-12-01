import Foundation
import Testing
@testable import E9Kit

struct ConfigPlannerTests {
    /// PAW3395 (0x95) on a 1000 Hz connection (max rate code 1).
    private let status = DeviceStatus(report: [1, 0, 1, 100, 0, 3, 0, 1, 0x95])!

    private func plan(_ config: E9Config) throws -> [Command] {
        try ConfigPlanner(status: status).commands(for: config)
    }

    @Test func emptyConfigSendsNothing() throws {
        #expect(try plan(E9Config()).isEmpty)
    }

    @Test func vendorDefaultsAreValid() throws {
        #expect(try plan(.vendorDefaults).map(\.opcode) == [1, 1, 2, 2, 4, 5, 6, 7, 8])
    }

    @Test func remappedButtonGoesInTheRightSlotAndOthersKeepDefaults() throws {
        let packets = try plan(E9Config(buttons: ["1": "key:f13", "10": "media:mute"]))
        #expect(Array(packets[0].arguments.prefix(7)) == [0x02, 0x70, 0x00, 0x68, 0x70, 0x00, 0x1E])
        #expect(Array(packets[1].arguments.prefix(7)) == [0x12, 0x80, 0xE2, 0x00, 0x40, 0x02, 0x00])
    }

    @Test(arguments: ["left", "wheel-down", "dpi-cycle", "disabled", "lighting-toggle",
                      "key:f13", "key:⇧⌘4", "key:⌃", "key:⌃⌥delete", "key:⌘f13", "media:volume-up", "macro:burst"])
    func configTextRoundTrips(_ text: String) throws {
        #expect(try ButtonFunction(parsing: text).configText == text)
    }

    @Test func aliasesAndModifierOrderPrintCanonically() throws {
        #expect(try ButtonFunction(parsing: "key:Option+Return").configText == "key:⌥enter")
        #expect(try ButtonFunction(parsing: "key:cmd+shift+4").configText == "key:⇧⌘4")
    }

    @Test(arguments: ["key:⇧⌘4", "key:⇧+⌘+4", "key:cmd+⇧4", "key:⌘shift+4", "key:shift+cmd+4"])
    func chordSpellingsAgree(_ text: String) throws {
        #expect(try ButtonFunction(parsing: text) == .key(modifiers: 0x0A, usage: 0x21))
    }

    @Test func rightHandModifiersAreRejectedInChords() {
        #expect(throws: ParseError.self) { try ButtonFunction(parsing: "key:rcmd+a") }
    }

    @Test func macroStepsAcceptModifierSymbols() throws {
        #expect(try MacroStep(parsing: "down:⌘") == MacroStep(.key(KeyUsage(usage: 0xE3), pressed: true)))
    }

    @Test func vendorDefaultButtonsMatchTheVendorTemplate() {
        let buttons = E9Config.vendorDefaults.buttons ?? [:]
        #expect(buttons["1"] == "key:0")
        #expect(buttons["10"] == "key:⌘d")
        #expect(buttons["13"] == "left")
        #expect(buttons.count == 17)
    }

    @Test func sectionsAreNamedAndOrdered() throws {
        let config = E9Config(
            buttons: ["3": "macro:m"], macros: ["m": MacroConfig(steps: ["tap:a"])],
            pollingRate: 500, lighting: "off")
        #expect(try plan(config).isEmpty == false)
        let names = try ConfigPlanner(status: status).sections(for: config).map(\.name.rawValue)
        #expect(names == ["buttons", "macros", "polling-rate", "lighting"])
    }

    @Test func sensorNamesComeFromTheVendorTable() {
        #expect(Sensor(type: 0x11).name == "3311")
        #expect(Sensor(type: 0xEE).name == nil)
    }

    @Test func chordsCombineModifierBits() throws {
        #expect(try ButtonFunction(parsing: "key:cmd+shift+4") == .key(modifiers: 0x0A, usage: 0x21))
        #expect(try ButtonFunction(parsing: "key:ctrl") == .key(modifiers: 0x01, usage: 0))
    }

    @Test(arguments: [
        (MacroConfig(steps: ["tap:a"]), [UInt8](arrayLiteral: 0x90, 0x23, 0x01)),
        (MacroConfig(mode: .whileHeld, steps: ["tap:a"]), [0x90, 0x13, 0x00]),
        (MacroConfig(mode: .untilKeyPress, steps: ["tap:a"]), [0x90, 0x43, 0x00]),
    ])
    func macroModesUseTheFirmwareCodes(_ macro: MacroConfig, _ code: [UInt8]) throws {
        let commands = try plan(E9Config(buttons: ["3": "macro:m"], macros: ["m": macro]))
        // Button 3's code is the third 3-byte slot after the packet marker.
        #expect(Array(commands[0].arguments[7...9]) == code)
    }

    @Test func macroModeMayBeLeftOutOfAConfigFile() throws {
        let macro = try JSONDecoder().decode(MacroConfig.self, from: Data(#"{"steps": ["tap:a"]}"#.utf8))
        #expect(macro == MacroConfig(mode: .repeat, steps: ["tap:a"]))
    }

    @Test func macroOnWheelButtonUsesRemappedSlot() throws {
        let config = E9Config(
            buttons: ["16": "macro:spin"],
            macros: ["spin": MacroConfig(mode: .repeat, count: 3, steps: ["tap:a"])])
        let commands = try plan(config)
        // Button 16's code sits in the second packet, after buttons 10-15.
        #expect(Array(commands[1].arguments[19...21]) == [0x90, 0x2D, 0x03])
        #expect(commands[2] == MacroEncoder.eraseCommand)
        #expect(commands[3].arguments[2] == 13)
    }

    @Test(arguments: [
        E9Config(buttons: ["13": "right"]),
        E9Config(buttons: ["14": "macro:x"], macros: ["x": MacroConfig(steps: ["tap:a"])]),
        E9Config(buttons: ["2": "macro:missing"]),
        E9Config(buttons: ["18": "left"]),
        E9Config(buttons: ["1": "jump"]),
        E9Config(buttons: ["1": "macro:empty"], macros: ["empty": MacroConfig(steps: [])]),
        E9Config(dpi: DPIConfig(stages: [825], activeStage: 1)),
        E9Config(dpi: DPIConfig(stages: [800], activeStage: 2)),
        E9Config(dpi: DPIConfig(stages: [50_000], activeStage: 1)),
        E9Config(pollingRate: 2000),
        E9Config(pollingRate: 300),
        E9Config(liftOffMillimetres: 3),
        E9Config(lighting: "disco"),
        E9Config(power: PowerConfig(sleepMinutes: 0, wakeOnMove: true, lightsOffWhileMoving: false)),
    ])
    func rejectsInvalidConfig(_ config: E9Config) {
        #expect(throws: ParseError.self) { try plan(config) }
    }
}
