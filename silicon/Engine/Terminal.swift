//
//  Terminal.swift
//  silicon
//
//  The ⌘J terminal: runs one command at a time with zsh in the open folder,
//  with Foundation's Process and a Pipe for each of output and errors.
//

import Foundation
import Observation

@Observable
final class Terminal {
    struct Line: Identifiable, Equatable {
        enum Kind: Equatable { case command, output, error }
        let id = UUID()
        let kind: Kind
        let text: String
        /// For an error line: the command that failed, for "Ask Apple Intelligence".
        var command: String?
    }

    private(set) var lines: [Line] = []
    private(set) var isRunning = false
    let folder: URL

    private var process: Process?
    private var pending: [Line.Kind: String] = [:]
    private var history: [String] = []
    private var current: String = ""

    init(folder: URL) {
        self.folder = folder
    }

    /// "~/Developer/weather-app", as the terminal's header shows it.
    var displayPath: String { RecentFolders.shortPath(folder.path) }

    func run(_ input: String) {
        let command = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !command.isEmpty, !isRunning else { return }
        history.append(command)
        if command == "clear" {
            lines = []
            return
        }
        lines.append(Line(kind: .command, text: command))
        current = command

        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = ["-c", command]
        process.currentDirectoryURL = folder
        var environment = ProcessInfo.processInfo.environment
        environment["TERM"] = "dumb"
        environment["NO_COLOR"] = "1"
        process.environment = environment

        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice

        out.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            Task { @MainActor in self?.receive(data, as: .output) }
        }
        err.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            Task { @MainActor in self?.receive(data, as: .error) }
        }
        process.terminationHandler = { [weak self] finished in
            let status = finished.terminationStatus
            out.fileHandleForReading.readabilityHandler = nil
            err.fileHandleForReading.readabilityHandler = nil
            let restOut = out.fileHandleForReading.readDataToEndOfFile()
            let restErr = err.fileHandleForReading.readDataToEndOfFile()
            Task { @MainActor in
                self?.receive(restOut, as: .output)
                self?.receive(restErr, as: .error)
                self?.finish(status: status)
            }
        }

        do {
            try process.run()
            self.process = process
            isRunning = true
        } catch {
            lines.append(Line(kind: .error, text: "zsh: \(error.localizedDescription)", command: command))
        }
    }

    /// ⌃C: ends the running command.
    func interrupt() {
        process?.interrupt()
    }

    /// The command before `command` in history, for ↑ in the input line.
    func previous(before command: String) -> String? {
        guard !history.isEmpty else { return nil }
        guard let index = history.lastIndex(of: command) else { return history.last }
        return index > 0 ? history[index - 1] : history[index]
    }

    private func receive(_ data: Data, as kind: Line.Kind) {
        guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
        let joined = (pending[kind] ?? "") + text
        var parts = joined.components(separatedBy: "\n")
        pending[kind] = parts.removeLast()
        for part in parts {
            lines.append(Line(kind: kind, text: part, command: kind == .error ? current : nil))
        }
        // Keep the panel light: the last 2,000 lines.
        if lines.count > 2000 { lines.removeFirst(lines.count - 2000) }
    }

    private func finish(status: Int32) {
        for kind in [Line.Kind.output, .error] {
            if let rest = pending[kind], !rest.isEmpty {
                lines.append(Line(kind: kind, text: rest, command: kind == .error ? current : nil))
            }
        }
        pending = [:]
        // A failing command with nothing on stderr still gets a line to ask about.
        if status != 0, lines.last?.kind != .error {
            let name = current.split(separator: " ").first.map(String.init) ?? current
            lines.append(Line(kind: .error, text: "\(name) exited with code \(status)", command: current))
        }
        process = nil
        isRunning = false
    }
}
