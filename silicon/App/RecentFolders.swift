//
//  RecentFolders.swift
//  silicon
//
//  The folders the user chose, each kept as a security-scoped bookmark
//  (only after the user chooses it, as macOS asks). They fill the Recent list
//  on the open-folder screen and File › Open Recent.
//

import Foundation
import Observation

/// The value a folder window is opened with. SwiftUI saves it, so windows come back after a relaunch.
struct FolderRef: Codable, Hashable {
    let id: UUID
}

struct RecentFolder: Codable, Identifiable, Hashable {
    let id: UUID
    var bookmark: Data
    var name: String
    var path: String
    var opened: Date
    var keptChanges: Int
    var fileCount: Int
}

@Observable
final class RecentFolders {
    private static let key = "recents.v1"
    private static let lastKey = "recents.last"

    private(set) var items: [RecentFolder] = []
    /// Folders whose bookmark no longer resolves, shown as "Moved or deleted since you last opened it".
    private(set) var missing: Set<UUID> = []
    /// Folders open right now, so access can stop when their window closes.
    private var open: [UUID: URL] = [:]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([RecentFolder].self, from: data) {
            items = saved
        }
        checkMissing()
    }

    var last: FolderRef? {
        guard let text = UserDefaults.standard.string(forKey: Self.lastKey),
              let id = UUID(uuidString: text),
              items.contains(where: { $0.id == id }), !missing.contains(id) else { return nil }
        return FolderRef(id: id)
    }

    /// Records a folder the user chose (Open panel, drop or onboarding). Same folder, same entry.
    @discardableResult
    func add(_ url: URL) -> FolderRef? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) else {
            return nil
        }
        let path = url.standardizedFileURL.path
        if let index = items.firstIndex(where: { $0.path == path }) {
            items[index].bookmark = bookmark
            items[index].opened = .now
            missing.remove(items[index].id)
            save()
            return FolderRef(id: items[index].id)
        }
        let item = RecentFolder(id: UUID(), bookmark: bookmark, name: url.lastPathComponent, path: path,
                                opened: .now, keptChanges: 0, fileCount: 0)
        items.insert(item, at: 0)
        save()
        return FolderRef(id: item.id)
    }

    /// Resolves a window's folder and starts access to it. Nil if it was moved or deleted.
    func resolve(_ ref: FolderRef) -> URL? {
        if let url = open[ref.id] { return url }
        guard let index = items.firstIndex(where: { $0.id == ref.id }) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: items[index].bookmark, options: [.withSecurityScope],
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              FileManager.default.fileExists(atPath: url.path),
              url.startAccessingSecurityScopedResource() else {
            missing.insert(ref.id)
            return nil
        }
        if stale, let fresh = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            items[index].bookmark = fresh
        }
        items[index].opened = .now
        items[index].path = url.standardizedFileURL.path
        open[ref.id] = url
        UserDefaults.standard.set(ref.id.uuidString, forKey: Self.lastKey)
        save()
        return url
    }

    /// Called when a folder window closes.
    func close(_ ref: FolderRef) {
        open.removeValue(forKey: ref.id)?.stopAccessingSecurityScopedResource()
    }

    func folder(_ ref: FolderRef) -> RecentFolder? { items.first { $0.id == ref.id } }

    func update(_ ref: FolderRef, fileCount: Int? = nil, keptOne: Bool = false) {
        guard let index = items.firstIndex(where: { $0.id == ref.id }) else { return }
        if let fileCount { items[index].fileCount = fileCount }
        if keptOne { items[index].keptChanges += 1 }
        save()
    }

    /// Find… on a missing row: the user picks where it went, and the entry points there.
    func relink(_ ref: FolderRef, to url: URL) {
        guard let index = items.firstIndex(where: { $0.id == ref.id }) else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) else { return }
        items[index].bookmark = bookmark
        items[index].name = url.lastPathComponent
        items[index].path = url.standardizedFileURL.path
        missing.remove(ref.id)
        save()
    }

    func remove(_ ref: FolderRef) {
        items.removeAll { $0.id == ref.id }
        missing.remove(ref.id)
        save()
    }

    /// File › Open Recent › Clear Menu.
    func clear() {
        items.removeAll { open[$0.id] == nil }
        missing = []
        save()
    }

    func checkMissing() {
        for item in items {
            var stale = false
            let url = try? URL(resolvingBookmarkData: item.bookmark, options: [.withSecurityScope, .withoutUI],
                               relativeTo: nil, bookmarkDataIsStale: &stale)
            if let url, FileManager.default.fileExists(atPath: url.path) {
                missing.remove(item.id)
            } else {
                missing.insert(item.id)
            }
        }
    }

    /// "~/Developer/weather-app", as the Recent list and the terminal show a path.
    static func shortPath(_ path: String) -> String {
        // In the sandbox NSHomeDirectory() is the app's container, so ask for the user's real home.
        guard let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir else { return path }
        let home = String(cString: dir)
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
