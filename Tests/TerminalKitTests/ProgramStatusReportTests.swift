import Foundation
import Testing
@testable import TerminalKit

struct ProgramStatusReportTests {
    private func payload(_ report: ProgramStatusReport) -> String {
        let sequence = report.escapeSequence
        #expect(sequence.hasPrefix("\u{1B}]7501;"))
        #expect(sequence.hasSuffix("\u{1B}\\"))
        return String(sequence.dropFirst("\u{1B}]7501;".count).dropLast(2))
    }

    private func decode(_ base64: String) -> String {
        String(decoding: Data(base64Encoded: base64) ?? Data(), as: UTF8.self)
    }

    @Test func matchesSpecExample() {
        // From the spec: "Installing updates" for brew.
        let report = ProgramStatusReport(state: .working, app: "brew", message: "Installing updates")
        #expect(payload(report) == "state=working:app=brew:msg=SW5zdGFsbGluZyB1cGRhdGVz")
    }

    @Test func progressOnlyAccompaniesWorkingAndBlocked() {
        #expect(payload(ProgramStatusReport(state: .working, progress: 40)) == "state=working:progress=40")
        #expect(payload(ProgramStatusReport(state: .blocked, progress: 140)) == "state=blocked:progress=100")
        #expect(payload(ProgramStatusReport(state: .done, progress: 40)) == "state=done")
    }

    @Test func titleAndMessageAreBase64() {
        let fields = payload(ProgramStatusReport(state: .done, title: "e9ctl", message: "Applied 3 sections"))
            .split(separator: ":").map(String.init)
        #expect(fields[1] == "title=" + Data("e9ctl".utf8).base64EncodedString())
        #expect(decode(String(fields[2].dropFirst("msg=".count))) == "Applied 3 sections")
    }

    @Test func controlCharactersBecomeSpaces() {
        let encoded = ProgramStatusReport.encodeText("bad\nline\twith\u{1B}escape\u{85}", maxBytes: 100)
        #expect(decode(encoded) == "bad line with escape ")
    }

    @Test func longTextIsTruncatedOnACharacterBoundary() {
        let encoded = ProgramStatusReport.encodeText(String(repeating: "å", count: 200), maxBytes: ProgramStatusReport.maxTitleBytes)
        let decoded = decode(encoded)
        #expect(decoded.utf8.count == 192)
        #expect(decoded == String(repeating: "å", count: 96))
    }

    @Test func invalidAppIsOmitted() {
        #expect(payload(ProgramStatusReport(state: .idle, app: "not valid")) == "state=idle")
    }

    @Test func reporterWritesNothingWhenDisabled() {
        let reporter = ProgramStatusReporter(app: "e9ctl", title: "e9ctl", write: nil)
        reporter.report(.working)  // must not crash or write
    }

    @Test func reporterIncludesAppAndTitleInEveryReport() {
        var written: [String] = []
        let reporter = ProgramStatusReporter(app: "e9ctl", title: "E9") { written.append($0) }
        reporter.report(.working, progress: 50)
        reporter.report(.done)
        #expect(written.allSatisfy { $0.contains("app=e9ctl") && $0.contains("title=RTk=") })
    }
}

struct TableTests {
    @Test func alignsColumnsKubectlStyle() {
        let table = Table(headers: ["name", "code"], rows: [["off", "0"], ["breathing", "4"]])
        #expect(table.render() == """
            NAME        CODE
            off         0
            breathing   4
            """)
    }

    @Test func emptyCellsPrintAsNone() {
        let table = Table(headers: ["a", "b"], rows: [["", "x"]])
        #expect(table.render().split(separator: "\n")[1].split(separator: " ") == ["<none>", "x"])
    }
}
