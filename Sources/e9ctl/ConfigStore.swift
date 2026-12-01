import E9Kit
import Foundation

/// The saved config: what e9ctl last wrote to the mouse, section by section.
/// The mouse cannot report its button map or DPI stages back, so this file is
/// the only record of them; `set` and `apply` keep it up to date.
struct ConfigStore {
    let url: URL

    /// `$XDG_CONFIG_HOME/e9ctl/config.json`, falling back to `~/.config`.
    static func standard() -> ConfigStore {
        let environment = ProcessInfo.processInfo.environment
        let base = environment["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".config")
        return ConfigStore(url: base.appendingPathComponent("e9ctl/config.json"))
    }

    var exists: Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    /// The saved config, or an empty one if nothing has been saved yet.
    func load() throws -> E9Config {
        guard exists else { return E9Config() }
        return try JSONDecoder().decode(E9Config.self, from: Data(contentsOf: url))
    }

    /// Records sections that reached the mouse, replacing those sections in the file.
    func record(_ config: E9Config, sections: [PlannedSection.Name]) throws {
        guard !sections.isEmpty else { return }
        let updated = try load().merging(config.restricted(to: Set(sections)))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encodeJSON(updated).write(to: url, options: .atomic)
    }
}
