import ArgumentParser
import E9Kit
import Foundation
import TerminalKit

struct Get: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Display a resource: the mouse's status, or the names the config accepts.",
        discussion: """
            status          what the mouse reports (reads the mouse)
            config          the saved config: what e9ctl last wrote to the mouse
            buttons         button numbers and their factory functions
            keys            key names for key:<chord> and macro steps
            functions       button functions
            lighting-modes  lighting mode names
            """)

    enum Resource: String, ExpressibleByArgument, CaseIterable {
        case status, config, buttons, keys, functions
        case lightingModes = "lighting-modes"
    }

    @Argument(help: "One of: \(Resource.allCases.map(\.rawValue).joined(separator: ", ")).")
    var resource: Resource

    @OptionGroup var output: OutputOptions

    func run() throws {
        try output.print(try listing())
    }

    private func listing() throws -> Listing {
        switch resource {
        case .status: return try StatusListing.read()
        case .config: return try ConfigListing.read(from: .standard())
        case .buttons: return ButtonsListing.make()
        case .keys: return KeysListing.make()
        case .functions: return FunctionsListing.make()
        case .lightingModes: return LightingModesListing.make()
        }
    }
}

enum StatusListing {
    struct Row: Encodable {
        let connection: String
        let dpiStage: Int
        let pollingRate: Int?
        let maxPollingRate: Int
        let lighting: String
        /// Nil when wired: the mouse reports a meaningless value then.
        let batteryPercent: Int?
        let sensor: String?
        let sensorType: Int
    }

    static func read() throws -> Listing {
        let transport = try IOKitTransport()
        let row = Row(status: try E9Device(transport: transport).status(), wireless: transport.isWireless)
        let table = Table(
            headers: ["connection", "dpi-stage", "polling-rate", "max-polling-rate", "lighting", "battery", "sensor"],
            rows: [[
                row.connection, String(row.dpiStage), row.pollingRate.map { "\($0)Hz" } ?? "",
                "\(row.maxPollingRate)Hz", row.lighting, row.batteryPercent.map { "\($0)%" } ?? "", row.sensor ?? "",
            ]])
        return Listing(table: table, json: row)
    }
}

extension StatusListing.Row {
    init(status: DeviceStatus, wireless: Bool) {
        self.init(
            connection: wireless ? "2.4g" : "usb",
            dpiStage: Int(status.dpiLevel) + 1,
            pollingRate: status.pollingRate?.rawValue,
            maxPollingRate: status.maxPollingRate,
            lighting: LightingMode(rawValue: status.lightingMode)?.name ?? "unknown-\(status.lightingMode)",
            batteryPercent: wireless ? Int(status.batteryLevel) : nil,
            sensor: Sensor(type: status.sensorType).name,
            sensorType: Int(status.sensorType))
    }
}

enum ButtonsListing {
    struct Row: Encodable {
        let button: Int
        let factoryDefault: String
        let notes: String?
    }

    static func make() -> Listing {
        let rows = ButtonLayout.buttonNumbers.map {
            Row(button: $0, factoryDefault: ButtonLayout.defaults[$0]?.configText ?? "", notes: ButtonLayout.notes[$0])
        }
        let table = Table(headers: ["button", "default", "notes"],
                          rows: rows.map { [String($0.button), $0.factoryDefault, $0.notes ?? ""] })
        return Listing(table: table, json: ItemList(items: rows))
    }
}

enum KeysListing {
    struct Row: Encodable {
        let name: String
        let usage: Int
    }

    static func make() -> Listing {
        let rows = KeyUsage.all.map { Row(name: $0.name, usage: Int($0.usage)) }
        let table = Table(headers: ["name", "usage"], rows: rows.map { [$0.name, String(format: "0x%02x", $0.usage)] })
        return Listing(table: table, json: ItemList(items: rows))
    }
}

enum FunctionsListing {
    struct Row: Encodable {
        let name: String
        let description: String
    }

    static func make() -> Listing {
        let rows = ButtonFunction.catalogue.map { Row(name: $0.name, description: $0.description) }
        let table = Table(headers: ["name", "description"], rows: rows.map { [$0.name, $0.description] })
        return Listing(table: table, json: ItemList(items: rows))
    }
}

enum LightingModesListing {
    struct Row: Encodable {
        let name: String
        let code: Int
    }

    static func make() -> Listing {
        let rows = LightingMode.allCases.map { Row(name: $0.name, code: Int($0.rawValue)) }
        let table = Table(headers: ["name", "code"], rows: rows.map { [$0.name, String($0.code)] })
        return Listing(table: table, json: ItemList(items: rows))
    }
}

enum ConfigListing {
    /// One row per stored value, keyed by a dotted path; `-o json` gives the config file itself.
    static func read(from store: ConfigStore) throws -> Listing {
        let config = try store.load()
        let table = Table(headers: ["setting", "value"], rows: rows(for: config).map { [$0.0, $0.1] })
        return Listing(table: table, json: config)
    }

    static func rows(for config: E9Config) -> [(String, String)] {
        var rows = (config.buttons ?? [:]).sorted { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }.map { ("button.\($0.key)", $0.value) }
        rows += (config.macros ?? [:]).sorted { $0.key < $1.key }.map { name, macro in
            ("macro.\(name)", "\(macro.mode.rawValue)\(macro.mode == .repeat ? "(\(macro.count ?? 1))" : "") \(macro.steps.joined(separator: " "))")
        }
        if let dpi = config.dpi {
            rows += [("dpi.stages", dpi.stages.map(String.init).joined(separator: ",")), ("dpi.active-stage", String(dpi.activeStage))]
        }
        rows += [
            ("polling-rate", config.pollingRate.map(String.init)), ("lift-off", config.liftOffMillimetres.map(String.init)),
            ("lighting", config.lighting), ("power.sleep-minutes", config.power.map { String($0.sleepMinutes) }),
            ("power.wake-on-move", config.power.map { onOff($0.wakeOnMove) }),
            ("power.lights-off-while-moving", config.power.map { onOff($0.lightsOffWhileMoving) }),
            ("sensor.angle-snap", config.sensor.map { onOff($0.angleSnap) }),
            ("sensor.motion-sync", config.sensor.map { onOff($0.motionSync) }),
            ("sensor.ripple-control", config.sensor.map { onOff($0.rippleControl) }),
        ].compactMap { key, value in value.map { (key, $0) } }
        return rows
    }

    private static func onOff(_ enabled: Bool) -> String {
        enabled ? "on" : "off"
    }
}
