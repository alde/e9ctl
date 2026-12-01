import ArgumentParser
import Foundation
import TerminalKit

enum OutputFormat: String, ExpressibleByArgument, CaseIterable {
    case table, json
}

struct OutputOptions: ParsableArguments {
    @Option(name: [.customShort("o"), .long], help: "Output format: table or json.")
    var output: OutputFormat = .table

    func print(_ listing: Listing) throws {
        switch output {
        case .table: Swift.print(listing.table.render())
        case .json: try printJSON(listing.json)
        }
    }
}

/// Something a command can print either as a kubectl-style table or as JSON.
struct Listing {
    let table: Table
    let json: any Encodable
}

/// kubectl wraps lists in an object with an `items` array; so do we.
struct ItemList<Item: Encodable>: Encodable {
    let items: [Item]
}

func printJSON(_ value: any Encodable) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    print(String(decoding: try encoder.encode(value), as: UTF8.self))
}

func hex(_ bytes: [UInt8]) -> String {
    bytes.map { String(format: "%02x", $0) }.joined()
}
