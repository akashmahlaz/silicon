//
//  Diff.swift
//  silicon
//
//  Line diff for the inline red and green rows, built on the standard library's
//  `BidirectionalCollection.difference(from:)`.
//

import Foundation

nonisolated struct DiffRow: Identifiable, Equatable, Sendable {
    nonisolated enum Kind: Equatable, Sendable {
        case same
        case removed
        case added
        /// Old lines the model has not reached yet while it is still writing.
        case notYet
    }

    let id: Int
    let kind: Kind
    let text: String
    /// Line number in the file as it will be after Keep. Nil for removed rows.
    let number: Int?
}

nonisolated enum Diff {
    static func lines(_ text: String) -> [String] {
        var lines = text.components(separatedBy: "\n")
        // A trailing newline is not a line of its own.
        if lines.count > 1, lines.last == "" { lines.removeLast() }
        return lines
    }

    /// Rows for the finished change, removals shown above the lines that replace them.
    static func rows(old: String, new: String) -> [DiffRow] {
        let oldLines = lines(old)
        let newLines = lines(new)
        let difference = newLines.difference(from: oldLines)

        var removed = Set<Int>()
        var inserted = Set<Int>()
        for change in difference {
            switch change {
            case let .remove(offset, _, _): removed.insert(offset)
            case let .insert(offset, _, _): inserted.insert(offset)
            }
        }

        var rows: [DiffRow] = []
        var i = 0, j = 0
        while i < oldLines.count || j < newLines.count {
            if i < oldLines.count, removed.contains(i) {
                rows.append(DiffRow(id: rows.count, kind: .removed, text: oldLines[i], number: nil))
                i += 1
            } else if j < newLines.count, inserted.contains(j) {
                rows.append(DiffRow(id: rows.count, kind: .added, text: newLines[j], number: j + 1))
                j += 1
            } else if i < oldLines.count, j < newLines.count {
                rows.append(DiffRow(id: rows.count, kind: .same, text: newLines[j], number: j + 1))
                i += 1
                j += 1
            } else if i < oldLines.count {
                rows.append(DiffRow(id: rows.count, kind: .removed, text: oldLines[i], number: nil))
                i += 1
            } else {
                rows.append(DiffRow(id: rows.count, kind: .added, text: newLines[j], number: j + 1))
                j += 1
            }
        }
        return rows
    }

    /// Rows while the model is still writing: old lines past the point it has reached
    /// are shown plainly instead of as deletions.
    static func liveRows(old: String, partial: String) -> [DiffRow] {
        var rows = rows(old: old, new: partial)
        guard let lastWritten = rows.lastIndex(where: { $0.kind != .removed }) else { return rows }
        var number = rows[..<lastWritten].compactMap(\.number).last ?? 0
        if let n = rows[lastWritten].number { number = n }
        for index in rows.indices where index > lastWritten && rows[index].kind == .removed {
            number += 1
            rows[index] = DiffRow(id: rows[index].id, kind: .notYet, text: rows[index].text, number: number)
        }
        return rows
    }

    /// Number of separate places the file changed, the "2 changes" in the bar.
    static func changeCount(_ rows: [DiffRow]) -> Int {
        var count = 0
        var inChange = false
        for row in rows {
            let changed = row.kind == .added || row.kind == .removed
            if changed && !inChange { count += 1 }
            inChange = changed
        }
        return count
    }
}
