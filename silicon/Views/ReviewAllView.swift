//
//  ReviewAllView.swift
//  silicon
//
//  When one ask changes several files: what was asked, a card for each file
//  with Keep and Undo, and the bar at the bottom to keep or undo them all.
//

import SwiftUI

struct ReviewAllView: View {
    let workspace: Workspace
    let session: EditSession
    /// The file whose card is open. Shared with the review sidebar.
    @Binding var expanded: URL?
    /// Called with the new text when the open file is kept, so the editor shows it.
    let kept: (FileChange, String) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.top, 16)
                    .frame(height: 44 + 16, alignment: .bottom)
                ScrollView(.vertical) {
                    VStack(spacing: 8) {
                        ForEach(session.changes) { change in
                            card(change)
                        }
                    }
                    .padding(.bottom, 2)
                }
                .scrollIndicators(.automatic)
                .padding(.top, 14)
                .padding(.bottom, 104)
            }
            .padding(.leading, 16)
            .padding(.trailing, 24)

            VStack {
                Spacer()
                bar.padding(.bottom, 22)
            }
        }
        .onAppear { if expanded == nil { expanded = session.waiting.first?.url } }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(LinearGradient(colors: Theme.intelligence, startPoint: .topLeading, endPoint: .bottomTrailing))
                SparkleIcon(size: 15, color: .white)
            }
            .frame(width: 28, height: 28)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 1) {
                Text("“\(session.asked)”")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text("\(session.modelName) changed \(session.changes.count) files · \(summary)")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 44)
    }

    private var summary: String {
        let added = session.changes.reduce(0) { $0 + $1.added }
        let removed = session.changes.reduce(0) { $0 + $1.removed }
        return "+\(added) −\(removed) lines"
    }

    // MARK: File card

    private func card(_ change: FileChange) -> some View {
        let open = expanded == change.url
        return VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { expanded = open ? nil : change.url }
                } label: {
                    HStack(spacing: 10) {
                        Chevron(open: open, color: Theme.secondary)
                        Text(change.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        if change.isNew {
                            Text("New file")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.addText)
                                .padding(.horizontal, 7)
                                .frame(height: 18)
                                .background(Capsule().fill(Theme.addLine))
                        }
                        HStack(spacing: 4) {
                            Text("+\(change.added)").foregroundStyle(Theme.addText)
                            if change.removed > 0 { Text("−\(change.removed)").foregroundStyle(Theme.deleteText) }
                        }
                        .font(.system(size: 11.5, design: .monospaced))
                        Text(change.reason)
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 34)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(open ? "Expanded" : "Collapsed")

                switch change.state {
                case .waiting:
                    Button("Undo") { decide(change, keep: false) }
                        .buttonStyle(.pill(.quiet, height: 28, font: .system(size: 12.5), horizontal: 12))
                    Button("Keep") { decide(change, keep: true) }
                        .buttonStyle(.pill(.quiet, height: 28, font: .system(size: 12.5, weight: .semibold), horizontal: 12))
                case .kept, .undone:
                    let wasKept = change.state == .kept
                    Text(wasKept ? "Kept" : "Undone")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(wasKept ? Theme.addText : Theme.tertiary)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(wasKept ? Theme.addLine : .black.opacity(0.06)))
                    Button("Change") {
                        session.reopen(change, in: workspace)
                        withAnimation(.easeOut(duration: 0.15)) { expanded = change.url }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.link)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, 10)
            .frame(height: 46)

            if open {
                ReviewDiff(rows: change.rows)
                    .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.08)).frame(height: 0.5) }
                    .transition(.opacity)
            }
        }
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { HairlineRing(shape: RoundedRectangle(cornerRadius: 16, style: .continuous), opacity: 0.12) }
    }

    private func decide(_ change: FileChange, keep: Bool) {
        if keep {
            if let text = session.keep(change, in: workspace) { kept(change, text) }
        } else {
            session.undo(change, in: workspace)
        }
        // The next file still waiting opens by itself.
        withAnimation(.easeOut(duration: 0.15)) { expanded = session.waiting.first?.url }
    }

    // MARK: Review bar

    private var bar: some View {
        let total = session.changes.count
        let left = session.waiting.count
        let keptCount = session.kept.count
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(left == 0 ? "\(keptCount) of \(total) files kept" : "\(left) of \(total) files waiting for you")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(left == 0 ? "Undo still goes back through every change."
                               : "Keep or undo each file, or all at once. ⌥⌘↓ moves to the next.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if left > 0 {
                Button {
                    session.undoAll(in: workspace)
                    expanded = nil
                } label: {
                    HStack(spacing: 8) {
                        Text("Undo All")
                        Text("⌥⇧⌘Z").font(.system(size: 12)).foregroundStyle(Theme.secondary)
                    }
                }
                .buttonStyle(.pill(.quiet, height: 36, font: .system(size: 13), horizontal: 16))

                Button {
                    for change in session.waiting {
                        if let text = session.keep(change, in: workspace) { kept(change, text) }
                    }
                    expanded = nil
                } label: {
                    HStack(spacing: 8) {
                        Text("Keep All")
                        Text("⇧⌘↩").font(.system(size: 12, weight: .regular)).opacity(0.8)
                    }
                }
                .buttonStyle(.pill(.blue, height: 36, font: .system(size: 13, weight: .semibold), horizontal: 18))
            } else {
                Button("Review Again") {
                    session.reviewAgain(in: workspace)
                    expanded = session.changes.first?.url
                }
                .buttonStyle(.pill(.quiet, height: 36, font: .system(size: 13), horizontal: 16))
            }
        }
        .padding(.leading, 20)
        .padding(.trailing, 10)
        .frame(width: 680, height: 60)
        .canvasGlass(0.86, in: Capsule())
        .overlay { HairlineRing(shape: Capsule(), opacity: 0.12) }
        .shadow(color: .black.opacity(0.12), radius: 18, y: 14)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Review all changes")
    }
}

// MARK: - The open card's lines

/// The changed lines with three lines of context around each change, mono 12.5 on 22.
private struct ReviewDiff: View {
    let rows: [DiffRow]

    private var shown: [[DiffRow]] {
        let changed = rows.indices.filter { rows[$0].kind == .added || rows[$0].kind == .removed }
        guard !changed.isEmpty else { return [rows] }
        var keep = Set<Int>()
        for i in changed { for j in max(0, i - 3)...min(rows.count - 1, i + 3) { keep.insert(j) } }
        var hunks: [[DiffRow]] = []
        var current: [DiffRow] = []
        var last = -2
        for i in keep.sorted() {
            if i != last + 1, !current.isEmpty { hunks.append(current); current = [] }
            current.append(rows[i])
            last = i
        }
        if !current.isEmpty { hunks.append(current) }
        return hunks
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.offset) { index, hunk in
                if index > 0 {
                    Rectangle().fill(.black.opacity(0.06)).frame(height: 0.5).padding(.vertical, 5)
                }
                ForEach(hunk) { row in line(row) }
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private func line(_ row: DiffRow) -> some View {
        let ink: Color = switch row.kind {
        case .added: Theme.addText
        case .removed: Theme.deleteText
        default: Theme.text
        }
        return HStack(spacing: 0) {
            Text(row.number.map(String.init) ?? "")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(Color(hex: 0xA1A1A6))
                .frame(width: 34, alignment: .trailing)
                .padding(.trailing, 10)
            Text(row.kind == .added ? "+" : row.kind == .removed ? "−" : "")
                .foregroundStyle(ink)
                .frame(width: 16, alignment: .leading)
            Text(row.text.isEmpty ? " " : row.text)
                .foregroundStyle(ink)
                .strikethrough(row.kind == .removed, color: Theme.deleteText.opacity(0.45))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
        }
        .font(.system(size: 12.5, design: .monospaced))
        .frame(height: 22)
        .background(row.kind == .added ? Theme.addLine : row.kind == .removed ? Theme.deleteLine : .clear)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(row.kind == .added ? "Added: \(row.text)" : row.kind == .removed ? "Removed: \(row.text)" : row.text)
    }
}

// MARK: - Sidebar while reviewing

/// The flat file list Review All shows on the left: "+a −d" and a state dot after each changed file.
struct ReviewSidebar: View {
    let workspace: Workspace
    let session: EditSession
    @Binding var expanded: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(workspace.name.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.22)
                .foregroundStyle(Theme.tertiary)
                .padding(.horizontal, 8)
                .frame(height: 28)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(files, id: \.url) { node in row(node) }
                }
            }
            .scrollIndicators(.never)
        }
        .foregroundStyle(Theme.text)
        .padding(EdgeInsets(top: 52, leading: 10, bottom: 12, trailing: 10))
        .frame(width: 260, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .glassEffect(.regular.tint(Theme.sidebar), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 0.5)
        .shadow(color: .black.opacity(0.06), radius: 12, y: 8)
    }

    /// Every file, plus new files the model wrote that aren't on disk yet.
    private var files: [FileNode] {
        var nodes = workspace.allFiles
        for change in session.changes where !nodes.contains(where: { $0.url == change.url }) {
            nodes.append(FileNode(url: change.url, isDirectory: false, children: nil))
        }
        return nodes
    }

    private func row(_ node: FileNode) -> some View {
        let change = session.changes.first { $0.url == node.url }
        let current = change != nil && expanded == node.url
        return HStack(spacing: 7) {
            ListFileIcon()
            Text(node.name)
                .font(.system(size: 13, weight: current ? .medium : .regular))
                .foregroundStyle(change?.state == .undone ? Theme.secondary : Theme.text)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            if let change {
                HStack(spacing: 4) {
                    Text("+\(change.added)").foregroundStyle(Theme.addText)
                    if change.removed > 0 { Text("−\(change.removed)").foregroundStyle(Theme.deleteText) }
                }
                .font(.system(size: 11, design: .monospaced))
                .padding(.trailing, 6)
                Circle()
                    .fill(dot(change.state))
                    .frame(width: 8, height: 8)
                    .padding(.trailing, 6)
                    .accessibilityLabel(change.state == .kept ? "kept" : change.state == .undone ? "undone" : "waiting for review")
            }
        }
        .padding(.leading, 10)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.black.opacity(current ? 0.07 : 0)))
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .onTapGesture {
            if change != nil { withAnimation(.easeOut(duration: 0.15)) { expanded = node.url } }
        }
    }

    private func dot(_ state: FileChange.State) -> Color {
        switch state {
        case .waiting: Color(hex: 0xFF9500)
        case .kept: Theme.kept
        case .undone: Color(hex: 0xC7C7CC)
        }
    }
}
