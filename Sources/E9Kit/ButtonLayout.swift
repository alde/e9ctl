/// The E9's 17 physical buttons as the firmware numbers them (vendor template `V1000_SM809`).
public enum ButtonLayout {
    public static let buttonNumbers = 1...17
    /// Left click; the vendor driver refuses to remap it so the mouse stays usable.
    public static let fixedLeftClick = 13
    /// Right click; the vendor driver does not allow macros on it.
    public static let noMacroButton = 14

    public static let defaults: [Int: ButtonFunction] = [
        1: .key(modifiers: 0, usage: 0x27), 2: .key(modifiers: 0, usage: 0x1E),
        3: .key(modifiers: 0, usage: 0x1F), 4: .key(modifiers: 0, usage: 0x20),
        5: .key(modifiers: 0, usage: 0x21), 6: .key(modifiers: 0, usage: 0x22),
        7: .key(modifiers: 0, usage: 0x23), 8: .mouse(.forward), 9: .mouse(.back),
        10: .key(modifiers: 8, usage: 0x07), 11: .dpi(.up), 12: .dpi(.down),
        13: .mouse(.left), 14: .mouse(.right), 15: .mouse(.middle),
        16: .mouse(.wheelUp), 17: .mouse(.wheelDown),
    ]

    /// Restrictions the vendor driver places on buttons, for listings.
    public static let notes: [Int: String] = [
        fixedLeftClick: "fixed", noMacroButton: "no-macros",
    ]

    /// The 4-bit button slot used in macro codes; the wheel buttons don't fit and are remapped.
    static func macroSlot(for button: Int) -> UInt8 {
        switch button {
        case 16: return 13
        case 17: return 14
        default: return UInt8(button)
        }
    }

    /// Splits the full map into the firmware's two button-map packets (buttons 1–9, then 10–17).
    static func commands(for codes: [Int: [UInt8]]) -> [Command] {
        let firstPacket: UInt8 = 0x02, secondPacket: UInt8 = 0x12
        let unset: [UInt8] = [0xFF, 0xFF, 0xFF]
        let packet = { (marker: UInt8, buttons: ClosedRange<Int>) in
            Command(opcode: Opcode.buttonMap, arguments: [marker] + buttons.flatMap { codes[$0] ?? unset })
        }
        return [packet(firstPacket, 1...9), packet(secondPacket, 10...17)]
    }
}
