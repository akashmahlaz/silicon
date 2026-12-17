//
//  Workspace.swift
//  silicon
//
//  The folder the user gave Silicon: its file tree, reading and autosaving files,
//  and a security-scoped bookmark so the folder comes back after a relaunch.
//

import AppKit
import Observation

/// One row in the sidebar: a folder or a file.
struct FileNode: Identifiable, Hashable {
    let url: URL
    let isDirectory: Bool
    var children: [FileNode]?

    var id: URL { url }
    var name: String { url.lastPathComponent }
}

/// What the model did to a file, shown as the dot after its name in the sidebar.
enum FileMark: Equatable {
    case pending   // orange: a change is waiting for Keep or Undo
    case kept      // green: the user kept a change
}

@Observable
final class Workspace {
    let root: URL
    private(set) var tree: [FileNode] = []
    var marks: [URL: FileMark] = [:]

    /// Names skipped when listing: build output and version-control data, never useful to edit.
    private static let ignored: Set<String> = [".git", ".build", "build", "DerivedData", "node_modules", ".swiftpm", ".DS_Store"]

    init(root: URL) {
        self.root = root
        reload()
    }

    var name: String { root.lastPathComponent }

    /// Every file below the root, flattened, in sidebar order.
    var allFiles: [FileNode] {
        func walk(_ nodes: [FileNode]) -> [FileNode] {
            nodes.flatMap { $0.isDirectory ? walk($0.children ?? []) : [$0] }
        }
        return walk(tree)
    }

    func reload() {
        tree = Self.list(root)
    }

    private static func list(_ dir: URL) -> [FileNode] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isHiddenKey]
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        ) else { return [] }

        let nodes = items.compactMap { url -> FileNode? in
            guard !ignored.contains(url.lastPathComponent) else { return nil }
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                return FileNode(url: url, isDirectory: true, children: list(url))
            }
            return FileNode(url: url, isDirectory: false, children: nil)
        }
        // Folders first, then files, each by name, as Finder does.
        return nodes.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    /// Path from the root, such as `Sources/WeatherClient.swift`.
    func relativePath(_ url: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(rootPath) else { return url.lastPathComponent }
        return String(path.dropFirst(rootPath.count).drop { $0 == "/" })
    }

    /// The breadcrumb the toolbar subtitle shows: `Sources › WeatherClient.swift`.
    func breadcrumb(_ url: URL) -> String {
        relativePath(url).split(separator: "/").joined(separator: " › ")
    }

    /// Looks a file up by the path a model gives, relative to the root.
    func url(forRelativePath path: String) -> URL? {
        let cleaned = path.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "/")))
        let candidate = root.appending(path: cleaned).standardizedFileURL
        // Never leave the folder the user gave.
        guard candidate.path.hasPrefix(root.standardizedFileURL.path) else { return nil }
        if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        // Models often give only a file name; match it if it is unique.
        let matches = allFiles.filter { $0.name == cleaned }
        return matches.count == 1 ? matches[0].url : nil
    }

    func read(_ url: URL) -> String {
        (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }

    func write(_ text: String, to url: URL) throws {
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// When the file last changed on disk, to notice edits made outside Silicon.
    func modified(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    // MARK: Files the model may see

    /// Every file the model may read, leaving out Settings › Editor › Files the model never opens.
    func visibleFiles(blocked: [String]) -> [FileNode] {
        allFiles.filter { !BlockedFiles.isBlocked(relativePath($0.url), patterns: blocked) }
    }

    func isBlocked(_ url: URL, blocked: [String]) -> Bool {
        BlockedFiles.isBlocked(relativePath(url), patterns: blocked)
    }

    // MARK: File actions (sidebar More menu and File menu)

    /// Makes "Untitled.swift" (or "Untitled 2.swift") beside `near`, or at the root.
    func newFile(near: URL?) throws -> URL {
        var folder = root
        if let near {
            let isDir = (try? near.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            folder = isDir ? near : near.deletingLastPathComponent()
        }
        let ext = near.map { $0.pathExtension }.flatMap { $0.isEmpty ? nil : $0 } ?? "swift"
        var url = folder.appending(path: "Untitled.\(ext)")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = folder.appending(path: "Untitled \(n).\(ext)")
            n += 1
        }
        try write("", to: url)
        reload()
        return url
    }

    /// Renames in place. Returns the new URL.
    func rename(_ url: URL, to newName: String) throws -> URL {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !name.contains("/") else { return url }
        let target = url.deletingLastPathComponent().appending(path: name)
        guard target != url else { return url }
        try FileManager.default.moveItem(at: url, to: target)
        if let mark = marks.removeValue(forKey: url) { marks[target] = mark }
        reload()
        return target
    }

    /// "WeatherClient copy.swift", as Finder names a duplicate.
    func duplicate(_ url: URL) throws -> URL {
        let base = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension
        let folder = url.deletingLastPathComponent()
        func named(_ suffix: String) -> URL {
            folder.appending(path: ext.isEmpty ? "\(base) \(suffix)" : "\(base) \(suffix).\(ext)")
        }
        var target = named("copy")
        var n = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = named("copy \(n)")
            n += 1
        }
        try FileManager.default.copyItem(at: url, to: target)
        reload()
        return target
    }

    /// Moves to the Trash with NSWorkspace, so Finder's Put Back works. Returns where it went.
    func trash(_ url: URL) async throws {
        _ = try await NSWorkspace.shared.recycle([url])
        marks[url] = nil
        reload()
    }
}

