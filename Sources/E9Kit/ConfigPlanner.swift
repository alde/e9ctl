/// Validates a config against the connected mouse and turns it into the command
/// sequence to send. Order follows the vendor driver: buttons, macros, then settings.
public struct ConfigPlanner {
    static let liftOffRange = 1...2
    /// The vendor driver's sleep slider range for the E9.
    static let sleepMinutesRange = 1...20
    static let repeatCountRange = 1...255

    private let status: DeviceStatus

    public init(status: DeviceStatus) {
        self.status = status
    }

    /// The commands grouped by config section, in sending order.
    public func sections(for config: E9Config) throws -> [PlannedSection] {
        var sections: [PlannedSection] = []
        if let buttons = config.buttons {
            sections += try buttonSections(buttons, macros: config.macros ?? [:])
        }
        if let dpi = config.dpi { sections.append(PlannedSection(.dpi, try dpiCommands(dpi))) }
        if let rate = config.pollingRate { sections.append(PlannedSection(.pollingRate, [try pollingRateCommand(rate)])) }
        if let lod = config.liftOffMillimetres { sections.append(PlannedSection(.liftOff, [try liftOffCommand(lod)])) }
        if let lighting = config.lighting { sections.append(PlannedSection(.lighting, [try lightingCommand(lighting)])) }
        if let power = config.power { sections.append(PlannedSection(.power, [try powerCommand(power)])) }
        if let sensor = config.sensor {
            sections.append(PlannedSection(.sensor, [SettingsCommands.sensorTuning(
                angleSnap: sensor.angleSnap, motionSync: sensor.motionSync, rippleControl: sensor.rippleControl)]))
        }
        return sections
    }

    public func commands(for config: E9Config) throws -> [Command] {
        try sections(for: config).flatMap(\.commands)
    }

    /// The button map, plus a macros section when any button runs one.
    private func buttonSections(_ buttons: [String: String], macros: [String: MacroConfig]) throws -> [PlannedSection] {
        var codes = ButtonLayout.defaults.mapValues { $0.code() }
        var macroCommands: [Command] = []
        for (key, text) in buttons.sorted(by: { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }) {
            let button = try buttonNumber(key)
            let function = try ButtonFunction(parsing: text)
            try checkAllowed(function, on: button)
            if case let .macro(name) = function {
                guard let macro = macros[name] else { throw ParseError("button \(button) uses undefined macro '\(name)'") }
                codes[button] = try macroCode(macro, button: button)
                macroCommands += try MacroEncoder.commands(for: parse(macro, name: name), slot: ButtonLayout.macroSlot(for: button))
            } else {
                codes[button] = function.code()
            }
        }
        let map = PlannedSection(.buttons, ButtonLayout.commands(for: codes))
        return macroCommands.isEmpty ? [map] : [map, PlannedSection(.macros, [MacroEncoder.eraseCommand] + macroCommands)]
    }

    private func buttonNumber(_ key: String) throws -> Int {
        guard let number = Int(key), ButtonLayout.buttonNumbers.contains(number) else {
            throw ParseError("button '\(key)' is not 1–17")
        }
        return number
    }

    private func checkAllowed(_ function: ButtonFunction, on button: Int) throws {
        if button == ButtonLayout.fixedLeftClick, function != .mouse(.left) {
            throw ParseError("button 13 is left click and cannot be remapped")
        }
        if button == ButtonLayout.noMacroButton, case .macro = function {
            throw ParseError("button 14 cannot run macros")
        }
    }

    private func macroCode(_ macro: MacroConfig, button: Int) throws -> [UInt8] {
        let count = macro.count ?? 1
        guard macro.mode != .repeat || Self.repeatCountRange.contains(count) else {
            throw ParseError("macro repeat count must be \(Self.repeatCountRange.text)")
        }
        return ButtonFunction.macroCode(slot: ButtonLayout.macroSlot(for: button), mode: macro.mode, repeatCount: UInt8(count))
    }

    private func parse(_ macro: MacroConfig, name: String) throws -> Macro {
        let steps = try macro.steps.flatMap(MacroStep.parseSequence)
        guard (1...MacroEncoder.maxSteps).contains(steps.count) else {
            throw ParseError("macro '\(name)' must have 1–\(MacroEncoder.maxSteps) steps, has \(steps.count)")
        }
        return Macro(steps: steps)
    }

    private func dpiCommands(_ dpi: DPIConfig) throws -> [Command] {
        let sensor = Sensor(type: status.sensorType)
        let allowed = sensor.dpiStep...sensor.maxDPI
        guard (1...SettingsCommands.maxDPIStages).contains(dpi.stages.count) else {
            throw ParseError("DPI needs 1–\(SettingsCommands.maxDPIStages) stages")
        }
        if let bad = dpi.stages.first(where: { !allowed.contains($0) || $0 % sensor.dpiStep != 0 }) {
            throw ParseError("DPI \(bad) must be a multiple of \(sensor.dpiStep) within \(allowed.text)")
        }
        guard (1...dpi.stages.count).contains(dpi.activeStage) else {
            throw ParseError("active DPI stage must be 1–\(dpi.stages.count)")
        }
        return SettingsCommands.dpi(stages: dpi.stages, active: dpi.activeStage - 1, sensor: sensor)
    }

    private func pollingRateCommand(_ hertz: Int) throws -> Command {
        guard let rate = PollingRate(rawValue: hertz) else {
            throw ParseError("polling rate must be one of \(PollingRate.allCases.map(\.rawValue))")
        }
        guard hertz <= status.maxPollingRate else {
            throw ParseError("this connection supports at most \(status.maxPollingRate) Hz")
        }
        return SettingsCommands.pollingRate(rate)
    }

    private func liftOffCommand(_ millimetres: Int) throws -> Command {
        guard Self.liftOffRange.contains(millimetres) else { throw ParseError("lift-off must be 1 or 2 mm") }
        return SettingsCommands.liftOff(millimetres: millimetres)
    }

    private func lightingCommand(_ name: String) throws -> Command {
        guard let mode = LightingMode(name: name) else {
            throw ParseError("lighting must be one of \(LightingMode.allCases.map(\.name))")
        }
        return SettingsCommands.lighting(mode)
    }

    private func powerCommand(_ power: PowerConfig) throws -> Command {
        guard Self.sleepMinutesRange.contains(power.sleepMinutes) else {
            throw ParseError("sleep must be \(Self.sleepMinutesRange.text) minutes")
        }
        return SettingsCommands.power(
            sleepMinutes: power.sleepMinutes, wakeOnMove: power.wakeOnMove, lightsOffWhileMoving: power.lightsOffWhileMoving)
    }
}

/// One config section's worth of commands.
public struct PlannedSection: Equatable, Sendable {
    public enum Name: String, Sendable {
        case buttons, macros, dpi, pollingRate = "polling-rate", liftOff = "lift-off", lighting, power, sensor
    }

    public let name: Name
    public let commands: [Command]

    public init(_ name: Name, _ commands: [Command]) {
        self.name = name
        self.commands = commands
    }
}

private extension ClosedRange where Bound == Int {
    /// Human form for messages, e.g. "1–20", not Swift's "1...20".
    var text: String { "\(lowerBound)–\(upperBound)" }
}
