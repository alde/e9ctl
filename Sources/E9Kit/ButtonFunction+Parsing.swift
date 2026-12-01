import Foundation

extension ButtonFunction {
    /// Parses config syntax: `left`, `wheel-up`, `dpi-cycle`, `disabled`, `lighting-toggle`,
    /// `key:cmd+shift+a`, `media:volume-up`, `macro:<name>`.
    public init(parsing text: String) throws {
        let (prefix, value) = Self.split(text)
        switch prefix {
        case "key": self = try Self.parseChord(value)
        case "macro" where !value.isEmpty: self = .macro(name: value)
        case "media":
            guard let key = MediaKey(rawValue: value) else {
                throw ParseError("unknown media key '\(value)'; expected one of \(MediaKey.allCases.map(\.rawValue))")
            }
            self = .media(key)
        case nil:
            guard let simple = Self.simpleFunctions[value] else {
                throw ParseError("unknown button function '\(text)'")
            }
            self = simple
        default:
            throw ParseError("unknown button function '\(text)'")
        }
    }

    private static let simpleFunctions: [String: ButtonFunction] = [
        "left": .mouse(.left), "right": .mouse(.right), "middle": .mouse(.middle),
        "back": .mouse(.back), "forward": .mouse(.forward),
        "wheel-up": .mouse(.wheelUp), "wheel-down": .mouse(.wheelDown),
        "dpi-cycle": .dpi(.cycle), "dpi-up": .dpi(.up), "dpi-down": .dpi(.down),
        "lighting-toggle": .lightingToggle, "disabled": .disabled,
    ]

    /// The chord's modifier byte uses HID modifier bits; only the left-hand four are used.
    private static let maxChordModifierBit: UInt8 = 3

    /// The function in config syntax; parsing it gives back the same function.
    public var configText: String {
        switch self {
        case let .key(modifiers, usage): return "key:" + Self.chordText(modifiers: modifiers, usage: usage)
        case let .media(key): return "media:\(key.rawValue)"
        case let .macro(name): return "macro:\(name)"
        default: return Self.simpleFunctions.first { $0.value == self }?.key ?? "unknown"
        }
    }

    /// Every function in config syntax with a short description, for listings.
    public static var catalogue: [(name: String, description: String)] {
        let simple = simpleFunctions.keys.sorted().map { ($0, simpleDescriptions[$0] ?? "") }
        let media = MediaKey.allCases.map { ("media:\($0.rawValue)", "media key") }
        return simple + media + [
            ("key:<chord>", "key with optional modifiers, e.g. key:f13, key:⇧⌘4 or key:cmd+shift+4"),
            ("macro:<name>", "macro from the config's macros section"),
        ]
    }

    private static let simpleDescriptions: [String: String] = [
        "left": "left click", "right": "right click", "middle": "middle click",
        "back": "browser back", "forward": "browser forward",
        "wheel-up": "scroll up", "wheel-down": "scroll down",
        "dpi-cycle": "next DPI stage, wrapping", "dpi-up": "next DPI stage", "dpi-down": "previous DPI stage",
        "lighting-toggle": "lighting on/off", "disabled": "does nothing",
    ]

    /// macOS style: modifier symbols in menu order, then the key, e.g. `⇧⌘4`.
    private static func chordText(modifiers: UInt8, usage: UInt8) -> String {
        let symbols = KeyUsage.modifierSymbols.filter { modifiers & chordBit($0.key) != 0 }.map(\.symbol)
        let key = usage == 0 ? "" : KeyUsage(usage: usage).name ?? String(format: "0x%02x", usage)
        return String(symbols) + key
    }

    private static func chordBit(_ modifier: KeyUsage) -> UInt8 {
        1 << (modifier.modifierBit ?? 0)
    }

    private static func split(_ text: String) -> (prefix: String?, value: String) {
        let lowered = text.lowercased().trimmingCharacters(in: .whitespaces)
        guard let colon = lowered.firstIndex(of: ":") else { return (nil, lowered) }
        return (String(lowered[..<colon]), String(lowered[lowered.index(after: colon)...]))
    }

    /// Accepts words joined by `+` (`cmd+shift+4`), macOS symbols (`⇧⌘4`), or a mix.
    private static func parseChord(_ chord: String) throws -> ButtonFunction {
        var modifiers: UInt8 = 0
        var usage: UInt8?
        for token in try chordTokens(chord) {
            if let bit = token.modifierBit {
                guard bit <= maxChordModifierBit else { throw ParseError("'\(chord)': only left-hand modifiers work in key chords") }
                modifiers |= 1 << bit
            } else if usage != nil {
                throw ParseError("'\(chord)' has more than one non-modifier key")
            } else {
                usage = token.usage
            }
        }
        guard modifiers != 0 || usage != nil else { throw ParseError("empty key chord") }
        return .key(modifiers: modifiers, usage: usage ?? 0)
    }

    /// Splits on `+`, peeling leading modifier symbols off each part.
    private static func chordTokens(_ chord: String) throws -> [KeyUsage] {
        try chord.split(separator: "+").flatMap { part -> [KeyUsage] in
            let symbols = part.prefix { char in KeyUsage.modifierSymbols.contains { $0.symbol == char } }
            let rest = String(part.dropFirst(symbols.count))
            let peeled = symbols.compactMap { char in KeyUsage.modifierSymbols.first { $0.symbol == char }?.key }
            guard !rest.isEmpty else { return peeled }
            guard let key = KeyUsage(name: rest) else { throw ParseError("unknown key '\(rest)'") }
            return peeled + [key]
        }
    }
}

extension MacroStep {
    /// Parses `down:<key>`, `up:<key>`, `wheel:up|down`, each with an optional `@<ms>` delay.
    /// Mouse buttons are written `mouse-left`, `mouse-right`, `mouse-middle`, `mouse-back`, `mouse-forward`.
    public init(parsing text: String) throws {
        let (body, delay) = try Self.splitDelay(text.lowercased())
        let parts = body.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { throw ParseError("macro step '\(text)' needs the form action:target") }
        self.init(try Self.parseAction(verb: parts[0], target: parts[1]), delayMilliseconds: delay)
    }

    /// Expands `tap:<key>@ms` into a press and release that share the delay.
    public static func parseSequence(_ text: String) throws -> [MacroStep] {
        guard text.lowercased().hasPrefix("tap:") else { return [try MacroStep(parsing: text)] }
        let rest = text.dropFirst("tap:".count)
        return [try MacroStep(parsing: "down:\(rest)"), try MacroStep(parsing: "up:\(rest)")]
    }

    private static func splitDelay(_ text: String) throws -> (String, Int) {
        guard let at = text.firstIndex(of: "@") else { return (text, 0) }
        guard let delay = Int(text[text.index(after: at)...]), (0...maxDelayMilliseconds).contains(delay) else {
            throw ParseError("delay in '\(text)' must be 0–\(maxDelayMilliseconds) ms")
        }
        return (String(text[..<at]), delay)
    }

    private static func parseAction(verb: String, target: String) throws -> MacroAction {
        if verb == "wheel" {
            guard target == "up" || target == "down" else { throw ParseError("wheel direction must be up or down") }
            return .wheel(up: target == "up")
        }
        guard verb == "down" || verb == "up" else { throw ParseError("unknown macro action '\(verb)'") }
        let pressed = verb == "down"
        if target.hasPrefix("mouse-") {
            guard let button = mouseButtons[String(target.dropFirst("mouse-".count))] else {
                throw ParseError("unknown mouse button '\(target)'")
            }
            return .mouse(button, pressed: pressed)
        }
        guard let key = KeyUsage(name: target) else { throw ParseError("unknown key '\(target)'") }
        return .key(key, pressed: pressed)
    }

    private static let mouseButtons: [String: MouseButton] = [
        "left": .left, "right": .right, "middle": .middle, "back": .back, "forward": .forward,
    ]
}
