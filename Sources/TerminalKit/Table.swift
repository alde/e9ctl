import Foundation

/// A kubectl-style table: upper-case headers, left-aligned columns separated by
/// at least three spaces, no borders. Empty cells print as `<none>`, as kubectl does,
/// so every row splits into the same number of whitespace-separated fields.
public struct Table: Equatable, Sendable {
    static let columnGap = 3
    static let emptyCell = "<none>"

    public let headers: [String]
    public let rows: [[String]]

    public init(headers: [String], rows: [[String]]) {
        precondition(rows.allSatisfy { $0.count == headers.count }, "every row needs one cell per header")
        self.headers = headers.map { $0.uppercased() }
        self.rows = rows.map { $0.map { $0.isEmpty ? Self.emptyCell : $0 } }
    }

    public func render() -> String {
        let lines = [headers] + rows
        let widths = headers.indices.map { column in lines.map { $0[column].count }.max() ?? 0 }
        return lines.map { cells in
            cells.enumerated().map { column, cell in
                column == cells.count - 1 ? cell : cell.padding(toLength: widths[column] + Self.columnGap, withPad: " ", startingAt: 0)
            }.joined()
        }.joined(separator: "\n")
    }
}
