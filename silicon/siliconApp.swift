//
//  siliconApp.swift
//  silicon
//
//  Silicon: a light, native code editor for working with language models.
//  Each folder opens in its own window; Settings has General, Providers,
//  Editor and Account.
//

import SwiftUI

@main
struct SiliconApp: App {
    /// The id of the folder window group, used by File › New Window.
    static let windowID = "folder"

    @State private var settings = AppSettings()
    @State private var providers = ProviderStore()
    @State private var account = Account()
    @State private var recents = RecentFolders()

    var body: some Scene {
        WindowGroup(id: Self.windowID, for: FolderRef.self) { $ref in
            RootView(ref: $ref)
                .environment(settings)
                .environment(providers)
                .environment(account)
                .environment(recents)
                .preferredColorScheme(.light)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            SiliconCommands(settings: settings, providers: providers, account: account, recents: recents)
        }

        Settings {
            SettingsView()
                .environment(settings)
                .environment(providers)
                .environment(account)
                .environment(recents)
                .preferredColorScheme(.light)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}
