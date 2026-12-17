//
//  FolderWindow.swift
//  silicon
//
//  The main window, 1280 by 800 on the canvas: the glass sidebar, the title and
//  the toolbar capsule, the open file saved as you type, the prompt docked at the
//  bottom (or in the middle when nothing is open), the model's live rows, Keep and
//  Undo, Review All for changes to several files, ⌘P, ⌘J, toasts and problem cards.
//

import AppKit
import SwiftUI

struct FolderWindow: View {
    let ref: FolderRef
    /// An ask carried over from onboarding, sent once the window is up.
    var initialAsk: String?
    /// A file picked in onboarding's sidebar, opened once the window is up.
    var initialFile: URL?
    /// Back to the open folder screen.
    let closeFolder: () -> Void
    /// Opens a different folder in this window.
    let openFolder: () -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(ProviderStore.self) private var providers
    @Environment(RecentFolders.self) private var recents
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var workspace: Workspace
    @State private var session = EditSession()
    @State private var terminal: Terminal

    @State private var selection: URL?
    @State private var text = ""
    @State private var edited = false
    @State private var saveTask: Task<Void, Never>?
    /// "Kept 2 changes" or "Undid 2 changes", shown before "Saved" until the next edit.
    @State private var note: String?
    @State private var stopped = false

    @State private var prompt = ""
    @FocusState private var promptFocused: Bool

    @State private var renaming: URL?
    @State private var toast: Toast?
    @State private var quickOpen = false
    @State private var terminalOpen = false
    @State private var sidebarShown = true
    @State private var reviewExpanded: URL?

    /// Lines just kept, tinted green for a moment before the editor comes back.
    @State private var fresh: Set<Int> = []
    @State private var freshRows: [DiffRow] = []

    @Namespace private var surface

    init(ref: FolderRef, root: URL, initialAsk: String? = nil, initialFile: URL? = nil,
         closeFolder: @escaping () -> Void, openFolder: @escaping () -> Void) {
        self.ref = ref
        self.initialAsk = initialAsk
        self.initialFile = initialFile
        self.closeFolder = closeFolder
        self.openFolder = openFolder
        _workspace = State(initialValue: Workspace(root: root))
        _terminal = State(initialValue: Terminal(folder: root))
    }

    // MARK: Layout

    private var reviewing: Bool { session.needsReview }
    private var contentLeading: CGFloat { sidebarShown ? 276 : 0 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            content
                .padding(.leading, contentLeading)

            if sidebarShown {
                sidebar
                    .padding(8)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }

            if !reviewing {
                toolbar
                    .padding(.leading, sidebarShown ? 292 : 88)
                    .padding(.trailing, 16)
                    .padding(.top, 14)
            }

            if quickOpen {
                Color.black.opacity(0.0001)
                    .onTapGesture { closeQuickOpen() }
                QuickOpen(workspace: workspace,
                          open: { url in closeQuickOpen(); open(url) },
                          create: { name in closeQuickOpen(); create(named: name) },
                          close: closeQuickOpen)
                    .frame(maxWidth: .infinity)
                    .padding(.leading, contentLeading)
                    .padding(.top, 110)
                    .transition(.scale(scale: 0.98, anchor: .top).combined(with: .opacity))
            }

            if let toast {
                ToastView(toast: toast) { withAnimation(.easeOut(duration: 0.2)) { self.toast = nil } }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.leading, contentLeading)
                    .padding(.bottom, 28)
                    .transition(.offset(y: 8).combined(with: .opacity))
                    .id(toast.id)
            }
        }
        .frame(minWidth: 960, minHeight: 600)
        .background(Theme.window)
        .ignoresSafeArea()
        .focusedSceneValue(\.windowActions, actions)
        .onAppear(perform: appear)
        .onDisappear { flushSave(); session.stop(); terminal.interrupt() }
        .task(id: session.isRunning) {
            // The working capsule's seconds and the scan line follow the clock.
            while session.isRunning, !Task.isCancelled {
                session.tick()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        .onChange(of: session.focus) { _, focus in
            if let focus, focus != selection, !reviewing { open(focus) }
        }
        .onChange(of: workspace.marks) { _, marks in
            // A change kept from Review All or straight away (Settings › Editor) lands on disk:
            // the editor shows the new text unless the user is typing in it.
            if let selection, marks[selection] == .kept, !edited, fresh.isEmpty {
                text = workspace.read(selection)
            }
        }
        .onChange(of: session.problem) { _, problem in
            if problem != nil { withAnimation(Theme.sheet) { terminalOpen = false } }
        }
        .onChange(of: settings.blocked) { workspace.reload() }
    }

    // MARK: Sidebar

    @ViewBuilder
    private var sidebar: some View {
        if reviewing {
            ReviewSidebar(workspace: workspace, session: session, expanded: $reviewExpanded)
        } else {
            Sidebar(workspace: workspace, session: session, selection: selection, renaming: renaming,
                    reviewing: false, actions: fileActions)
        }
    }

    // MARK: Toolbar

    private var toolbar: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(selection?.lastPathComponent ?? workspace.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.2), value: subtitle)
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 16)
            ToolbarCapsule(terminalOpen: terminalOpen, toggleTerminal: toggleTerminal)
        }
        .frame(height: 38)
    }

    private var subtitle: String {
        guard let url = selection else {
            return "\(workspace.name) · \(fileCount) files"
        }
        let crumb = workspace.breadcrumb(url)
        if session.isRunning, session.focus == url {
            return "\(crumb) · \(session.modelName) is \(session.verb.lowercased())"
        }
        if session.inline?.url == url { return "\(crumb) · Change waiting" }
        if stopped { return "\(crumb) · Stopped · nothing changed" }
        let saved = edited ? "Edited" : "Saved"
        if let note { return "\(crumb) · \(note) · \(saved)" }
        return "\(crumb) · \(saved)"
    }

    private var fileCount: Int { workspace.visibleFiles(blocked: settings.blocked).count }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if reviewing {
            ReviewAllView(workspace: workspace, session: session, expanded: $reviewExpanded) { change, newText in
                if change.url == selection { text = newText }
                recents.update(ref, keptOne: true)
            }
        } else if selection == nil, session.phase == .idle {
            emptyState
        } else {
            fileArea
        }
    }

    /// Nothing open: the prompt sits in the middle.
    private var emptyState: some View {
        CenterPrompt(folderName: workspace.name, text: $prompt, focused: $promptFocused, send: send)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var fileArea: some View {
        ZStack(alignment: .bottom) {
            Group {
                if let selection { editorLayer(selection) } else { Color.clear }
            }
            .padding(.top, 64)
            .padding(.bottom, terminalOpen ? 332 : 0)
            .opacity(quickOpen ? 0.45 : 1)
            .animation(.easeOut(duration: 0.2), value: quickOpen)

            // Soft scroll edge under the floating prompt.
            LinearGradient(stops: [.init(color: .white.opacity(0), location: 0),
                                   .init(color: .white, location: 0.7)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: terminalOpen ? 70 : 110)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            peek

            if session.problem != nil {
                Color.white.opacity(0.55)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if let problem = session.problem {
                ProblemCard(problem: problem, resolution: session.resolution,
                            first: { first(problem) }, second: { second(problem) })
                    .padding(.bottom, 92)
                    .transition(.offset(y: 10).combined(with: .opacity))
            }

            bottomSurface
        }
        .animation(.easeOut(duration: 0.28), value: session.problem)
    }

    @ViewBuilder
    private func editorLayer(_ url: URL) -> some View {
        let size = CGFloat(settings.fontSize)
        let height = settings.lineHeight
        if session.isRunning, session.focus == url {
            DiffRowsView(rows: session.liveRows, head: session.currentLine, writing: isWriting, running: true,
                         fontSize: size, lineHeight: height, showChangeMap: settings.showChangeMap)
        } else if let change = session.inline, change.url == url {
            DiffRowsView(rows: change.rows,
                         bar: ChangeBar(count: change.changeCount, seconds: session.seconds,
                                        keep: keepInline, undo: undoInline),
                         fontSize: size, lineHeight: height, showChangeMap: settings.showChangeMap)
        } else if !fresh.isEmpty {
            DiffRowsView(rows: freshRows, fresh: fresh,
                         fontSize: size, lineHeight: height, showChangeMap: settings.showChangeMap)
        } else {
            CodeEditor(text: $text, fontSize: size, lineHeight: height, wrap: settings.wrapLines,
                       fileID: url, onEdit: didEdit)
        }
    }

    private var isWriting: Bool {
        if case .writing = session.phase { return true }
        return false
    }

    /// While the model reads another file to see how it is used: a small card at the top right.
    @ViewBuilder
    private var peek: some View {
        if case let .readingContext(path) = session.phase, let url = workspace.url(forRelativePath: path) {
            let lines = Array(Diff.lines(workspace.read(url)).prefix(8))
            PeekCard(name: url.lastPathComponent, lines: lines, firstLine: 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.top, 72)
                .padding(.trailing, 28)
                .transition(.offset(y: -6).combined(with: .opacity))
                .allowsHitTesting(false)
        }
    }

    /// The prompt, and the terminal it grows into with ⌘J.
    @ViewBuilder
    private var bottomSurface: some View {
        if terminalOpen {
            TerminalPanel(terminal: terminal, folderName: workspace.name, modelName: providers.active.chipName,
                          hide: toggleTerminal, ask: askAboutFailure)
                .frame(maxWidth: .infinity)
                .frame(height: 316)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.terminalFill))
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay { HairlineRing(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), opacity: 0.12) }
                .shadow(color: .black.opacity(0.14), radius: 30, y: 24)
                .shadow(color: .black.opacity(0.05), radius: 4, y: 2)
                .matchedGeometryEffect(id: "surface", in: surface)
                .padding(8)
        } else {
            DockedPrompt(text: $prompt, focused: $promptFocused, placeholder: placeholder, session: session,
                         send: send, stop: stopModel, terminal: toggleTerminal)
                .matchedGeometryEffect(id: "surface", in: surface)
                .padding(.bottom, 22)
        }
    }

    private var placeholder: String {
        if let url = selection, session.inline?.url == url { return "Ask for more, or Keep the change above" }
        return "Ask for a change to \(selection?.lastPathComponent ?? "any file")"
    }

    // MARK: Opening and saving

    private func appear() {
        recents.update(ref, fileCount: fileCount)
        if let initialFile, FileManager.default.fileExists(atPath: initialFile.path) {
            open(initialFile)
        }
        if let initialAsk, !initialAsk.isEmpty {
            prompt = initialAsk
            send()
        } else {
            promptFocused = true
        }
    }

    private func open(_ url: URL) {
        guard url != selection else { return }
        flushSave()
        selection = url
        text = workspace.read(url)
        edited = false
        note = nil
        stopped = false
        fresh = []
    }

    private func didEdit() {
        edited = true
        note = nil
        stopped = false
        saveTask?.cancel()
        saveTask = Task {
            // Saved 0.7 seconds after the last keystroke, as on the canvas.
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            save()
        }
    }

    private func save() {
        guard let selection, edited else { return }
        do {
            try workspace.write(text, to: selection)
            edited = false
        } catch {
            show(Toast(message: "Silicon couldn’t save \(selection.lastPathComponent)"))
        }
    }

    private func flushSave() {
        saveTask?.cancel()
        saveTask = nil
        save()
    }

    // MARK: Asking

    private func send() {
        let ask = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ask.isEmpty, !session.isRunning else { return }
        flushSave()
        note = nil
        stopped = false
        session.start(prompt: ask, open: selection, workspace: workspace, providers: providers, settings: settings)
        prompt = ""
    }

    private func stopModel() {
        guard session.isRunning else { return }
        session.stop()
        stopped = true
        if let selection { text = workspace.read(selection) }
    }

    private func keepInline() {
        guard let change = session.inline else { return }
        let count = change.changeCount
        let added = Set(change.rows.filter { $0.kind == .added }.compactMap(\.number))
        guard let newText = session.keep(change, in: workspace) else { return }
        text = newText
        edited = false
        freshRows = Diff.rows(old: newText, new: newText)
        fresh = added
        note = "Kept \(count) \(count == 1 ? "change" : "changes")"
        recents.update(ref, keptOne: true)
        Task {
            try? await Task.sleep(for: .seconds(1.9))
            withAnimation(.easeOut(duration: reduceMotion ? 0 : 0.6)) { fresh = [] }
        }
    }

    private func undoInline() {
        guard let change = session.inline else { return }
        let count = change.changeCount
        session.undo(change, in: workspace)
        if let selection { text = workspace.read(selection) }
        note = "Undid \(count) \(count == 1 ? "change" : "changes")"
    }

    /// "Ask Apple Intelligence" on a failed terminal command.
    private func askAboutFailure(_ command: String) {
        withAnimation(Theme.sheet) { terminalOpen = false }
        prompt = "Why did “\(command)” fail in the terminal?"
        promptFocused = true
    }

    // MARK: Problem cards

    private func first(_ problem: Problem) {
        switch problem.kind {
        case .notReady:
            session.sendWhenReady(open: selection, workspace: workspace, providers: providers, settings: settings)
            dismissSoon()
        case .notEligible, .notEnabled, .key:
            holdAsk()
            session.dismissProblem()
            SettingsTab.open(.providers, with: openSettings)
        case .offline:
            providers.activeID = providers.apple.id
            resendAfterDone()
        case .quota:
            providers.allowPrivateCloudCompute = false
            providers.activeID = providers.apple.id
            resendAfterDone()
        case .conflict:
            if let selection { text = workspace.read(selection); edited = false }
            resendAfterDone()
        case .other:
            let ask = session.asked
            session.dismissProblem()
            prompt = ask
            send()
        }
    }

    private func second(_ problem: Problem) {
        switch problem.kind {
        case .key:
            providers.activeID = providers.apple.id
            holdAsk()
            session.resolve(.later)
            dismissSoon()
        case .offline:
            let ask = session.asked
            session.dismissProblem()
            prompt = ask
            send()
        case .quota:
            holdAsk()
            session.dismissProblem()
            SettingsTab.open(.providers, with: openSettings)
        case .conflict:
            if let selection { text = workspace.read(selection); edited = false }
            session.resolve(.later)
            dismissSoon()
        case .notReady, .notEligible, .notEnabled, .other:
            holdAsk()
            session.resolve(.later)
            dismissSoon()
        }
    }

    /// The ask that didn't go goes back in the prompt, as the card says.
    private func holdAsk() {
        prompt = session.asked
        promptFocused = true
    }

    private func dismissSoon() {
        Task {
            try? await Task.sleep(for: .seconds(3))
            if session.resolution != .none { session.dismissProblem() }
        }
    }

    /// Shows the card's "done" line for a moment, then sends the ask again.
    private func resendAfterDone() {
        let ask = session.asked
        session.resolve(.done)
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            session.dismissProblem()
            prompt = ask
            send()
        }
    }

    // MARK: Terminal, sidebar, ⌘P

    private func toggleTerminal() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : Theme.sheet) { terminalOpen.toggle() }
        if !terminalOpen { promptFocused = true }
    }

    private func closeQuickOpen() {
        withAnimation(.easeOut(duration: 0.18)) { quickOpen = false }
    }

    private func show(_ toast: Toast) {
        withAnimation(.easeOut(duration: 0.2)) { self.toast = toast }
    }

    // MARK: File actions

    private var fileActions: FileActions {
        FileActions(
            open: { open($0) },
            newFile: newFile(near:),
            rename: { url in withAnimation(.easeOut(duration: 0.15)) { renaming = url } },
            commitRename: commitRename,
            cancelRename: { renaming = nil },
            duplicate: duplicate,
            showInFinder: { NSWorkspace.shared.activateFileViewerSelecting([$0]) },
            copyPath: copyPath,
            ask: askAbout,
            trash: trash
        )
    }

    private func newFile(near url: URL?) {
        do {
            let created = try workspace.newFile(near: url ?? selection)
            open(created)
            renaming = created
        } catch {
            show(Toast(message: "Silicon couldn’t make a new file here"))
        }
    }

    private func create(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let existing = workspace.url(forRelativePath: trimmed) {
            open(existing)
            show(Toast(message: "A file called \(existing.lastPathComponent) is already here"))
            return
        }
        let url = workspace.root.appending(path: trimmed)
        guard url.standardizedFileURL.path.hasPrefix(workspace.root.standardizedFileURL.path) else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try workspace.write("", to: url)
            workspace.reload()
            open(url)
            show(Toast(message: "Created \(url.lastPathComponent)"))
        } catch {
            show(Toast(message: "Silicon couldn’t create \(url.lastPathComponent)"))
        }
    }

    private func commitRename(_ url: URL, _ name: String) {
        // The field commits on Return and again when it loses focus: act once.
        guard renaming == url else { return }
        renaming = nil
        let oldName = url.lastPathComponent
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != oldName else { return }
        let target = url.deletingLastPathComponent().appending(path: trimmed)
        if FileManager.default.fileExists(atPath: target.path) {
            show(Toast(message: "A file called \(trimmed) is already here"))
            return
        }
        do {
            flushSave()
            let renamed = try workspace.rename(url, to: trimmed)
            if selection == url { selection = renamed }
            show(Toast(message: "Renamed \(oldName) to \(trimmed)", undo: {
                if let back = try? workspace.rename(renamed, to: oldName), selection == renamed { selection = back }
            }))
        } catch {
            show(Toast(message: "Silicon couldn’t rename \(oldName)"))
        }
    }

    private func duplicate(_ url: URL) {
        do {
            let copy = try workspace.duplicate(url)
            show(Toast(message: "Duplicated \(url.lastPathComponent)"))
            _ = copy
        } catch {
            show(Toast(message: "Silicon couldn’t duplicate \(url.lastPathComponent)"))
        }
    }

    private func copyPath(_ url: URL) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(url.path, forType: .string)
        show(Toast(message: "Copied the path of \(url.lastPathComponent)"))
    }

    private func askAbout(_ url: URL) {
        open(url)
        withAnimation(Theme.sheet) { terminalOpen = false }
        promptFocused = true
        show(Toast(message: "Ask is ready with \(url.lastPathComponent) attached"))
    }

    private func trash(_ url: URL) {
        let name = url.lastPathComponent
        let wasOpen = selection == url
        // Keep the text, so Undo can put the file back as it was.
        let contents = wasOpen ? text : workspace.read(url)
        if wasOpen { saveTask?.cancel(); edited = false; selection = nil; text = "" }
        Task {
            do {
                try await workspace.trash(url)
                show(Toast(message: "Moved \(name) to the Trash", undo: {
                    try? workspace.write(contents, to: url)
                    workspace.reload()
                    if wasOpen { open(url) }
                }))
            } catch {
                show(Toast(message: "Silicon couldn’t move \(name) to the Trash"))
            }
        }
    }

    // MARK: Menu bar

    private var actions: WindowActions {
        var actions = WindowActions()
        actions.hasFile = selection != nil
        actions.hasChange = session.inline != nil || (reviewing && reviewExpanded != nil && !session.waiting.isEmpty)
        actions.hasChanges = !session.waiting.isEmpty
        actions.isRunning = session.isRunning
        actions.sidebarShown = sidebarShown
        actions.terminalShown = terminalOpen

        actions.newFile = { newFile(near: selection) }
        actions.openFolder = { flushSave(); openFolder() }
        actions.goToFile = { withAnimation(.easeOut(duration: 0.18)) { quickOpen = true } }
        actions.renameFile = { if let selection { renaming = selection; sidebarShown = true } }
        actions.trashFile = { if let selection { trash(selection) } }
        actions.closeFile = {
            flushSave()
            if selection != nil { selection = nil; text = "" } else { closeFolder() }
        }
        actions.save = { flushSave() }
        actions.ask = {
            withAnimation(Theme.sheet) { terminalOpen = false }
            promptFocused = true
        }
        actions.keep = {
            if session.inline != nil { keepInline(); return }
            if reviewing, let url = reviewExpanded, let change = session.changes.first(where: { $0.url == url }),
               let newText = session.keep(change, in: workspace) {
                if url == selection { text = newText }
                reviewExpanded = session.waiting.first?.url
            }
        }
        actions.undo = {
            if session.inline != nil { undoInline(); return }
            if reviewing, let url = reviewExpanded, let change = session.changes.first(where: { $0.url == url }) {
                session.undo(change, in: workspace)
                reviewExpanded = session.waiting.first?.url
            }
        }
        actions.keepAll = {
            session.keepAll(in: workspace)
            recents.update(ref, keptOne: true)
            if let selection { text = workspace.read(selection) }
        }
        actions.undoAll = { session.undoAll(in: workspace) }
        actions.nextChange = { stepChange(1) }
        actions.previousChange = { stepChange(-1) }
        actions.stop = stopModel
        actions.toggleSidebar = { withAnimation(.easeOut(duration: 0.25)) { sidebarShown.toggle() } }
        actions.toggleTerminal = toggleTerminal
        return actions
    }

    /// ⌥⌘↓ and ⌥⌘↑ move between the files in Review All.
    private func stepChange(_ by: Int) {
        let urls = session.changes.map(\.url)
        guard !urls.isEmpty else { return }
        let at = reviewExpanded.flatMap { urls.firstIndex(of: $0) } ?? -1
        let next = min(max(at + by, 0), urls.count - 1)
        withAnimation(.easeOut(duration: 0.15)) { reviewExpanded = urls[next] }
    }
}
