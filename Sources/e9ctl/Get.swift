import ArgumentParser
import E9Kit
import Foundation
import TerminalKit

struct Get: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Display a resource: the mouse's status, or the names the config accepts.",
        discussion: """
            status          what the mouse reports (reads the mouse)
            buttons         button numbers and their factory functions
            keys            key names for key:<chord> and macro steps
            functions       button functions
            lighting-modes  lighting mode names
            """)

    enum Resource: String, ExpressibleByArgument, CaseIterable {
        case status, buttons, keys, functions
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
