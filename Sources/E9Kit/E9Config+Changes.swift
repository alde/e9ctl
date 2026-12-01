extension E9Config {
    /// Keeps only the given sections. The button map and its macros travel together,
    /// because writing the map is what decides which macros the mouse runs.
    public func restricted(to sections: Set<PlannedSection.Name>) -> E9Config {
        let keepsButtons = sections.contains(.buttons)
        return E9Config(
            buttons: keepsButtons ? buttons : nil,
            macros: keepsButtons ? macros : nil,
            dpi: sections.contains(.dpi) ? dpi : nil,
            pollingRate: sections.contains(.pollingRate) ? pollingRate : nil,
            liftOffMillimetres: sections.contains(.liftOff) ? liftOffMillimetres : nil,
            lighting: sections.contains(.lighting) ? lighting : nil,
            power: sections.contains(.power) ? power : nil,
            sensor: sections.contains(.sensor) ? sensor : nil)
    }

    /// This config with every section present in `written` replaced by it. Sections
    /// replace whole, matching the firmware, which takes each section whole.
    public func merging(_ written: E9Config) -> E9Config {
        var merged = self
        if written.buttons != nil {
            merged.buttons = written.buttons
            merged.macros = written.macros
        }
        merged.dpi = written.dpi ?? dpi
        merged.pollingRate = written.pollingRate ?? pollingRate
        merged.liftOffMillimetres = written.liftOffMillimetres ?? liftOffMillimetres
        merged.lighting = written.lighting ?? lighting
        merged.power = written.power ?? power
        merged.sensor = written.sensor ?? sensor
        return merged
    }
}

/// One setting changed from the command line.
public enum SettingChange: Equatable, Sendable {
    case button(Int, function: String)
    case dpi(stages: [Int], activeStage: Int)
    case pollingRate(Int)
    case liftOff(millimetres: Int)
    case lighting(String)
    case sleepMinutes(Int)
    case wakeOnMove(Bool)
    case lightsOffWhileMoving(Bool)
    case angleSnap(Bool)
    case motionSync(Bool)
    case rippleControl(Bool)

    /// The config section to write for this change. Sections the firmware takes
    /// whole (buttons, power, sensor) start from `current`, or the vendor's
    /// defaults where `current` has none, so their other values are kept.
    public func patch(over current: E9Config) -> E9Config {
        let defaults = E9Config.vendorDefaults
        switch self {
        case let .button(number, function):
            var buttons = current.buttons ?? defaults.buttons ?? [:]
            buttons[String(number)] = function
            return E9Config(buttons: buttons, macros: current.macros)
        case let .dpi(stages, activeStage): return E9Config(dpi: DPIConfig(stages: stages, activeStage: activeStage))
        case let .pollingRate(hertz): return E9Config(pollingRate: hertz)
        case let .liftOff(millimetres): return E9Config(liftOffMillimetres: millimetres)
        case let .lighting(mode): return E9Config(lighting: mode)
        case .sleepMinutes, .wakeOnMove, .lightsOffWhileMoving:
            return E9Config(power: patchPower(current.power ?? defaults.power!))
        case .angleSnap, .motionSync, .rippleControl:
            return E9Config(sensor: patchSensor(current.sensor ?? defaults.sensor!))
        }
    }

    private func patchPower(_ power: PowerConfig) -> PowerConfig {
        var power = power
        switch self {
        case let .sleepMinutes(minutes): power.sleepMinutes = minutes
        case let .wakeOnMove(enabled): power.wakeOnMove = enabled
        case let .lightsOffWhileMoving(enabled): power.lightsOffWhileMoving = enabled
        default: break
        }
        return power
    }

    private func patchSensor(_ sensor: SensorTuningConfig) -> SensorTuningConfig {
        var sensor = sensor
        switch self {
        case let .angleSnap(enabled): sensor.angleSnap = enabled
        case let .motionSync(enabled): sensor.motionSync = enabled
        case let .rippleControl(enabled): sensor.rippleControl = enabled
        default: break
        }
        return sensor
    }
}
