//
//  AppSettings.swift
//  silicon
//
//  Settings > General and Settings > Editor, kept in UserDefaults.
//

import SwiftUI
import Observation
import ServiceManagement
import UserNotifications

@Observable
final class AppSettings {
    enum WriteMode: String, CaseIterable, Identifiable {
        case review = "Review"
        case direct = "Write directly"
        var id: String { rawValue }
        var note: String {
            switch self {
            case .review: "You see each change in red and green, then keep or undo it."
            case .direct: "Changes land at once. Undo still works for every one."
            }
        }
    }

    enum RunMode: String, CaseIterable, Identifiable {
        case ask = "Ask"
        case buildAndTest = "Build and test"
        case never = "Never"
        var id: String { rawValue }
        var note: String {
            switch self {
            case .ask: "Silicon asks before each command the model wants to run."
            case .buildAndTest: "swift build and swift test run on their own. Anything else asks."
            case .never: "The model writes code only. You run everything."
            }
        }
    }

    enum WebMode: String, CaseIterable, Identifiable {
        case never = "Never"
        case ask = "Ask"
        var id: String { rawValue }
        var note: String {
            switch self {
            case .never: "The model can’t fetch pages or packages."
            case .ask: "Silicon asks before the model fetches anything."
            }
        }
    }

    static let defaultBlocked = [".env", ".env.*", "*.pem", "*.p8", "Secrets/"]

    private let defaults = UserDefaults.standard

    var reopenLastFolder: Bool { didSet { defaults.set(reopenLastFolder, forKey: "general.reopen") } }
    var notifyWhenReady: Bool { didSet { defaults.set(notifyWhenReady, forKey: "general.notify") } }
    var writeMode: WriteMode { didSet { defaults.set(writeMode.rawValue, forKey: "editor.write") } }
    var runMode: RunMode { didSet { defaults.set(runMode.rawValue, forKey: "editor.run") } }
    var webMode: WebMode { didSet { defaults.set(webMode.rawValue, forKey: "editor.web") } }
    var wrapLines: Bool { didSet { defaults.set(wrapLines, forKey: "editor.wrap") } }
    var fontSize: Double { didSet { defaults.set(fontSize, forKey: "editor.fontSize") } }
    var showChangeMap: Bool { didSet { defaults.set(showChangeMap, forKey: "view.changeMap") } }
    var blocked: [String] { didSet { defaults.set(blocked, forKey: "editor.blocked") } }

    /// Open at login goes straight to the system, so it is read back from it.
    var openAtLogin: Bool {
        get {
            _ = loginToggled
            return SMAppService.mainApp.status == .enabled
        }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                // The system shows its own prompt in Login Items if it needs the user.
            }
            loginToggled.toggle()
        }
    }
    /// Lets SwiftUI redraw the switch after the system answers.
    private var loginToggled = false

    init() {
        defaults.register(defaults: [
            "general.reopen": true, "general.notify": true, "editor.wrap": true,
            "editor.fontSize": 13.0, "view.changeMap": true
        ])
        reopenLastFolder = defaults.bool(forKey: "general.reopen")
        notifyWhenReady = defaults.bool(forKey: "general.notify")
        writeMode = WriteMode(rawValue: defaults.string(forKey: "editor.write") ?? "") ?? .review
        runMode = RunMode(rawValue: defaults.string(forKey: "editor.run") ?? "") ?? .ask
        webMode = WebMode(rawValue: defaults.string(forKey: "editor.web") ?? "") ?? .never
        wrapLines = defaults.bool(forKey: "editor.wrap")
        fontSize = defaults.double(forKey: "editor.fontSize")
        showChangeMap = defaults.bool(forKey: "view.changeMap")
        blocked = defaults.stringArray(forKey: "editor.blocked") ?? Self.defaultBlocked
    }

    /// Code line height grows with the font: 22 points at 13.
    var lineHeight: CGFloat { (fontSize * 22 / 13).rounded() }

    // MARK: Notifications

    /// Posts "change ready" when the user is in another app, if they want that.
    func notifyChangeReady(file: String, count: Int) {
        guard notifyWhenReady, !NSApplication.shared.isActive else { return }
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let content = UNMutableNotificationContent()
            content.title = "\(count) \(count == 1 ? "change" : "changes") ready"
            content.body = "In \(file). Keep or Undo in Silicon."
            try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
}

/// Patterns like `.env.*` and `Secrets/`, matched with the system's fnmatch.
nonisolated enum BlockedFiles {
    static func isBlocked(_ relativePath: String, patterns: [String]) -> Bool {
        let name = (relativePath as NSString).lastPathComponent
        for pattern in patterns {
            if pattern.hasSuffix("/") {
                let folder = String(pattern.dropLast())
                if relativePath.split(separator: "/").dropLast().contains(where: { String($0) == folder }) { return true }
                continue
            }
            if fnmatch(pattern, name, 0) == 0 || fnmatch(pattern, relativePath, 0) == 0 { return true }
        }
        return false
    }
}
