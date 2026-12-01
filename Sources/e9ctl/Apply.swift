import ArgumentParser
import E9Kit
import Foundation

struct Apply: ParsableCommand {
    static let configuration = CommandConfiguration(
        abstract: "Write a JSON config to the mouse's onboard memory.",
        discussion: """
            Only sections present in the config are written, and those sections are \
            then recorded in the saved config. Without -f, the saved config is \
            written whole. See `e9ctl defaults` for the format.
            """)

    @Option(name: .shortAndLong, help: "The JSON config file, or - for stdin. Defaults to the saved config.")
    var filename: String?

    @Flag(help: "Validate and show what would be sent, without writing to the mouse.")
    var dryRun = false

    @OptionGroup var output: OutputOptions

    func run() throws {
        let store = ConfigStore.standard()
        let config = try readConfig(store: store)
        let label = filename.map { $0 == "-" ? "stdin" : URL(fileURLWithPath: $0).lastPathComponent } ?? "saved config"
        try ConfigWriter(label: label, dryRun: dryRun, output: output.output, store: store).run(config)
    }

    private func readConfig(store: ConfigStore) throws -> E9Config {
        guard let filename else {
            guard store.exists else {
                throw ValidationError("No saved config at \(store.url.path) yet. Use `e9ctl set` or `e9ctl apply -f <file>`.")
            }
            return try store.load()
        }
        let data = filename == "-"
            ? FileHandle.standardInput.readDataToEndOfFile()
            : try Data(contentsOf: URL(fileURLWithPath: filename))
        return try JSONDecoder().decode(E9Config.self, from: data)
    }
}
