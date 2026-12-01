/// A USB HID keyboard usage (page 0x07), addressed by a friendly name.
public struct KeyUsage: Equatable, Hashable, Sendable {
    public let usage: UInt8

    public init(usage: UInt8) {
        self.usage = usage
    }

    public init?(name: String) {
        let lowered = name.lowercased()
        guard let usage = Self.usagesByName[Self.aliases[lowered] ?? lowered] else { return nil }
        self.usage = usage
    }

    /// The canonical name, as printed back in configs; nil for usages without one.
    public var name: String? {
        Self.namesByUsage[usage]
    }

    /// Bit in the HID modifier byte (0 = left ctrl ... 7 = right GUI), or nil for ordinary keys.
    public var modifierBit: UInt8? {
        (Self.firstModifier...Self.lastModifier).contains(usage) ? usage - Self.firstModifier : nil
    }

    /// Canonical names with their usages, sorted by usage.
    public static var all: [(name: String, usage: UInt8)] {
        usagesByName.map { ($0.key, $0.value) }.sorted { $0.usage < $1.usage }
    }

    private static let firstModifier: UInt8 = 0xE0
    private static let lastModifier: UInt8 = 0xE7

    /// The left-hand modifiers' macOS symbols, in menu order (⌃⌥⇧⌘).
    public static let modifierSymbols: [(symbol: Character, key: KeyUsage)] = [
        ("⌃", KeyUsage(usage: 0xE0)), ("⌥", KeyUsage(usage: 0xE2)), ("⇧", KeyUsage(usage: 0xE1)), ("⌘", KeyUsage(usage: 0xE3)),
    ]

    /// Accepted spellings that map onto a canonical name, including the modifier symbols.
    private static let aliases: [String: String] = [
        "return": "enter", "escape": "esc",
        "ctrl": "lctrl", "shift": "lshift", "alt": "lalt", "option": "lalt", "cmd": "lcmd",
    ].merging(modifierSymbols.map { (String($0.symbol), namesByUsage[$0.key.usage]!) }) { first, _ in first }

    private static let usagesByName: [String: UInt8] = {
        var table: [String: UInt8] = [:]
        for (offset, letter) in "abcdefghijklmnopqrstuvwxyz".enumerated() {
            table[String(letter)] = 0x04 + UInt8(offset)
        }
        for (offset, digit) in "1234567890".enumerated() {
            table[String(digit)] = 0x1E + UInt8(offset)
            table["num\(digit)"] = 0x59 + UInt8(offset)
        }
        for number in 1...12 { table["f\(number)"] = 0x3A + UInt8(number - 1) }
        for number in 13...24 { table["f\(number)"] = 0x68 + UInt8(number - 13) }
        return table.merging(namedKeys) { first, _ in first }
    }()

    private static let namesByUsage = Dictionary(uniqueKeysWithValues: usagesByName.map { ($0.value, $0.key) })

    private static let namedKeys: [String: UInt8] = [
        "enter": 0x28, "esc": 0x29, "backspace": 0x2A, "tab": 0x2B, "space": 0x2C,
        "minus": 0x2D, "equal": 0x2E, "lbracket": 0x2F, "rbracket": 0x30, "backslash": 0x31,
        "semicolon": 0x33, "quote": 0x34, "grave": 0x35, "comma": 0x36, "period": 0x37,
        "slash": 0x38, "capslock": 0x39,
        "printscreen": 0x46, "scrolllock": 0x47, "pause": 0x48, "insert": 0x49, "home": 0x4A,
        "pageup": 0x4B, "delete": 0x4C, "end": 0x4D, "pagedown": 0x4E,
        "right": 0x4F, "left": 0x50, "down": 0x51, "up": 0x52, "numlock": 0x53,
        "numdivide": 0x54, "nummultiply": 0x55, "numminus": 0x56, "numplus": 0x57,
        "numenter": 0x58, "numperiod": 0x63,
        "lctrl": 0xE0, "lshift": 0xE1, "lalt": 0xE2, "lcmd": 0xE3,
        "rctrl": 0xE4, "rshift": 0xE5, "ralt": 0xE6, "rcmd": 0xE7,
    ]
}
