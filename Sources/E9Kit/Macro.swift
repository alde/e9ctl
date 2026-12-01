public enum MouseButton: UInt8, CaseIterable, Sendable {
    // Bit positions in the firmware's mouse-button mask.
    case left = 0, right, middle, back, forward
}

public enum MacroAction: Equatable, Sendable {
    case key(KeyUsage, pressed: Bool)
    case mouse(MouseButton, pressed: Bool)
    case wheel(up: Bool)
}

/// One action followed by a pause before the next one.
public struct MacroStep: Equatable, Sendable {
    /// The firmware stores delays in 12 bits.
    public static let maxDelayMilliseconds = 4095

    public let action: MacroAction
    public let delayMilliseconds: Int

    public init(_ action: MacroAction, delayMilliseconds: Int = 0) {
        self.action = action
        self.delayMilliseconds = min(max(delayMilliseconds, 0), Self.maxDelayMilliseconds)
    }
}

public struct Macro: Equatable, Sendable {
    public let steps: [MacroStep]

    public init(steps: [MacroStep]) {
        self.steps = steps
    }
}
