//
//  Sidebar.swift
//  silicon
//
//  The folder's files, floating on the left of the window: folders that open
//  and close, the open file in blue, a dot after a file the model changed,
//  and the file actions (+ for a new file, ⋯ and right-click for the rest).
//

import SwiftUI
import AppKit

/// What the sidebar's menus do. FolderWindow owns the files, so it supplies these.
struct FileActions {
    var open: (URL) -> Void
    var newFile: (URL?) -> Void
    var rename: (URL) -> Void
    var commitRename: (URL, String) -> Void
    var cancelRename: () -> Void
    var duplicate: (URL) -> Void
    var showInFinder: (URL) -> Void
    var copyPath: (URL) -> Void
    var ask: (URL) -> Void
    var trash: (URL) -> Void
}

struct Sidebar: View {
    let workspace: Workspace
    let session: EditSession
    let selection: URL?
    let renaming: URL?
    /// Review All is up: changed files show "+a −d" and a state dot.
    let reviewing: Bool
    let actions: FileActions

    @State private var expanded: Set<URL> = []
    @State private var hovered: URL?
    @State private var menuFor: URL?
    @State private var headerHover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            header
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(rows) { row in
                        rowView(row)
                    }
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
        .onAppear {
            // Top-level folders start open, as on the canvas.
            expanded.formUnion(workspace.tree.filter(\.isDirectory).map(\.url))
            revealSelection()
        }
        .onChange(of: selection) { revealSelection() }
        .onChange(of: session.changes.map(\.url)) {
            for change in session.changes { reveal(change.url) }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 0) {
            Text(workspace.name.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(0.22)
                .foregroundStyle(Theme.tertiary)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button { actions.newFile(selection) } label: {
                Text("+")
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.tertiary)
                    .frame(width: 24, height: 22)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(.black.opacity(headerHover ? 0.06 : 0)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { headerHover = $0 }
            .accessibilityLabel("New File")
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
    }

    // MARK: Rows

    private struct Row: Identifiable {
        let node: FileNode
        let depth: Int
        var id: URL { node.url }
    }

    private var rows: [Row] {
        var out: [Row] = []
        func walk(_ nodes: [FileNode], depth: Int) {
            for node in nodes {
                out.append(Row(node: node, depth: depth))
                if node.isDirectory, expanded.contains(node.url) {
                    walk(node.children ?? [], depth: depth + 1)
                }
            }
        }
        walk(workspace.tree, depth: 0)
        return out
    }

    @ViewBuilder
    private func rowView(_ row: Row) -> some View {
        let url = row.node.url
        if renaming == url {
            RenameField(name: row.node.name,
                        commit: { actions.commitRename(url, $0) },
                        cancel: actions.cancelRename)
                .padding(.leading, leading(row))
                .padding(.trailing, 4)
                .frame(height: 28)
        } else {
            let selected = selection == url && !row.node.isDirectory
            let peeked = isPeeked(url)
            HStack(spacing: 7) {
                if row.node.isDirectory {
                    Chevron(open: expanded.contains(url), color: Theme.secondary)
                    FolderIcon(color: Theme.folder)
                } else {
                    FileIcon(color: selected ? .white : (peeked ? Theme.accent : Theme.secondary))
                }
                Text(row.node.name)
                    .font(.system(size: 13))
                    .foregroundStyle(selected ? .white : Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 4)
                trailing(row, selected: selected)
            }
            .padding(.leading, leading(row))
            .padding(.trailing, 4)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill(selected: selected, peeked: peeked)))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onTapGesture { tap(row) }
            .onHover { hovered = $0 ? url : (hovered == url ? nil : hovered) }
            .contextMenu { menuItems(for: row.node) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        }
    }

    /// Folders: 8 + 16 per level. Files line their icon up with the folder icon above.
    private func leading(_ row: Row) -> CGFloat {
        (row.node.isDirectory ? 8 : 25) + CGFloat(row.depth) * 16
    }

    private func fill(selected: Bool, peeked: Bool) -> Color {
        if selected { return Theme.accent }
        if peeked { return Theme.accent.opacity(0.10) }
        return .clear
    }

    @ViewBuilder
    private func trailing(_ row: Row, selected: Bool) -> some View {
        let url = row.node.url
        if row.node.isDirectory {
            EmptyView()
        } else if reviewing, let change = session.changes.first(where: { $0.url == url }) {
            HStack(spacing: 6) {
                Text("+\(change.added)").foregroundStyle(selected ? .white : Theme.addText)
                Text("−\(change.removed)").foregroundStyle(selected ? .white : Theme.deleteText)
                Circle()
                    .fill(stateColor(change.state))
                    .frame(width: 8, height: 8)
                    .overlay { if selected { Circle().strokeBorder(.white, lineWidth: 1.5) } }
            }
            .font(.system(size: 11, design: .monospaced))
            .padding(.trailing, 6)
        } else if selected, session.isRunning {
            PulsingDot().padding(.trailing, 6)
        } else if showsMore(url, selected: selected) {
            MoreButton(open: menuFor == url, selected: selected) { menuItems(for: row.node) }
                .simultaneousGesture(TapGesture().onEnded { menuFor = url })
        } else if session.readFiles.contains(workspace.relativePath(url)), session.isRunning || session.phase == .waiting {
            Text("read")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
                .padding(.trailing, 6)
        } else if let mark = workspace.marks[url] {
            Circle()
                .fill(mark == .pending ? Theme.pending : Theme.kept)
                .frame(width: 7, height: 7)
                .overlay { if selected { Circle().strokeBorder(.white, lineWidth: 1.5) } }
                .padding(.trailing, 6)
        }
    }

    private func showsMore(_ url: URL, selected: Bool) -> Bool {
        guard !session.isRunning else { return false }
        return hovered == url || menuFor == url
    }

    private func stateColor(_ state: FileChange.State) -> Color {
        switch state {
        case .waiting: Theme.pending
        case .kept: Theme.kept
        case .undone: .black.opacity(0.25)
        }
    }

    private func isPeeked(_ url: URL) -> Bool {
        if case let .readingContext(path) = session.phase {
            return workspace.relativePath(url) == path || url.lastPathComponent == (path as NSString).lastPathComponent
        }
        return false
    }

    private func tap(_ row: Row) {
        if row.node.isDirectory {
            withAnimation(.easeOut(duration: 0.18)) {
                if expanded.contains(row.node.url) { expanded.remove(row.node.url) } else { expanded.insert(row.node.url) }
            }
        } else {
            actions.open(row.node.url)
        }
    }

    // MARK: Menu (FileActions canvas)

    @ViewBuilder
    private func menuItems(for node: FileNode) -> some View {
        let url = node.url
        if !node.isDirectory {
            Button("Open") { actions.open(url) }
            Divider()
        }
        Button("New File") { actions.newFile(url) }
            .keyboardShortcut("n")
        Button("Rename…") { actions.rename(url) }
            .keyboardShortcut(.return, modifiers: [])
        Button("Duplicate") { actions.duplicate(url) }
            .keyboardShortcut("d")
        Divider()
        Button("Show in Finder") { actions.showInFinder(url) }
            .keyboardShortcut("r", modifiers: [.command, .option])
        Button("Copy Path") { actions.copyPath(url) }
            .keyboardShortcut("c", modifiers: [.command, .option, .shift])
        if !node.isDirectory {
            Divider()
            Button("Ask About This File…") { actions.ask(url) }
        }
        Divider()
        Button("Move to Trash", role: .destructive) { actions.trash(url) }
            .keyboardShortcut(.delete)
    }

    // MARK: Keeping the open file in view

    private func revealSelection() {
        if let selection { reveal(selection) }
    }

    /// Opens every folder above `url`.
    private func reveal(_ url: URL) {
        var folder = url.deletingLastPathComponent().standardizedFileURL
        let root = workspace.root.standardizedFileURL
        while folder.path.count > root.path.count, folder.path.hasPrefix(root.path) {
            expanded.insert(match(folder))
            folder = folder.deletingLastPathComponent().standardizedFileURL
        }
    }

    /// The tree's own URL for a folder, so Set lookups match.
    private func match(_ folder: URL) -> URL {
        func find(_ nodes: [FileNode]) -> URL? {
            for node in nodes where node.isDirectory {
                if node.url.standardizedFileURL == folder { return node.url }
                if let hit = find(node.children ?? []) { return hit }
            }
            return nil
        }
        return find(workspace.tree) ?? folder
    }
}

// MARK: - Pieces

/// The open file's mark while the model works on it: a white dot that breathes.
private struct PulsingDot: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(.white)
            .frame(width: 7, height: 7)
            .scaleEffect(on ? 1 : 0.55)
            .opacity(on ? 1 : 0.55)
            .onAppear {
                guard !reduceMotion else { on = true; return }
                withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { on = true }
            }
    }
}

/// "⋯" at the end of a row: 22 by 20, the row's actions.
private struct MoreButton<Items: View>: View {
    let open: Bool
    let selected: Bool
    @ViewBuilder let items: () -> Items
    @State private var hover = false

    var body: some View {
        Menu {
            items()
        } label: {
            Text("⋯")
                .font(.system(size: 14))
                .foregroundStyle(selected ? .white : Theme.secondary)
                .frame(width: 22, height: 20)
                .background(RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill((selected ? Color.white : Color.black).opacity(open || hover ? (selected ? 0.18 : 0.06) : 0)))
                .opacity(open || hover ? 1 : 0.55)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { hover = $0 }
        .accessibilityLabel("More")
    }
}

/// Inline rename: white field, 2 pt blue ring, Return to rename, Esc to cancel.
private struct RenameField: View {
    let name: String
    let commit: (String) -> Void
    let cancel: () -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("Name", text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 5)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Theme.accent, lineWidth: 2))
            .focused($focused)
            .onSubmit { commit(text) }
            .onExitCommand(perform: cancel)
            .onAppear { text = name; focused = true }
            .onChange(of: focused) { _, now in
                // Clicking away renames, as Finder does.
                if !now { commit(text) }
            }
    }
}
