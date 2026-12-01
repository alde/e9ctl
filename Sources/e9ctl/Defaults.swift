import ArgumentParser
import E9Kit
import Foundation

struct Defaults: ParsableCommand {
    static let configuration = CommandConfiguration(abstract: "Print the vendor's default config, as a starting point to edit.")

    func run() throws {
        try printJSON(E9Config.vendorDefaults)
    }
}
