//
//  Commands.swift
//  silicon
//
//  The menu bar, as the MenuBar frame on the canvas lists it: every command with
//  its shortcut, so an agent or a person can find it. The focused folder window
//  publishes what it can do through a focused scene value.
//

import SwiftUI

/// What the frontmost folder window can do right now. Nil when no folder is open.
/// File › Open Folder… for a window that has no folder yet.
struct ChooseFolder {
    let run: () -> Void
}

struct WindowActions {
    var hasFile = false
    var hasChange = false
    var hasChanges = false
    var isRunning = false
    var sidebarShown = true
    var terminalShown = false

    var newFile: () -> Void = {}
    var openFolder: () -> Void = {}
    var goToFile: () -> Void = {}
    var renameFile: () -> Void = {}
    var trashFile: () -> Void = {}
    var closeFile: () -> Void = {}
    var save: () -> Void = {}
    var ask: () -> Void = {}
    var keep: () -> Void = {}
    var undo: () -> Void = {}
    var keepAll: () -> Void = {}
    var undoAll: () -> Void = {}
    var nextChange: () -> Void = {}
    var previousChange: () -> Void = {}
    var stop: () -> Void = {}
    var toggleSidebar: () -> Void = {}
    var toggleTerminal: () -> Void = {}
}

extension FocusedValues {
    @Entry var windowActions: WindowActions?
    /// Set by the "Open a folder to start" window, so File › Open Folder… shows its panel there.
    @Entry var chooseFolder: ChooseFolder?
}

/// Which Settings tab opens next. SettingsView reads the same key.
enum SettingsTab: String, CaseIterable, Identifiable {
    case general, providers, editor, account
    var id: String { rawValue }
    static let key = "settings.tab"

    @MainActor
    static func open(_ tab: SettingsTab, with openSettings: OpenSettingsAction) {
        UserDefaults.standard.set(tab.rawValue, forKey: key)
        openSettings()
    }
}

struct SiliconCommands: Commands {
    let settings: AppSettings
    let providers: ProviderStore
    let account: Account
    let recents: RecentFolders

    @FocusedValue(\.windowActions) private var actions
    @FocusedValue(\.chooseFolder) private var chooseFolder
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // Silicon menu
        CommandGroup(after: .appSettings) {
            Button("Providers…") { SettingsTab.open(.providers, with: openSettings) }
                .keyboardShortcut(",", modifiers: [.command, .option])
            Divider()
            Button("Sign Out…") { account.signOut() }
                .disabled(!account.isSignedIn)
        }

        // File menu
        CommandGroup(replacing: .newItem) {
            Button("New File") { actions?.newFile() }
                .keyboardShortcut("n")
                .disabled(actions == nil)
            Button("New Window") { openWindow(id: SiliconApp.windowID) }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Divider()
            Button("Open Folder…") {
                if let actions {
                    actions.openFolder()
                } else if let chooseFolder {
                    chooseFolder.run()
                } else {
                    openWindow(id: SiliconApp.windowID)
                }
            }
            .keyboardShortcut("o")
            Menu("Open Recent") {
                ForEach(recents.items) { item in
                    Button(item.name) { openWindow(value: FolderRef(id: item.id)) }
                }
                if !recents.items.isEmpty { Divider() }
                Button("Clear Menu") { recents.clear() }
                    .disabled(recents.items.isEmpty)
            }
            Divider()
            Button("Go to File…") { actions?.goToFile() }
                .keyboardShortcut("p")
                .disabled(actions == nil)
            Divider()
            Button("Rename…") { actions?.renameFile() }
                .disabled(actions?.hasFile != true)
            Button("Move to Trash") { actions?.trashFile() }
                .keyboardShortcut(.delete)
                .disabled(actions?.hasFile != true)
            Divider()
            Button("Close File") { actions?.closeFile() }
                .keyboardShortcut("w")
                .disabled(actions?.hasFile != true)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save") { actions?.save() }
                .keyboardShortcut("s")
                .disabled(actions?.hasFile != true)
            // The canvas notes this under Save. A disabled row shows it as a quiet line.
            Text("Silicon saves as you type. Save is here for habit.")
        }

        TextEditingCommands()

        // Ask menu
        CommandMenu("Ask") {
            Button("Ask…") { actions?.ask() }
                .keyboardShortcut("k")
                .disabled(actions == nil)
            Divider()
            Button("Keep Change") { actions?.keep() }
                .keyboardShortcut(.return)
                .disabled(actions?.hasChange != true)
            Button("Undo Change") { actions?.undo() }
                .keyboardShortcut("z", modifiers: [.command, .option])
                .disabled(actions?.hasChange != true)
            Button("Keep All Changes") { actions?.keepAll() }
                .keyboardShortcut(.return, modifiers: [.command, .shift])
                .disabled(actions?.hasChanges != true)
            Button("Undo All Changes") { actions?.undoAll() }
                .keyboardShortcut("z", modifiers: [.command, .option, .shift])
                .disabled(actions?.hasChanges != true)
            Divider()
            Button("Next Change") { actions?.nextChange() }
                .keyboardShortcut(.downArrow, modifiers: [.command, .option])
                .disabled(actions?.hasChanges != true)
            Button("Previous Change") { actions?.previousChange() }
                .keyboardShortcut(.upArrow, modifiers: [.command, .option])
                .disabled(actions?.hasChanges != true)
            Divider()
            Button("Stop") { actions?.stop() }
                .keyboardShortcut(".")
                .disabled(actions?.isRunning != true)
            Divider()
            ModelMenuCommand(providers: providers, openSettings: openSettings)
            Button("Providers…") { SettingsTab.open(.providers, with: openSettings) }
        }

        // View menu
        CommandGroup(before: .toolbar) {
            Toggle("Show Sidebar", isOn: Binding(get: { actions?.sidebarShown ?? true },
                                                 set: { _ in actions?.toggleSidebar() }))
                .keyboardShortcut("s", modifiers: [.command, .control])
                .disabled(actions == nil)
            Toggle("Show Terminal", isOn: Binding(get: { actions?.terminalShown ?? false },
                                                  set: { _ in actions?.toggleTerminal() }))
                .keyboardShortcut("j")
                .disabled(actions == nil)
            Toggle("Show Change Map", isOn: Binding(get: { settings.showChangeMap },
                                                    set: { settings.showChangeMap = $0 }))
                .keyboardShortcut("m", modifiers: [.command, .control])
            Divider()
            Button("Bigger Text") { settings.fontSize = min(settings.fontSize + 1, 24) }
                .keyboardShortcut("+")
            Button("Smaller Text") { settings.fontSize = max(settings.fontSize - 1, 10) }
                .keyboardShortcut("-")
            Button("Actual Size") { settings.fontSize = 13 }
                .keyboardShortcut("0")
            Divider()
        }
    }
}

/// Ask › Model: the providers that are ready, the active one ticked.
private struct ModelMenuCommand: View {
    let providers: ProviderStore
    let openSettings: OpenSettingsAction

    var body: some View {
        Menu("Model") {
            Picker("Model", selection: Binding(get: { providers.activeID }, set: { providers.activeID = $0 })) {
                Text(providers.apple.chipName).tag(providers.apple.id)
                ForEach(providers.providers.filter { $0.kind != .apple && $0.enabled }) { provider in
                    Text(provider.chipName).tag(provider.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Divider()
            Button("Add a Provider…") { SettingsTab.open(.providers, with: openSettings) }
        }
    }
}
