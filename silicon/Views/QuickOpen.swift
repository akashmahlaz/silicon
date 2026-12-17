//
//  QuickOpen.swift
//  silicon
//
//  ⌘P, Go to File: type a few letters of a name, arrows to move, Return to open.
//  Letters match in order anywhere in the name ("fcv" finds ForecastView.swift).
//

import SwiftUI

struct QuickOpen: View {
    let workspace: Workspace
    let open: (URL) -> Void
    let create: (String) -> Void
    let close: () -> Void

    @State private var query = ""
    @State private var index = 0
    @FocusState private var focused: Bool

    private struct Match: Identifiable {
        let node: FileNode
        let hits: [Int]
        var id: URL { node.url }
    }

    /// The canvas's scoring: every typed letter, in order, somewhere in the name.
    private var matches: [Match] {
        let q = Array(query.lowercased())
        var out: [Match] = []
        for node in workspace.allFiles {
            if q.isEmpty { out.append(Match(node: node, hits: [])); continue }
            let name = Array(node.name.lowercased())
            var hits: [Int] = []
            var j = 0
            for (i, ch) in name.enumerated() where j < q.count && ch == q[j] {
                hits.append(i)
                j += 1
            }
            if j == q.count { out.append(Match(node: node, hits: hits)) }
        }
        return Array(out.prefix(6))
    }

    var body: some View {
        let found = matches
        let selected = min(index, max(found.count - 1, 0))

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Magnifier()
                TextField("File name", text: $query, prompt: Text("Go to file").foregroundStyle(Theme.secondary))
                    .textFieldStyle(.plain)
                    .font(.system(size: 19))
                    .foregroundStyle(Theme.text)
                    .focused($focused)
                    .onChange(of: query) { index = 0 }
                    .onSubmit {
                        if found.indices.contains(selected) { open(found[selected].node.url) }
                    }
                    .onKeyPress(.downArrow) {
                        index = min(found.count - 1, selected + 1)
                        return .handled
                    }
                    .onKeyPress(.upArrow) {
                        index = max(0, selected - 1)
                        return .handled
                    }
                Text("esc")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
            }
            .padding(.horizontal, 20)
            .frame(height: 56)

            VStack(spacing: 0) {
                ForEach(Array(found.enumerated()), id: \.element.id) { i, match in
                    row(match, on: i == selected)
                        .onHover { if $0 { index = i } }
                        .onTapGesture { open(match.node.url) }
                }
                if !query.isEmpty, found.isEmpty {
                    HStack(spacing: 12) {
                        Text("No file is called “\(query)”.")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Create \(query)") { create(query) }
                            .buttonStyle(.pill(.blue, height: 28, font: .system(size: 12.5, weight: .semibold), horizontal: 12))
                    }
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.tertiary)
                    .padding(.horizontal, 12)
                    .frame(height: 44)
                }
            }
            .padding(6)
            .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.10)).frame(height: 0.5) }
        }
        .frame(width: 620)
        .canvasGlass(0.88, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay { HairlineRing(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), opacity: 0.12) }
        .shadow(color: .black.opacity(0.18), radius: 30, y: 24)
        .onAppear { focused = true }
        .onExitCommand(perform: close)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel("Go to File")
    }

    private func row(_ match: Match, on: Bool) -> some View {
        HStack(spacing: 10) {
            ListFileIcon(stroke: on ? .white : Color(hex: 0xA1A1A6))
            Text(highlighted(match, on: on))
                .font(.system(size: 14))
                .foregroundStyle(on ? .white : Theme.text)
                .lineLimit(1)
            Text(folderPath(match.node.url))
                .font(.system(size: 12))
                .foregroundStyle(on ? .white.opacity(0.85) : Theme.secondary)
                .lineLimit(1)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(on ? "↩ open" : "")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.85))
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? Theme.accent : .clear))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// Matched letters bold, and dark blue when the row isn't selected.
    private func highlighted(_ match: Match, on: Bool) -> AttributedString {
        var out = AttributedString()
        for (i, ch) in match.node.name.enumerated() {
            var piece = AttributedString(String(ch))
            if match.hits.contains(i) {
                piece[AttributeScopes.SwiftUIAttributes.FontAttribute.self] = .system(size: 14, weight: .bold)
                if !on { piece[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = Theme.linkPressed }
            }
            out += piece
        }
        return out
    }

    /// "weather-app/Sources", the folder the file sits in.
    private func folderPath(_ url: URL) -> String {
        let rel = workspace.relativePath(url.deletingLastPathComponent())
        let folder = url.deletingLastPathComponent().standardizedFileURL == workspace.root.standardizedFileURL ? "" : rel
        return folder.isEmpty ? workspace.name : "\(workspace.name)/\(folder)"
    }
}

/// The 18 pt magnifier the canvas draws in the Go to File field.
private struct Magnifier: View {
    var body: some View {
        Canvas { context, size in
            let s = size.width / 15
            var circle = Path()
            circle.addEllipse(in: CGRect(x: (6.3 - 4.6) * s, y: (6.3 - 4.6) * s, width: 9.2 * s, height: 9.2 * s))
            var handle = Path()
            handle.move(to: CGPoint(x: 9.8 * s, y: 9.8 * s))
            handle.addLine(to: CGPoint(x: 13.5 * s, y: 13.5 * s))
            let style = StrokeStyle(lineWidth: 1.5 * s, lineCap: .round)
            context.stroke(circle, with: .color(Theme.tertiary), style: style)
            context.stroke(handle, with: .color(Theme.tertiary), style: style)
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}

/// The palette's and Review All's file glyph: white page, grey outline (white on the selected row).
struct ListFileIcon: View {
    var stroke: Color = Color(hex: 0xA1A1A6)
    var body: some View {
        let page = CanvasShape(viewBox: 14) { p in
            p.move(to: CGPoint(x: 2, y: 1.5))
            p.addLine(to: CGPoint(x: 8.5, y: 1.5))
            p.addLine(to: CGPoint(x: 12, y: 5))
            p.addLine(to: CGPoint(x: 12, y: 14.5))
            p.addLine(to: CGPoint(x: 2, y: 14.5))
            p.closeSubpath()
        }
        ZStack {
            page.fill(.white)
            page.stroke(stroke, lineWidth: 1)
        }
        .frame(width: 14, height: 16)
        .accessibilityHidden(true)
    }
}
