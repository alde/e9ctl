/// The user's desired mouse configuration. Every section is optional; only present
/// sections are written. The firmware takes the button map whole, so buttons left
/// out of `buttons` revert to their defaults whenever `buttons` is present.
public struct E9Config: Codable, Equatable, Sendable {
    public var buttons: [String: String]?
    public var macros: [String: MacroConfig]?
    public var dpi: DPIConfig?
    public var pollingRate: Int?
    public var liftOffMillimetres: Int?
    public var lighting: String?
    public var power: PowerConfig?
    public var sensor: SensorTuningConfig?

    public init(
        buttons: [String: String]? = nil, macros: [String: MacroConfig]? = nil, dpi: DPIConfig? = nil,
        pollingRate: Int? = nil, liftOffMillimetres: Int? = nil, lighting: String? = nil,
        power: PowerConfig? = nil, sensor: SensorTuningConfig? = nil
    ) {
        self.buttons = buttons
        self.macros = macros
        self.dpi = dpi
        self.pollingRate = pollingRate
        self.liftOffMillimetres = liftOffMillimetres
        self.lighting = lighting
        self.power = power
        self.sensor = sensor
    }

    /// The vendor's out-of-box settings, as a starting point to edit.
    public static let vendorDefaults = E9Config(
        buttons: Dictionary(uniqueKeysWithValues: ButtonLayout.defaults.map { (String($0.key), $0.value.configText) }),
        macros: [:],
        dpi: DPIConfig(stages: [800, 1200, 1600, 2400, 3200, 6400], activeStage: 2),
        pollingRate: 1000,
        liftOffMillimetres: 2,
        lighting: "colorful-streaming",
        power: PowerConfig(sleepMinutes: 20, wakeOnMove: true, lightsOffWhileMoving: true),
        sensor: SensorTuningConfig(angleSnap: false, motionSync: true, rippleControl: false)
    )
}

public struct MacroConfig: Codable, Equatable, Sendable {
    public var mode: MacroMode
    /// Times to play in `repeat` mode.
    public var count: Int?
    public var steps: [String]

    public init(mode: MacroMode = .repeat, count: Int? = nil, steps: [String]) {
        self.mode = mode
        self.count = count
        self.steps = steps
    }

    /// `mode` may be left out of a config file; it then plays the macro `count` times (once by default).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            mode: try container.decodeIfPresent(MacroMode.self, forKey: .mode) ?? .repeat,
            count: try container.decodeIfPresent(Int.self, forKey: .count),
            steps: try container.decode([String].self, forKey: .steps))
    }
}

public struct DPIConfig: Codable, Equatable, Sendable {
    public var stages: [Int]
    /// The stage to start on, counting from 1 as `get status` does.
    public var activeStage: Int

    public init(stages: [Int], activeStage: Int) {
        self.stages = stages
        self.activeStage = activeStage
    }
}

public struct PowerConfig: Codable, Equatable, Sendable {
    public var sleepMinutes: Int
    public var wakeOnMove: Bool
    public var lightsOffWhileMoving: Bool

    public init(sleepMinutes: Int, wakeOnMove: Bool, lightsOffWhileMoving: Bool) {
        self.sleepMinutes = sleepMinutes
        self.wakeOnMove = wakeOnMove
        self.lightsOffWhileMoving = lightsOffWhileMoving
    }
}

public struct SensorTuningConfig: Codable, Equatable, Sendable {
    public var angleSnap: Bool
    public var motionSync: Bool
    public var rippleControl: Bool

    public init(angleSnap: Bool, motionSync: Bool, rippleControl: Bool) {
        self.angleSnap = angleSnap
        self.motionSync = motionSync
        self.rippleControl = rippleControl
    }
}
