//
//  EditSession.swift
//  silicon
//
//  One ask to the model. It reads the open file, may read others, and writes
//  each file it changes in full. The difference lands as red and green rows:
//  in the editor when one file changed, or in Review All when several did.
//
//  The model answers in blocks, so several files can come back from one ask:
//
//      <<<FILE Sources/WeatherClient.swift | checks the status code
//      …the whole new file…
//      >>>END
//
//  A reply with no blocks is taken as the new open file.
//

import Foundation
import Observation

/// One file the model changed or created.
struct FileChange: Identifiable, Equatable {
    enum State: Equatable { case waiting, kept, undone }

    let url: URL
    let path: String
    let isNew: Bool
    let original: String
    let written: String
    let reason: String
    let rows: [DiffRow]
    var state: State = .waiting

    var id: URL { url }
    var name: String { url.lastPathComponent }
    var added: Int { rows.filter { $0.kind == .added }.count }
    var removed: Int { rows.filter { $0.kind == .removed }.count }
    var changeCount: Int { Diff.changeCount(rows) }
}

@Observable
final class EditSession {
    enum Phase: Equatable {
        case idle
        case starting
        /// Reading the open file; `line` moves the blue scan line down it.
        case reading(file: String, line: Int)
        /// Another file the model opened through the read tool.
        case readingContext(String)
        case planning(file: String)
        case writing(file: String, line: Int)
        /// Finished, changes wait for Keep or Undo.
        case waiting
        /// Every file in Review All has been kept or undone.
        case reviewed
        case failed(Problem)
    }

    /// What the user chose on the problem card, shown in place of its buttons.
    enum Resolution: Equatable { case none, done, later }

    private(set) var phase: Phase = .idle
    private(set) var asked = ""
    private(set) var modelName = ""
    private(set) var changes: [FileChange] = []
    /// The file open in the editor when the ask started.
    private(set) var focus: URL?
    /// Rows for the open file while the model writes it.
    private(set) var liveRows: [DiffRow] = []
    private(set) var startedAt: Date?
    private(set) var seconds: Double = 0
    private(set) var readFiles: [String] = []
    private(set) var resolution: Resolution = .none
    /// "2 changes ready, written in 4.2 seconds", shown in the capsule for a moment.
    private(set) var doneNote: String?

    private var task: Task<Void, Never>?
    private var scan: Task<Void, Never>?
    private var waitForModel: Task<Void, Never>?
    private var modifiedAtStart: [URL: Date] = [:]
    private var original = ""
    private var written = ""

    var isRunning: Bool {
        switch phase {
        case .starting, .reading, .readingContext, .planning, .writing: true
        default: false
        }
    }

    var problem: Problem? {
        if case let .failed(problem) = phase { return problem }
        return nil
    }

    var waiting: [FileChange] { changes.filter { $0.state == .waiting } }
    var kept: [FileChange] { changes.filter { $0.state == .kept } }

    /// Several files, or a file other than the open one: the change goes to Review All.
    var needsReview: Bool {
        guard phase == .waiting || phase == .reviewed else { return false }
        return changes.count > 1 || (changes.first.map { $0.url != focus } ?? false)
    }

    /// The open file's change, for the inline rows and the floating Keep and Undo bar.
    var inline: FileChange? {
        guard phase == .waiting, !needsReview else { return nil }
        return changes.first { $0.state == .waiting }
    }

    /// The line the model is on, for the blue scan line.
    var currentLine: Int? {
        switch phase {
        case let .reading(_, line): line
        case let .writing(_, line): line
        default: nil
        }
    }

    /// "Reading", "Planning", "Writing": the second line of the working capsule.
    var verb: String {
        switch phase {
        case .starting: "Starting"
        case .reading, .readingContext: "Reading"
        case .planning: "Planning"
        case .writing: "Writing"
        default: ""
        }
    }

    var detail: String {
        switch phase {
        case .starting: modelName == "Apple Intelligence" ? "on this Mac" : "with \(modelName)"
        case let .reading(file, line): "\(file), line \(line)"
        case let .readingContext(path): "\((path as NSString).lastPathComponent), to see how it’s used"
        case let .planning(file): "the change to \(file)"
        case let .writing(file, line): "\(file), line \(line)"
        default: ""
        }
    }

    /// 0…1 for the thin progress line under the capsule.
    var progress: Double {
        let total = max(Diff.lines(original).count, 1)
        switch phase {
        case .starting: return 0.04
        case let .reading(_, line): return 0.05 + 0.25 * Double(line) / Double(total)
        case .readingContext, .planning: return 0.35
        case let .writing(_, line): return min(0.97, 0.4 + 0.57 * Double(line) / Double(total + 4))
        default: return 1
        }
    }

    // MARK: Start

    func start(prompt: String, open: URL?, workspace: Workspace, providers: ProviderStore, settings: AppSettings) {
        let asked = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !asked.isEmpty, !isRunning else { return }
        waitForModel?.cancel()

        let provider = providers.active
        self.asked = asked
        modelName = provider.chipName
        resolution = .none
        doneNote = nil
        changes = []
        readFiles = []

        // Can the model run at all? Say so before anything starts.
        if provider.kind == .apple, let failure = AppleModel.unavailable {
            phase = .failed(Problem.from(failure, provider: provider))
            return
        }
        if provider.needsKey, !provider.hasKey {
            phase = .failed(.key(provider: provider.name, code: "no key"))
            return
        }

        let blocked = settings.blocked
        var target = open ?? Self.fileNamed(in: asked, workspace: workspace, blocked: blocked)
        if let candidate = target, workspace.isBlocked(candidate, blocked: blocked) { target = nil }
        focus = target
        original = target.map { workspace.read($0) } ?? ""
        written = ""
        liveRows = Diff.rows(old: original, new: original)
        modifiedAtStart = [:]
        for file in workspace.visibleFiles(blocked: blocked) {
            modifiedAtStart[file.url] = workspace.modified(file.url)
        }
        startedAt = .now
        seconds = 0
        phase = .starting

        let path = target.map { workspace.relativePath($0) }
        let request = EditRequest(
            instructions: Self.instructions(usesTool: provider.kind == .apple),
            prompt: Self.prompt(asked: asked, path: path, content: original, workspace: workspace, blocked: blocked),
            root: workspace.root,
            fileList: workspace.visibleFiles(blocked: blocked).map { workspace.relativePath($0.url) },
            blocked: blocked
        )

        let stream: AsyncThrowingStream<ModelEvent, Error>
        if provider.kind == .apple {
            stream = AppleModel.stream(request, allowPrivateCloudCompute: providers.allowPrivateCloudCompute)
        } else {
            stream = RemoteModel.stream(request, provider: provider, key: Keychain.get(provider.keychainAccount))
        }

        let fileName = target?.lastPathComponent ?? workspace.name
        let lineCount = Diff.lines(original).count
        scan = Task { [weak self] in
            // "Starting", then the scan line walks down the open file at 70 ms a line,
            // then "Planning" until the first words arrive.
            try? await Task.sleep(for: .milliseconds(250))
            for line in 1...max(lineCount, 1) {
                guard let self, self.isRunning, self.written.isEmpty else { return }
                if case .readingContext = self.phase { return }
                self.phase = .reading(file: fileName, line: line)
                self.tick()
                try? await Task.sleep(for: .milliseconds(70))
            }
            guard let self, self.isRunning, self.written.isEmpty else { return }
            if case .reading = self.phase { self.phase = .planning(file: fileName) }
        }

        task = Task { [weak self] in
            do {
                for try await event in stream {
                    guard let self else { return }
                    self.handle(event, workspace: workspace)
                }
                self?.finish(workspace: workspace, settings: settings)
            } catch is CancellationError {
            } catch {
                self?.fail(error, provider: provider)
            }
            self?.scan?.cancel()
        }
    }

    private func handle(_ event: ModelEvent, workspace: Workspace) {
        guard isRunning else { return }
        tick()
        switch event {
        case let .reading(path):
            if !readFiles.contains(path) { readFiles.append(path) }
            phase = .readingContext(path)
        case let .text(text):
            written = text
            let reply = Reply.parse(text)
            // The block being written now, or the whole reply when there are no blocks.
            let current = reply.blocks.last
            let currentPath = current?.path ?? focus.map { workspace.relativePath($0) }
            let currentText = current?.content ?? (reply.hasBlocks ? "" : Self.stripFences(text))
            let isFocus: Bool = {
                guard let focus else { return false }
                guard let current else { return true }
                return workspace.url(forRelativePath: current.path) == focus
            }()
            let lines = max(Diff.lines(currentText).count, 1)
            if isFocus {
                liveRows = Diff.liveRows(old: original, partial: currentText)
            }
            let name = currentPath.map { ($0 as NSString).lastPathComponent } ?? workspace.name
            phase = .writing(file: name, line: lines)
        }
    }

    private func finish(workspace: Workspace, settings: AppSettings) {
        guard isRunning else { return }
        tick()
        scan?.cancel()
        let reply = Reply.parse(written)
        var found: [FileChange] = []

        if reply.hasBlocks {
            for block in reply.blocks where block.closed || block == reply.blocks.last {
                guard !BlockedFiles.isBlocked(block.path, patterns: settings.blocked) else { continue }
                let existing = workspace.url(forRelativePath: block.path)
                let url = existing ?? Self.newFileURL(block.path, in: workspace)
                guard let url else { continue }
                let before = existing.map { workspace.read($0) } ?? ""
                let after = Self.stripFences(block.content)
                let rows = Diff.rows(old: before, new: after)
                guard Diff.changeCount(rows) > 0 else { continue }
                found.append(FileChange(url: url, path: workspace.relativePath(url), isNew: existing == nil,
                                        original: before, written: after, reason: block.reason, rows: rows))
            }
        } else if let focus {
            let after = Self.stripFences(written)
            let rows = Diff.rows(old: original, new: after)
            if Diff.changeCount(rows) > 0 {
                found.append(FileChange(url: focus, path: workspace.relativePath(focus), isNew: false,
                                        original: original, written: after, reason: "", rows: rows))
            }
        }

        guard !found.isEmpty else {
            let name = focus?.lastPathComponent ?? "any file"
            phase = .failed(.other("The model finished without changing \(name)."))
            return
        }

        // A file edited on disk while the model wrote: stop, keep both, overwrite nothing.
        for change in found where !change.isNew {
            if let then = modifiedAtStart[change.url], let now = workspace.modified(change.url), now > then {
                let ago = RelativeDateTimeFormatter().localizedString(for: now, relativeTo: .now)
                phase = .failed(.conflict(file: change.name, ago: ago))
                return
            }
        }

        changes = found
        for change in found { workspace.marks[change.url] = .pending }
        let count = found.reduce(0) { $0 + $1.changeCount }
        doneNote = "\(count) \(count == 1 ? "change" : "changes") ready, written in \(String(format: "%.1f", seconds)) seconds"
        phase = .waiting
        settings.notifyChangeReady(file: found.count == 1 ? found[0].name : "\(found.count) files", count: count)

        if settings.writeMode == .direct {
            keepAll(in: workspace)
        }
    }

    private func fail(_ error: Error, provider: Provider) {
        tick()
        scan?.cancel()
        liveRows = []
        if case ModelFailure.refused = error {
            phase = .failed(.other("The model declined this ask."))
        } else {
            phase = .failed(Problem.from(error, provider: provider))
        }
    }

    func tick() {
        if let startedAt { seconds = Date.now.timeIntervalSince(startedAt) }
    }

    // MARK: Stop

    /// ⌘. Stops the model. Nothing in any file changes.
    func stop() {
        task?.cancel()
        scan?.cancel()
        task = nil
        liveRows = []
        written = ""
        phase = .idle
    }

    // MARK: Keep and Undo

    /// Writes one file. Returns its new text, for the editor when it is the open file.
    @discardableResult
    func keep(_ change: FileChange, in workspace: Workspace) -> String? {
        guard let index = changes.firstIndex(of: change), changes[index].state == .waiting else { return nil }
        do {
            if change.isNew {
                try FileManager.default.createDirectory(at: change.url.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            try workspace.write(change.written, to: change.url)
        } catch {
            phase = .failed(.other("Silicon couldn’t save \(change.name): \(error.localizedDescription)"))
            return nil
        }
        changes[index].state = .kept
        workspace.marks[change.url] = .kept
        if change.isNew { workspace.reload() }
        settle()
        return change.written
    }

    func undo(_ change: FileChange, in workspace: Workspace) {
        guard let index = changes.firstIndex(of: change), changes[index].state == .waiting else { return }
        changes[index].state = .undone
        workspace.marks[change.url] = nil
        settle()
    }

    /// ⇧⌘↩
    func keepAll(in workspace: Workspace) {
        for change in waiting { keep(change, in: workspace) }
    }

    /// ⌥⇧⌘Z
    func undoAll(in workspace: Workspace) {
        for change in waiting { undo(change, in: workspace) }
    }

    /// Lets the user change their mind on a decided file in Review All ("Change").
    func reopen(_ change: FileChange, in workspace: Workspace) {
        guard let index = changes.firstIndex(of: change) else { return }
        if change.state == .kept {
            // Put the file back as it was, so Keep or Undo can be chosen again.
            try? workspace.write(change.original, to: change.url)
            if change.isNew { try? FileManager.default.removeItem(at: change.url); workspace.reload() }
        }
        changes[index].state = .waiting
        workspace.marks[change.url] = .pending
        phase = .waiting
    }

    /// Review Again: every file back to waiting, files as they were before the ask.
    func reviewAgain(in workspace: Workspace) {
        for change in changes where change.state != .waiting { reopen(change, in: workspace) }
    }

    private func settle() {
        guard waiting.isEmpty else { return }
        if needsReview { phase = .reviewed } else { close() }
    }

    /// Leaves Review All, or clears a finished inline change.
    func close() {
        task = nil
        liveRows = []
        written = ""
        readFiles = []
        changes = []
        doneNote = nil
        phase = .idle
    }

    // MARK: Problem card

    func resolve(_ resolution: Resolution) { self.resolution = resolution }

    func dismissProblem() {
        if case .failed = phase { phase = .idle }
        resolution = .none
    }

    /// Send When Ready: checks every few seconds and sends once the model is on this Mac.
    func sendWhenReady(open: URL?, workspace: Workspace, providers: ProviderStore, settings: AppSettings) {
        resolution = .done
        let ask = asked
        waitForModel?.cancel()
        waitForModel = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if AppleModel.unavailable == nil {
                    self?.phase = .idle
                    self?.start(prompt: ask, open: open, workspace: workspace, providers: providers, settings: settings)
                    return
                }
            }
        }
    }

    // MARK: Prompt

    private static func instructions(usesTool: Bool) -> String {
        var text = """
        You edit code in a folder on the user's Mac. For every file you change or create, reply with:
        <<<FILE path/from/the/folder/root | what you changed, in a few words
        the complete new contents of the file
        >>>END
        Write nothing outside these blocks: no explanation and no Markdown code fences. \
        Change only the files the request needs. \
        Keep every line you were not asked to change exactly as it is, including spacing and comments.
        """
        if usesTool {
            text += " If you need to see how other files use this code, call the readFile tool with a path from the file list."
        }
        return text
    }

    private static func prompt(asked: String, path: String?, content: String, workspace: Workspace, blocked: [String]) -> String {
        // The on-device model has a small context, so list at most 120 files.
        let files = workspace.visibleFiles(blocked: blocked).prefix(120)
            .map { "- " + workspace.relativePath($0.url) }.joined(separator: "\n")
        var text = """
        Folder: \(workspace.name)
        Files:
        \(files)

        """
        if let path {
            text += """
            Open file: \(path)
            \(content)

            """
        }
        text += "Change: \(asked)"
        return text
    }

    /// Finds a file the request names, such as "add a timeout to WeatherClient.swift".
    static func fileNamed(in prompt: String, workspace: Workspace, blocked: [String]) -> URL? {
        let lowered = prompt.lowercased()
        return workspace.visibleFiles(blocked: blocked)
            .filter { lowered.contains($0.name.lowercased()) }
            .sorted { $0.name.count > $1.name.count }
            .first?.url
    }

    /// A new file the model asked for, only inside the folder.
    private static func newFileURL(_ path: String, in workspace: Workspace) -> URL? {
        let cleaned = path.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "/")))
        guard !cleaned.isEmpty, !cleaned.contains("..") else { return nil }
        let url = workspace.root.appending(path: cleaned).standardizedFileURL
        return url.path.hasPrefix(workspace.root.standardizedFileURL.path + "/") ? url : nil
    }

    /// Models sometimes wrap a file in ``` fences anyway. Drop them.
    static func stripFences(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        if let first = lines.first, first.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
            lines.removeFirst()
        }
        if let last = lines.last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
           last.trimmingCharacters(in: .whitespaces) == "```",
           let index = lines.lastIndex(of: last) {
            lines.removeSubrange(index...)
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Reading the reply

nonisolated struct Reply {
    struct Block: Equatable {
        var path: String
        var reason: String
        var content: String
        var closed: Bool
    }

    var blocks: [Block] = []
    var hasBlocks: Bool { !blocks.isEmpty }

    /// Works on a reply that is still arriving: the last block may be open.
    static func parse(_ text: String) -> Reply {
        var reply = Reply()
        var current: Block?
        var body: [String] = []
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("<<<FILE") {
                if var open = current {
                    open.content = body.joined(separator: "\n")
                    reply.blocks.append(open)
                }
                let header = trimmed.dropFirst("<<<FILE".count)
                let parts = header.split(separator: "|", maxSplits: 1)
                let path = parts.first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
                let reason = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
                current = Block(path: path, reason: reason, content: "", closed: false)
                body = []
            } else if trimmed == ">>>END", var open = current {
                open.content = body.joined(separator: "\n")
                open.closed = true
                reply.blocks.append(open)
                current = nil
                body = []
            } else if current != nil {
                body.append(line)
            }
        }
        if var open = current {
            open.content = body.joined(separator: "\n")
            reply.blocks.append(open)
        }
        return reply
    }
}
