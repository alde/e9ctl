public struct ParseError: Error, Equatable, CustomStringConvertible {
    public let description: String

    public init(_ description: String) {
        self.description = description
    }
}

/// How a macro plays, named after the vendor driver's descriptions
/// ("runs until key release", "runs specified times", "runs until any key pressed").
public enum MacroMode: String, Codable, Sendable {
    case whileHeld = "while-held"
    /// Plays `count` times; a count of 1 plays it once.
    case `repeat`
    case untilKeyPress = "until-key-press"

    /// High nibble of the macro function code's second byte.
    var wireValue: UInt8 {
        switch self {
        case .whileHeld: return 1
        case .repeat: return 2
        case .untilKeyPress: return 4
        }
    }
}

/// What a button does, as the firmware's 3-byte function code.
public enum ButtonFunction: Equatable, Sendable {
    case mouse(MouseButtonMask)
    /// A key with optional modifiers. Modifier-only chords use a zero usage.
    case key(modifiers: UInt8, usage: UInt8)
    case media(MediaKey)
    case dpi(DPIAction)
    case lightingToggle
    case disabled
    case macro(name: String)

    public enum DPIAction: UInt8, Sendable {
        case cycle = 1, up = 2, down = 3
    }

    private enum Kind {
        static let mouse: UInt8 = 0x10
        static let dpi: UInt8 = 0x40
        static let special: UInt8 = 0x60
        static let key: UInt8 = 0x70
        static let media: UInt8 = 0x80
        static let macro: UInt8 = 0x90
    }
    private static let lightingToggleCode: UInt8 = 0x04

    /// Encodes every function except macros, which need the button and macro settings.
    public func code() -> [UInt8] {
        switch self {
        case let .mouse(mask): return [Kind.mouse, mask.rawValue, 0]
        case let .key(modifiers, usage): return [Kind.key, modifiers, usage]
        case let .media(key): return [Kind.media, UInt8(key.usage & 0xFF), UInt8(key.usage >> 8)]
        case let .dpi(action): return [Kind.dpi, action.rawValue, 0]
        case .lightingToggle: return [Kind.special, Self.lightingToggleCode, 0]
        case .disabled: return [Kind.special, 0, 0]
        case .macro: preconditionFailure("macro codes depend on the button; use macroCode")
        }
    }

    static func macroCode(slot: UInt8, mode: MacroMode, repeatCount: UInt8) -> [UInt8] {
        [Kind.macro, mode.wireValue << 4 | slot & 0x0F, mode == .repeat ? repeatCount : 0]
    }
}

public struct MouseButtonMask: OptionSet, Equatable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let left = MouseButtonMask(rawValue: 1 << 0)
    public static let right = MouseButtonMask(rawValue: 1 << 1)
    public static let middle = MouseButtonMask(rawValue: 1 << 2)
    public static let back = MouseButtonMask(rawValue: 1 << 3)
    public static let forward = MouseButtonMask(rawValue: 1 << 4)
    public static let wheelUp = MouseButtonMask(rawValue: 1 << 5)
    public static let wheelDown = MouseButtonMask(rawValue: 1 << 6)
}

/// HID consumer-page usages the vendor driver offers.
public enum MediaKey: String, CaseIterable, Sendable {
    case playPause = "play-pause", next, previous, stop, mute
    case volumeUp = "volume-up", volumeDown = "volume-down"

    var usage: UInt16 {
        switch self {
        case .playPause: return 0x00CD
        case .next: return 0x00B5
        case .previous: return 0x00B6
        case .stop: return 0x00B7
        case .mute: return 0x00E2
        case .volumeUp: return 0x00E9
        case .volumeDown: return 0x00EA
        }
    }
}
