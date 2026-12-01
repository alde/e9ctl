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
        do {
            return try JSONDecoder().decode(E9Config.self, from: Data(contentsOf: url))
        } catch let error as DecodingError {
            throw ConfigStoreError.unreadable(path: url.path, reason: error)
        }
    }

    func save(_ config: E9Config) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encodeJSON(config).write(to: url, options: .atomic)
    }
}

enum ConfigStoreError: Error, CustomStringConvertible {
    case unreadable(path: String, reason: DecodingError)

    var description: String {
        switch self {
        case let .unreadable(path, reason):
            let detail: String
            switch reason {
            case let .dataCorrupted(context), let .keyNotFound(_, context), let .typeMismatch(_, context), let .valueNotFound(_, context):
                let location = context.codingPath.map(\.stringValue).joined(separator: ".")
                detail = location.isEmpty ? context.debugDescription : "\(location): \(context.debugDescription)"
            @unknown default:
                detail = "\(reason)"
            }
            return "The saved config at \(path) is invalid (\(detail)). Fix or delete it; nothing was written."
        }
    }
}
