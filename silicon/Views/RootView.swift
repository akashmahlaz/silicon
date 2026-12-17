//
//  RootView.swift
//  silicon
//
//  One window, three screens: onboarding (first launch only), "Open a folder
//  to start", and the folder window. The window keeps its place and resizes
//  between the canvas sizes as it moves from one to the next.
//

import AppKit
import SwiftUI

struct RootView: View {
    /// The folder this window shows. SwiftUI saves it with the window, so a
    /// folder window comes back where it was after a relaunch.
    @Binding var ref: FolderRef?

    @Environment(RecentFolders.self) private var recents
    @Environment(AppSettings.self) private var settings
    @AppStorage("onboarding.done") private var onboarded = false

    /// The folder `ref` resolved to, and the ref it was resolved for.
    @State private var root: URL?
    @State private var resolvedFor: FolderRef?
    /// Carried over from onboarding into the first folder window.
    @State private var pendingAsk: String?
    @State private var pendingFile: URL?

    @State private var window: NSWindow?
    @State private var screen: Screen?

    /// "Reopen the last folder at launch" applies to the first window only.
    private static var launched = false

    enum Screen: Equatable {
        case onboarding, openFolder, folder

        var size: CGSize {
            switch self {
            case .onboarding: CGSize(width: 1060, height: 680)
            case .openFolder: CGSize(width: 960, height: 608)
            case .folder: CGSize(width: 1280, height: 800)
            }
        }
    }

    private var current: Screen {
        if ref != nil, root != nil, resolvedFor == ref { return .folder }
        return onboarded ? .openFolder : .onboarding
    }

    var body: some View {
        content
            .background(WindowReader { window = $0 })
            .onChange(of: ref, initial: true) { resolve() }
            .onChange(of: current, initial: true) { old, new in place(from: old, to: new) }
            .onChange(of: window) { place(from: nil, to: current) }
    }

    @ViewBuilder
    private var content: some View {
        if let ref, resolvedFor != ref {
            // One frame while the bookmark resolves.
            Color.white.frame(width: Screen.openFolder.size.width, height: Screen.openFolder.size.height)
        } else if let ref, let root {
            FolderWindow(ref: ref, root: root, initialAsk: pendingAsk, initialFile: pendingFile,
                         closeFolder: closeFolder, openFolder: openAnother)
                .id(ref)
                .onDisappear { recents.close(ref) }
        } else if !onboarded {
            OnboardingView { ref, ask, file in
                pendingAsk = ask
                pendingFile = file
                self.ref = ref
            }
        } else {
            OpenFolderView { ref in
                pendingAsk = nil
                pendingFile = nil
                self.ref = ref
            }
            .frame(width: Screen.openFolder.size.width, height: Screen.openFolder.size.height)
        }
    }

    // MARK: Folder

    private func resolve() {
        if ref == nil, onboarded, !Self.launched, settings.reopenLastFolder, let last = recents.last {
            Self.launched = true
            ref = last
            return
        }
        Self.launched = true
        guard let ref else {
            root = nil
            resolvedFor = nil
            return
        }
        root = recents.resolve(ref)
        resolvedFor = ref
        if root == nil {
            // Moved or deleted: the Recent list shows it with Find… and Remove.
            self.ref = nil
        }
    }

    private func closeFolder() {
        pendingAsk = nil
        pendingFile = nil
        ref = nil
    }

    private func openAnother() {
        guard let url = FolderPicker.choose(), let next = recents.add(url) else { return }
        pendingAsk = nil
        pendingFile = nil
        ref = next
    }

    // MARK: Window size

    private func place(from old: Screen?, to new: Screen) {
        guard let window, screen != new else { return }
        let first = screen == nil
        screen = new
        // A restored folder window keeps the size macOS saved for it.
        if first, new == .folder { return }
        window.resizeContent(to: new.size, animate: !first)
        if first { window.center() }
    }
}
