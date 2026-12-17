//
//  DiffRowsView.swift
//  silicon
//
//  The open file while the model reads and writes it, and after: inline red and
//  green rows, the blue scan line, the Keep and Undo bar just above the change,
//  the change map on the right edge and the card for a file read for context.
//

import SwiftUI

/// The pill that sits above the first changed line once the model is done.
struct ChangeBar {
    let count: Int
    let seconds: Double
    let keep: () -> Void
    let undo: () -> Void
}

struct DiffRowsView: View {
    let rows: [DiffRow]
    /// The line the model is on, for the blue scan line. Nil when it isn't working.
    var head: Int?
    /// True while the model writes: the head row gets the blinking caret.
    var writing = false
    var running = false
    /// Line numbers that were just kept: they fade from green over 1.8 seconds.
    var fresh: Set<Int> = []
    var bar: ChangeBar?
    var fontSize: CGFloat = 13
    var lineHeight: CGFloat = 22
    var showChangeMap = true

    private var barIndex: Int? {
        guard bar != nil else { return nil }
        return rows.firstIndex { $0.kind == .added || $0.kind == .removed }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if index == barIndex, let bar {
                            ChangeBarRow(bar: bar)
                        }
                        DiffLine(row: row,
                                 isHead: isHead(row),
                                 caret: writing && isHead(row),
                                 fresh: row.number.map(fresh.contains) ?? false,
                                 fontSize: fontSize, lineHeight: lineHeight)
                            .id(row.id)
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 120)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.automatic)
            .onChange(of: head) { _, line in
                guard running, let line, let row = rows.first(where: { $0.number == line && $0.kind != .removed }) else { return }
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(row.id, anchor: .center) }
            }
        }
        .overlay(alignment: .topTrailing) {
            if showChangeMap {
                ChangeMap(rows: rows, headIndex: running ? rows.firstIndex(where: isHead) : nil)
                    .padding(.top, 10)
                    .padding(.bottom, 120)
                    .padding(.trailing, 10)
            }
        }
    }

    private func isHead(_ row: DiffRow) -> Bool {
        guard let head, running else { return false }
        if writing { return row.kind == .added && row.number == head }
        return row.number == head && row.kind != .removed
    }
}

// MARK: - One line

private struct DiffLine: View {
    let row: DiffRow
    let isHead: Bool
    let caret: Bool
    let fresh: Bool
    let fontSize: CGFloat
    let lineHeight: CGFloat

    @State private var fading = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            Text(row.kind == .removed ? "" : (row.number.map(String.init) ?? ""))
                .foregroundStyle(isHead ? Theme.accent : Theme.secondary)
                .fontWeight(isHead ? .semibold : .regular)
                .frame(width: 46, alignment: .trailing)
            Text(sign)
                .fontWeight(.semibold)
                .foregroundStyle(row.kind == .added ? Theme.addText : Theme.deleteText)
                .frame(width: 26, alignment: .center)
            Text(row.text.isEmpty ? " " : row.text)
                .foregroundStyle(row.kind == .removed ? Theme.deleteStruck : Theme.text)
                .strikethrough(row.kind == .removed, color: Theme.deleteText.opacity(0.55))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if caret {
                BlinkingCaret().padding(.leading, 1)
            }
            Spacer(minLength: 0)
        }
        .font(.system(size: fontSize, design: .monospaced))
        .frame(height: lineHeight)
        .background(background)
        .overlay(alignment: .leading) {
            if isHead { Rectangle().fill(Theme.accent).frame(width: 2) }
        }
        .clipped()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
        .onAppear {
            guard fresh, !reduceMotion else { return }
            fading = true
            withAnimation(.easeOut(duration: 1.8)) { fading = false }
        }
    }

    private var sign: String {
        switch row.kind {
        case .added: "+"
        case .removed: "−"
        default: " "
        }
    }

    private var background: Color {
        if fresh { return fading ? Theme.addFresh : .clear }
        switch row.kind {
        case .added: return Theme.addLine
        case .removed: return Theme.deleteLine
        default: return isHead ? Theme.accent.opacity(0.07) : .clear
        }
    }

    private var accessibilityText: String {
        switch row.kind {
        case .added: "Added: \(row.text)"
        case .removed: "Removed: \(row.text)"
        default: row.text
        }
    }
}

/// The 2 by 17 blue caret, blinking once a second.
struct BlinkingCaret: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let on = reduceMotion || Int(context.date.timeIntervalSinceReferenceDate * 2) % 2 == 0
            RoundedRectangle(cornerRadius: 1)
                .fill(Theme.accent)
                .frame(width: 2, height: 17)
                .opacity(on ? 1 : 0)
        }
    }
}

// MARK: - Keep and Undo bar

private struct ChangeBarRow: View {
    let bar: ChangeBar
    @State private var shown = false

    var body: some View {
        HStack(spacing: 8) {
            SparkleIcon(size: 12)
            Text(bar.count == 1 ? "1 change ready" : "\(bar.count) changes ready")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.text)
            Text("written in \(String(format: "%.1f", bar.seconds)) seconds")
                .foregroundStyle(Theme.tertiary)
            Button("Undo", action: bar.undo)
                .buttonStyle(.pill(.quiet, height: 26, font: .system(size: 12, weight: .medium), horizontal: 12))
            Button("Keep", action: bar.keep)
                .buttonStyle(.pill(.blue, height: 26, font: .system(size: 12, weight: .semibold), horizontal: 14))
        }
        .font(.system(size: 12))
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .frame(height: 34)
        .canvasGlass(0.84, in: Capsule())
        .overlay { HairlineRing(shape: Capsule(), opacity: 0.12) }
        .shadow(color: .black.opacity(0.09), radius: 10, y: 8)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : -6)
        .scaleEffect(shown ? 1 : 0.98)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 30)
        .frame(height: 44)
        .onAppear { withAnimation(.easeOut(duration: 0.3)) { shown = true } }
    }
}

// MARK: - Change map

/// Five points wide on the right edge: green and red ticks where lines changed,
/// a blue one with a soft glow where the model is.
private struct ChangeMap: View {
    let rows: [DiffRow]
    let headIndex: Int?

    var body: some View {
        GeometryReader { proxy in
            let total = Double(max(rows.count, 13))
            let height = proxy.size.height
            let tick = max(height * 0.03, height / total)
            ZStack(alignment: .top) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if row.kind == .added || row.kind == .removed {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(row.kind == .added ? Color(hex: 0x34C759) : Color(hex: 0xFF3B30))
                            .frame(height: tick)
                            .offset(y: Double(index) / total * height)
                    }
                }
                if let headIndex {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Theme.accent)
                        .frame(height: tick)
                        .shadow(color: Theme.accent.opacity(0.18), radius: 2)
                        .offset(y: Double(headIndex) / total * height)
                        .animation(.linear(duration: 0.12), value: headIndex)
                }
            }
            .frame(width: 5, height: height, alignment: .top)
        }
        .frame(width: 5)
        .background(RoundedRectangle(cornerRadius: 3).fill(.black.opacity(0.04)))
        .accessibilityHidden(true)
    }
}

// MARK: - Read for context

/// "ForecastModel.swift  read for context  lines 1–4", the card that shows a file
/// the model is reading without opening it.
struct PeekCard: View {
    let name: String
    let lines: [String]
    let firstLine: Int
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                FileIcon(color: Theme.secondary, size: 14)
                Text(name).fontWeight(.semibold).foregroundStyle(Theme.text)
                Text("read for context").foregroundStyle(Theme.secondary)
                Spacer(minLength: 0)
                Text("lines \(firstLine)–\(firstLine + max(lines.count - 1, 0))").foregroundStyle(Theme.secondary)
            }
            .font(.system(size: 12))
            .padding(.horizontal, 14)
            .padding(.bottom, 8)

            TimelineView(.periodic(from: .now, by: 0.22)) { context in
                let step = Int(context.date.timeIntervalSinceReferenceDate / 0.22) % max(lines.count, 1)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        HStack(spacing: 0) {
                            Text("\(firstLine + index)")
                                .foregroundStyle(Theme.secondary)
                                .frame(width: 34, alignment: .trailing)
                                .padding(.trailing, 12)
                            Text(line.isEmpty ? " " : line)
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 20)
                        .background(index == step ? Theme.accent.opacity(0.09) : .clear)
                        .animation(.easeOut(duration: 0.2), value: step)
                    }
                }
                .font(.system(size: 11.5, design: .monospaced))
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 10)
        .frame(width: 400)
        .canvasGlass(0.86, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { HairlineRing(shape: RoundedRectangle(cornerRadius: 16, style: .continuous), opacity: 0.12) }
        .shadow(color: .black.opacity(0.12), radius: 22, y: 18)
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : -6)
        .onAppear { withAnimation(.easeOut(duration: 0.3)) { shown = true } }
    }
}
