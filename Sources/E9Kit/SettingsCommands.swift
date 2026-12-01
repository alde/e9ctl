/// Encoders for the non-button settings. Each returns the command(s) the firmware expects.
public enum SettingsCommands {
    /// The firmware has 8 stage slots; the vendor driver exposes 6 for the E9.
    public static let maxDPIStages = 6
    private static let dpiSlots = 8
    private static let unusedStage: [UInt8] = [0xFF, 0xFF]
    private enum DPIAxis {
        static let x: UInt8 = 0x02
        static let y: UInt8 = 0x12
    }

    /// One command per axis; both axes get the same stages.
    public static func dpi(stages: [Int], active: Int, sensor: Sensor) -> [Command] {
        let enabledMask = UInt8((1 << stages.count) - 1)
        let values = (0..<dpiSlots).flatMap { slot -> [UInt8] in
            guard slot < stages.count else { return unusedStage }
            let raw = stages[slot] / sensor.dpiStep - 1
            return [UInt8(raw & 0xFF), UInt8(raw >> 8)]
        }
        return [DPIAxis.x, DPIAxis.y].map { axis in
            Command(opcode: Opcode.dpiStages, arguments: [axis, UInt8(active), enabledMask] + values)
        }
    }

    public static func pollingRate(_ rate: PollingRate) -> Command {
        // The vendor driver zero-pads this one command.
        Command(opcode: Opcode.pollingRate, arguments: [1, rate.wireValue], padding: 0)
    }

    public static func liftOff(millimetres: Int) -> Command {
        Command(opcode: Opcode.liftOff, arguments: [1, UInt8(millimetres)])
    }

    /// The E9's modes take no brightness, speed, direction or colour, so those bytes stay zero.
    public static func lighting(_ mode: LightingMode) -> Command {
        Command(opcode: Opcode.lighting, arguments: [1, 0xFF, mode.rawValue, 0, 0])
    }

    public static func power(sleepMinutes: Int, wakeOnMove: Bool, lightsOffWhileMoving: Bool) -> Command {
        Command(opcode: Opcode.power, arguments: [1, UInt8(sleepMinutes), wakeOnMove.byte, lightsOffWhileMoving.byte])
    }

    public static func sensorTuning(angleSnap: Bool, motionSync: Bool, rippleControl: Bool) -> Command {
        Command(opcode: Opcode.sensorTuning, arguments: [1, angleSnap.byte, motionSync.byte, rippleControl.byte])
    }
}

public enum PollingRate: Int, CaseIterable, Sendable {
    case hz125 = 125, hz250 = 250, hz500 = 500, hz1000 = 1000, hz2000 = 2000, hz4000 = 4000, hz8000 = 8000

    var wireValue: UInt8 {
        switch self {
        case .hz125: return 8
        case .hz250: return 4
        case .hz500: return 2
        case .hz1000: return 1
        case .hz2000: return 17
        case .hz4000: return 18
        case .hz8000: return 20
        }
    }

    public init?(wireValue: UInt8) {
        guard let rate = Self.allCases.first(where: { $0.wireValue == wireValue }) else { return nil }
        self = rate
    }
}

public enum LightingMode: UInt8, CaseIterable, Sendable {
    case off = 0, spectralGradient, respiratoryChasing, colorfulStreaming, breathing, wave,
         meteorShower, colorfulCoverage, starsTwinkling, explosionFlash

    public var name: String {
        switch self {
        case .off: return "off"
        case .spectralGradient: return "spectral-gradient"
        case .respiratoryChasing: return "respiratory-chasing"
        case .colorfulStreaming: return "colorful-streaming"
        case .breathing: return "breathing"
        case .wave: return "wave"
        case .meteorShower: return "meteor-shower"
        case .colorfulCoverage: return "colorful-coverage"
        case .starsTwinkling: return "stars-twinkling"
        case .explosionFlash: return "explosion-flash"
        }
    }

    public init?(name: String) {
        guard let mode = Self.allCases.first(where: { $0.name == name.lowercased() }) else { return nil }
        self = mode
    }
}

/// Optical sensor, as reported in the status report. Determines DPI granularity and range.
public struct Sensor: Equatable, Sendable {
    public let type: UInt8

    public init(type: UInt8) {
        self.type = type
    }

    /// Sensors the vendor driver encodes in 50-DPI steps; the rest use 100.
    private static let fineStepTypes: Set<UInt8> = [0x95, 0x50, 0x70, 0x80]
    /// Name (as the vendor driver spells it) and maximum DPI per sensor type.
    private static let models: [UInt8: (name: String, maxDPI: Int)] = [
        0x11: ("3311", 24800), 0x15: ("3315", 16000), 0x95: ("3395", 36000),
        0x50: ("3950", 30000), 0x20: ("3220", 8000), 0x30: ("3230", 12000),
        0x12: ("3212", 4800), 0x09: ("3809", 6000), 0x03: ("S203", 6400),
        0x06: ("S205", 12800), 0x70: ("OM70", 30000), 0x80: ("SG8980", 26000),
    ]
    /// The vendor driver falls back to the PAW3395 (0x95) for unknown sensors.
    private static let fallbackType: UInt8 = 0x95

    public var dpiStep: Int {
        Self.fineStepTypes.contains(type) ? 50 : 100
    }

    public var maxDPI: Int {
        (Self.models[type] ?? Self.models[Self.fallbackType]!).maxDPI
    }

    /// Model name, or nil for types the vendor driver does not know.
    public var name: String? {
        Self.models[type]?.name
    }
}

private extension Bool {
    var byte: UInt8 { self ? 1 : 0 }
}
