import Foundation

/// One OSC 7501 "Program Status Protocol" report (spec revision 0.4,
/// https://www.superlogical.com/rex/docs/build/program-status).
///
/// Wire form: `ESC ] 7501 ; key=value:key=value ESC \`. Each report replaces the
/// terminal's record whole, so `app` and `title` belong in every report.
public struct ProgramStatusReport: Equatable, Sendable {
    public enum State: String, Sendable {
        case idle, working, done, blocked, error, clear
    }

    public let state: State
    /// 0–100; only meaningful while working or blocked. Absent means indeterminate.
    public let progress: Int?
    public let app: String?
    public let title: String?
    public let message: String?

    /// Decoded-size caps from the spec; a report breaking one is discarded by the terminal.
    static let maxMessageBytes = 2048
    static let maxTitleBytes = 192
    static let maxAppLength = 32
    private static let appCharacters = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.+-")

    public init(state: State, progress: Int? = nil, app: String? = nil, title: String? = nil, message: String? = nil) {
        self.state = state
        self.progress = progress
        self.app = app
        self.title = title
        self.message = message
    }

    public var escapeSequence: String {
        "\u{1B}]7501;" + pairs.map { "\($0)=\($1)" }.joined(separator: ":") + "\u{1B}\\"
    }

    private var pairs: [(String, String)] {
        var pairs = [("state", state.rawValue)]
        if let progress, state == .working || state == .blocked {
            pairs.append(("progress", String(min(max(progress, 0), 100))))
        }
        if let app, Self.isValidApp(app) { pairs.append(("app", app)) }
        if let title { pairs.append(("title", Self.encodeText(title, maxBytes: Self.maxTitleBytes))) }
        if let message { pairs.append(("msg", Self.encodeText(message, maxBytes: Self.maxMessageBytes))) }
        return pairs
    }

    private static func isValidApp(_ app: String) -> Bool {
        (1...maxAppLength).contains(app.count) && app.unicodeScalars.allSatisfy(appCharacters.contains)
    }

    /// Base64 of UTF-8 with control characters (which make terminals drop the
    /// report) turned into spaces, truncated on a character boundary to fit the cap.
    static func encodeText(_ text: String, maxBytes: Int) -> String {
        let cleaned = String(String.UnicodeScalarView(text.unicodeScalars.map { isControl($0) ? " " : $0 }))
        var fitted = ""
        for character in cleaned {
            guard fitted.utf8.count + character.utf8.count <= maxBytes else { break }
            fitted.append(character)
        }
        return Data(fitted.utf8).base64EncodedString()
    }

    /// C0 controls, DEL and C1 controls, which the spec forbids in decoded text.
    private static func isControl(_ scalar: Unicode.Scalar) -> Bool {
        scalar.value < 0x20 || (0x7F...0x9F).contains(scalar.value)
    }
}
