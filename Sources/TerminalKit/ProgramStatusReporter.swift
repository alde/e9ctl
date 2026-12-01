import Foundation

/// Sends OSC 7501 reports for one program. Every report carries the same `app`
/// and `title`, because each report replaces the terminal's record whole.
public final class ProgramStatusReporter {
    private let app: String
    private let title: String
    /// Nil when reporting is off; reports are then built but never written.
    private let write: ((String) -> Void)?

    public init(app: String, title: String, write: ((String) -> Void)?) {
        self.app = app
        self.title = title
        self.write = write
    }

    /// Reports on stderr, and only when stderr is a terminal, so stdout stays
    /// parseable and pipes, files and CI logs get no escape sequences.
    public static func standardError(app: String, title: String) -> ProgramStatusReporter {
        let toStandardError: (String) -> Void = { FileHandle.standardError.write(Data($0.utf8)) }
        return ProgramStatusReporter(app: app, title: title, write: isatty(STDERR_FILENO) == 1 ? toStandardError : nil)
    }

    public func report(_ state: ProgramStatusReport.State, progress: Int? = nil, message: String? = nil) {
        write?(makeReport(state, progress: progress, message: message).escapeSequence)
    }

    /// The spec asks for `idle` when the user cancels. Installs a SIGINT handler
    /// that writes it to stderr, then exits with the conventional 128 + SIGINT.
    public func reportIdleOnInterrupt() {
        guard write != nil else { return }
        InterruptReport.install(makeReport(.idle, message: "Cancelled").escapeSequence)
    }

    private func makeReport(_ state: ProgramStatusReport.State, progress: Int? = nil, message: String?) -> ProgramStatusReport {
        ProgramStatusReport(state: state, progress: progress, app: app, title: title, message: message)
    }
}

/// Holds the pre-encoded idle report for the signal handler, which may only
/// call async-signal-safe functions such as write(2) and _exit(2).
private enum InterruptReport {
    nonisolated(unsafe) static var bytes: UnsafeMutableBufferPointer<UInt8>?

    static func install(_ report: String) {
        let buffer = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: report.utf8.count)
        _ = buffer.initialize(from: report.utf8)
        bytes = buffer
        signal(SIGINT) { _ in
            if let bytes = InterruptReport.bytes, let base = bytes.baseAddress {
                _ = Darwin.write(STDERR_FILENO, base, bytes.count)
            }
            _exit(128 + SIGINT)
        }
    }
}
