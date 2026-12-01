import ArgumentParser
import E9Kit

struct SetCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "set",
        abstract: "Change one setting on the mouse and record it in the saved config.",
        discussion: """
            button <1-17> <function>           e.g. set button 3 key:⇧⌘4 (see get functions)
            dpi <stage,stage,...>              e.g. set dpi 800,1600,3200 --active-stage 2
            polling-rate <hz>                  125 250 500 1000 2000 4000 8000
            lift-off <mm>                      1 or 2
            lighting <name|code>               e.g. set lighting meteor-shower, set lighting 6
            sleep <minutes>                    1–20
            wake-on-move <on|off>
            lights-off-while-moving <on|off>
            angle-snap <on|off>
            motion-sync <on|off>
            ripple-control <on|off>

            The mouse takes the button map, power and sensor settings whole, so their \\
            other values come from the saved config, or the factory defaults if none.
            """)

    enum Setting: String, ExpressibleByArgument, CaseIterable {
        case button, dpi, sleep, lighting
        case pollingRate = "polling-rate", liftOff = "lift-off", wakeOnMove = "wake-on-move"
        case lightsOffWhileMoving = "lights-off-while-moving", angleSnap = "angle-snap"
        case motionSync = "motion-sync", rippleControl = "ripple-control"
    }

    @Argument(help: "The setting to change.")
    var setting: Setting

    @Argument(help: "Its new value; button takes a number and a function.")
    var values: [String]

    @Option(help: "For dpi: the stage to switch to, counting from 1.")
    var activeStage: Int?

    @Flag(help: "Validate and show what would be sent, without writing to the mouse.")
    var dryRun = false

    @OptionGroup var output: OutputOptions

    func run() throws {
        let store = ConfigStore.standard()
        let current = try store.load()
        let change = try parseChange(current: current)
        let writer = ConfigWriter(label: "\(setting.rawValue) \(values.joined(separator: " "))", dryRun: dryRun, output: output.output, store: store)
        try writer.run(change.patch(over: current))
    }

    private func parseChange(current: E9Config) throws -> SettingChange {
        let value = try single()
        switch setting {
        case .button: return .button(try integer(values[0]), function: values[1])
        case .dpi: return try dpiChange(value, current: current.dpi)
        case .pollingRate: return .pollingRate(try integer(value))
        case .liftOff: return .liftOff(millimetres: try integer(value))
        case .lighting: return .lighting(try lightingName(value))
        case .sleep: return .sleepMinutes(try integer(value))
        case .wakeOnMove: return .wakeOnMove(try toggle(value))
        case .lightsOffWhileMoving: return .lightsOffWhileMoving(try toggle(value))
        case .angleSnap: return .angleSnap(try toggle(value))
        case .motionSync: return .motionSync(try toggle(value))
        case .rippleControl: return .rippleControl(try toggle(value))
        }
    }

    /// The first value, after checking the count; `button` alone takes two.
    private func single() throws -> String {
        let expected = setting == .button ? 2 : 1
        guard values.count == expected else {
            throw ValidationError("\(setting.rawValue) takes \(expected) value\(expected == 1 ? "" : "s"); see `e9ctl set --help`.")
        }
        return values[0]
    }

    /// Keeps the saved active stage when it still fits, else starts on stage 1.
    private func dpiChange(_ value: String, current: DPIConfig?) throws -> SettingChange {
        let stages = try value.split(separator: ",").map { try integer(String($0)) }
        let saved = current?.activeStage ?? 1
        return .dpi(stages: stages, activeStage: activeStage ?? (saved <= stages.count ? saved : 1))
    }

    private func lightingName(_ value: String) throws -> String {
        guard let code = UInt8(value) else { return value }
        guard let mode = LightingMode(rawValue: code) else {
            throw ValidationError("lighting code must be 0–\(LightingMode.allCases.count - 1); see `e9ctl get lighting-modes`.")
        }
        return mode.name
    }

    private func integer(_ text: String) throws -> Int {
        guard let number = Int(text) else { throw ValidationError("'\(text)' is not a number.") }
        return number
    }

    private func toggle(_ text: String) throws -> Bool {
        switch text.lowercased() {
        case "on", "true", "yes", "1": return true
        case "off", "false", "no", "0": return false
        default: throw ValidationError("'\(text)' is not on or off.")
        }
    }
}
