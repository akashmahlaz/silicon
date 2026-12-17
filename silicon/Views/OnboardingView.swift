//
//  OnboardingView.swift
//  silicon
//
//  "The window assembles itself." Four beats, all in one 1060×680 window:
//  1 The sentence edits itself (people → machines).
//  2 The Sign in with Apple key, which then becomes the prompt field.
//  3 Drag a folder onto the window.
//  4 The folder unfolds into the sidebar and the window is the app.
//  Every position, size, delay and curve is copied from the Silicon canvas.
//

import SwiftUI
import AuthenticationServices

struct OnboardingView: View {
    /// Called when the person sends their first ask or opens a file in beat 4.
    let finish: (_ ref: FolderRef, _ ask: String?, _ file: URL?) -> Void

    @Environment(Account.self) private var account
    @Environment(RecentFolders.self) private var recents
    @Environment(ProviderStore.self) private var providers
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Phase { case none, button, field, idle, over, dropped }

    @State private var beat = 1
    @State private var phase: Phase = .none
    @State private var ready = false
    @State private var targeted = false
    @State private var workspace: Workspace?
    @State private var ref: FolderRef?
    @State private var ask = ""
    @State private var signInFailed = false

    // Beat 1 timeline
    @State private var deleting = false      // "people" turns red (0.8 s)
    @State private var striking = false      // the strike line draws (0.95 s)
    @State private var inserting = false     // "machines" types in (1.55 s)
    @State private var subline = false       // the subline rises (2.3 s)
    @State private var caretOn = false       // the caret starts blinking (2.4 s)
    @State private var continueShown = false // Continue rises (2.7 s)

    // Beat 4 timeline
    @State private var sidebarIn = false
    @State private var rowsIn = false
    @State private var toolbarIn = false
    @State private var quietIn = false

    @FocusState private var fieldFocused: Bool

    private var signed: Bool { beat >= 3 || (beat == 2 && phase == .field) }
    private var over: Bool { beat == 3 && (phase == .over || targeted) }
    private var dropped: Bool { beat >= 4 || (beat == 3 && phase == .dropped) }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.white

            // Drop ring: inset 3 px blue at 55 %, and a 3.5 % wash.
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Theme.accent.opacity(0.035))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.55), lineWidth: 3))
                .opacity(over ? 1 : 0)
                .animation(.easeOut(duration: 0.3), value: over)
                .allowsHitTesting(false)

            sidebar
            toolbar
            lineNumber
            headline
            sublineView
            morph
            caption
            quietLine
            skipSignInButton
            continueButton
        }
        .frame(width: 1060, height: 680)
        .dropDestination(for: URL.self) { urls, _ in
            guard beat == 3, phase == .idle, let url = urls.first else { return }
            take(url)
        }
        .onDropSessionUpdated { session in
            switch session.phase {
            case .entering, .active: targeted = beat == 3 && phase == .idle
            default: targeted = false
            }
        }
        .task { startBeat(1) }
        .alert("Sign in didn’t finish", isPresented: $signInFailed) {
            Button("Continue Without Signing In") { signedIn() }
            Button("OK", role: .cancel) {}
        } message: {
            Text("Sign in with Apple isn’t available in this local build. You can continue without signing in.")
        }
    }

    // MARK: Sidebar and toolbar (arrive with the folder)

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                FolderIcon(color: Theme.folderHead)
                Text(workspace?.name ?? "").font(.system(size: 13, weight: .semibold))
            }
            .frame(height: 28)
            .padding(.horizontal, 8)
            .modifier(Fall(shown: rowsIn, delay: 0.35, duration: 0.45))

            ForEach(Array(onboardingRows.enumerated()), id: \.element.id) { index, row in
                HStack(spacing: 7) {
                    if row.isDirectory {
                        Chevron(open: row.open)
                        FolderIcon()
                    } else {
                        FileIcon()
                    }
                    Text(row.name).font(.system(size: 13)).lineLimit(1)
                }
                .padding(.leading, row.isDirectory ? 8 + CGFloat(row.depth) * 16 : 8 + 17 + CGFloat(row.depth) * 16)
                .frame(maxWidth: .infinity, minHeight: 28, maxHeight: 28, alignment: .leading)
                .contentShape(RoundedRectangle(cornerRadius: 8))
                .onTapGesture {
                    guard beat == 4, !row.isDirectory, let ref else { return }
                    complete(ref, ask: nil, file: row.url)
                }
                .modifier(Fall(shown: rowsIn, delay: 0.45 + Double(index) * 0.07, duration: 0.5))
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.text)
        .padding(EdgeInsets(top: 52, leading: 10, bottom: 12, trailing: 10))
        .frame(width: 248, height: 680 - 16, alignment: .topLeading)
        .glassEffect(.regular.tint(Color(hex: 0xF4F5F7, opacity: 0.82)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.08), radius: 0.5)
        .shadow(color: .black.opacity(0.06), radius: 12, y: 8)
        .offset(x: 8 + (sidebarIn ? 0 : -290), y: 8)
    }

    private struct Row: Identifiable {
        let url: URL
        let name: String
        let isDirectory: Bool
        let open: Bool
        let depth: Int
        var id: URL { url }
    }

    /// The canvas shows the top level with the first folder open.
    private var onboardingRows: [Row] {
        guard let workspace else { return [] }
        var rows: [Row] = []
        var opened = false
        for node in workspace.tree {
            let open = node.isDirectory && !opened && !(node.children ?? []).isEmpty
            rows.append(Row(url: node.url, name: node.name, isDirectory: node.isDirectory, open: open, depth: 0))
            if open {
                opened = true
                for child in node.children ?? [] {
                    rows.append(Row(url: child.url, name: child.name, isDirectory: child.isDirectory, open: false, depth: 1))
                }
            }
        }
        return Array(rows.prefix(16))
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(workspace?.name ?? "").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                Text("\(workspace?.allFiles.count ?? 0) files · nothing open")
                    .font(.system(size: 11)).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 12)
            ToolbarCapsule(opacity: 0.72)
        }
        .frame(width: 1060 - 276 - 16, height: 38)
        .offset(x: 276, y: 14)
        .opacity(toolbarIn ? 1 : 0)
        .allowsHitTesting(toolbarIn)
    }

    // MARK: Beat 1: the sentence

    private var lineNumber: some View {
        Text("1")
            .font(.system(size: 13, design: .monospaced))
            .foregroundStyle(Theme.secondary)
            .offset(x: 34, y: 270)
            .opacity(beat == 1 ? 1 : 0)
            .animation(.easeOut(duration: 0.4), value: beat)
    }

    private var headlineSize: CGFloat { beat == 1 ? 52 : 34 }
    private var headlineTop: CGFloat { beat == 1 ? 252 : (dropped ? 110 : 150) }

    private var headline: some View {
        Headline(size: headlineSize, beat: beat, deleting: deleting, striking: striking,
                 inserting: inserting, caretOn: caretOn, reduceMotion: reduceMotion)
            .frame(width: 1060)
            .offset(y: headlineTop)
            .opacity(dropped ? 0 : 1)
            .animation(Theme.morph, value: headlineTop)
            .animation(.easeOut(duration: 0.5), value: dropped)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(beat == 1 ? "Code, written for people. Code, written for machines." : "Code, written for machines.")
            .accessibilityAddTraits(.isHeader)
    }

    private var sublineView: some View {
        Text("Silicon is a Mac code editor where the one typing is a model.")
            .font(.system(size: 19))
            .foregroundStyle(Theme.secondary)
            .frame(width: 1060)
            .offset(y: 344 + (subline ? 0 : 10))
            .opacity(beat == 1 && subline ? 1 : 0)
    }

    private var continueTop: CGFloat { beat == 1 ? 404 : 392 }
    private var continueVisible: Bool {
        (beat == 1 && continueShown) || (beat == 2 && signed && ready)
    }
    private var skipVisible: Bool { beat == 2 && !signed }

    private var skipSignInButton: some View {
        Button("Continue without signing in") { signedIn() }
            .buttonStyle(.pill(.quiet, height: 34, font: .system(size: 13, weight: .medium), horizontal: 18))
            .frame(width: 1060)
            .offset(y: 392)
            .opacity(skipVisible ? 1 : 0)
            .allowsHitTesting(skipVisible)
            .animation(.easeOut(duration: 0.3), value: skipVisible)
    }

    private var continueButton: some View {
        Button("Continue") { next() }
            .buttonStyle(.pill(.blue, height: 40, font: .system(size: 15, weight: .medium), horizontal: 24))
            .keyboardShortcut(.defaultAction)
            .frame(width: 1060)
            .offset(y: continueTop + (beat == 1 && !continueShown ? 10 : 0))
            .opacity(continueVisible ? 1 : 0)
            .allowsHitTesting(continueVisible)
            .animation(.easeOut(duration: 0.4), value: continueVisible)
    }

    // MARK: Beat 2 and 3: the key that becomes the input

    private var morphFrame: (x: CGFloat, top: CGFloat, width: CGFloat, height: CGFloat) {
        if !signed { return (530, 250, 264, 50) }
        return dropped ? (658, 296, 560, 60) : (530, 244, 640, 60)
    }

    private var morph: some View {
        let f = morphFrame
        let radius = f.height / 2
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            // The black key.
            shape.fill(Color.black)
                .opacity(signed ? 0 : 1)
                .animation(.easeOut(duration: 0.6), value: signed)
            // The glass field.
            shape.fill(Color.clear)
                .canvasGlass(0.78, in: shape)
                .opacity(signed ? 1 : 0)
                .animation(.easeOut(duration: 0.6), value: signed)

            // Sign in with Apple: Apple's own button, drawn as the canvas's black capsule.
            SignInWithAppleButton(.signIn) { request in
                account.configure(request)
            } onCompletion: { result in
                if account.complete(result) {
                    signedIn()
                } else if case let .failure(error) = result,
                          (error as? ASAuthorizationError)?.code != .canceled {
                    signInFailed = true
                }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(width: 264, height: 50)
            .clipShape(Capsule())
            .opacity(beat == 2 && !signed ? 1 : 0)
            .allowsHitTesting(beat == 2 && !signed)
            .animation(.easeOut(duration: 0.25), value: signed)

            fieldLayer
                .opacity(signed ? 1 : 0)
                .allowsHitTesting(signed)
                .animation(.easeOut(duration: 0.45).delay(signed ? 0.4 : 0), value: signed)
        }
        .frame(width: f.width, height: f.height)
        .clipShape(shape)
        .shadow(color: .black.opacity(signed ? 0.12 : 0), radius: 0.5)
        .shadow(color: .black.opacity(signed ? 0.10 : 0.25), radius: signed ? 18 : 1, y: signed ? 14 : 1)
        .shadow(color: .black.opacity(signed ? 0.05 : 0), radius: 3, y: 2)
        .position(x: f.x, y: f.top + f.height / 2)
        .opacity(beat == 1 ? 0 : 1)
        .allowsHitTesting(beat > 1)
        .animation(Theme.morph, value: signed)
        .animation(Theme.morph, value: dropped)
        .animation(.easeOut(duration: 0.5), value: beat)
    }

    private var fieldLayer: some View {
        HStack(spacing: 10) {
            ModelChip(name: providers.active.chipName)
            TextField("Describe a change to any file", text: $ask,
                      prompt: Text("Describe a change to any file").foregroundStyle(Theme.secondary))
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .foregroundStyle(Theme.text)
                .focused($fieldFocused)
                .onSubmit(send)
            SendButton(size: 38, enabled: true, action: send)
        }
        .padding(.leading, 12)
        .padding(.trailing, 10)
    }

    private var caption: some View {
        let text: String
        var top: CGFloat = 326
        if beat == 2 && !signed {
            text = "No password. Your email can stay hidden."
        } else if beat == 2 {
            text = account.isSignedIn
                ? "Signed in. Apple Intelligence is ready, right on this Mac."
                : "Apple Intelligence is ready, right on this Mac."
            top = 332
        } else if beat == 3 && phase == .idle && !targeted {
            text = "Now give it a place to work. Drag a folder onto this window."; top = 332
        } else {
            text = ""
        }
        return Text(text)
            .font(.system(size: 15))
            .foregroundStyle(Theme.secondary)
            .frame(width: 1060)
            .offset(y: top)
            .opacity(text.isEmpty ? 0 : 1)
            .animation(.easeOut(duration: 0.4), value: text)
            .animation(Theme.morph, value: top)
    }

    private var quietLine: some View {
        Text("Changes land in the file as red and green lines, ready to Keep or Undo.  ⌘K to ask.")
            .font(.system(size: 13))
            .foregroundStyle(Theme.secondary)
            .frame(width: 1060 - 256)
            .offset(x: 256, y: 380)
            .opacity(quietIn ? 1 : 0)
    }

    // MARK: Flow

    private func startBeat(_ n: Int) {
        beat = n
        switch n {
        case 1:
            if reduceMotion {
                deleting = true; striking = true; inserting = true
                subline = true; caretOn = true; continueShown = true
                return
            }
            withAnimation(.easeOut(duration: 0.45).delay(0.8)) { deleting = true }
            withAnimation(.easeOut(duration: 0.45).delay(0.95)) { striking = true }
            withAnimation(.easeOut(duration: 0.65).delay(1.55)) { inserting = true }
            withAnimation(.easeOut(duration: 0.6).delay(2.3)) { subline = true }
            withAnimation(.easeOut(duration: 0.6).delay(2.7)) { continueShown = true }
            Task {
                try? await Task.sleep(for: .seconds(2.4))
                caretOn = true
            }
        case 2:
            phase = account.isSignedIn ? .field : .button
            if account.isSignedIn { ready = true }
        case 3:
            phase = .idle
        default:
            phase = .none
        }
    }

    private func next() {
        switch beat {
        case 1: withAnimation(Theme.morph) { startBeat(2) }
        case 2 where signed && ready: startBeat(3)
        default: break
        }
    }

    private func signedIn() {
        withAnimation(Theme.morph) { phase = .field }
        ready = false
        Task {
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 1.1))
            ready = true
            fieldFocused = true
        }
    }

    /// The folder lands: ring for 750 ms, then the window unfolds, then beat 4 at 2.6 s.
    private func take(_ url: URL) {
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
        guard isDirectory, let newRef = recents.add(url), let root = recents.resolve(newRef) else { return }
        ref = newRef
        targeted = false
        phase = .over
        let delay: (Double) -> Double = { reduceMotion ? 0 : $0 }
        Task {
            try? await Task.sleep(for: .seconds(delay(0.75)))
            workspace = Workspace(root: root)
            recents.update(newRef, fileCount: workspace?.allFiles.count)
            withAnimation(Theme.morph) { phase = .dropped }
            withAnimation(.timingCurve(0.2, 0.9, 0.2, 1, duration: 0.75).delay(delay(0.1))) { sidebarIn = true }
            rowsIn = true
            withAnimation(.easeOut(duration: 0.5).delay(delay(0.7))) { toolbarIn = true }
            try? await Task.sleep(for: .seconds(delay(2.6 - 0.75)))
            beat = 4
            phase = .none
            withAnimation(.easeOut(duration: 0.6).delay(delay(1))) { quietIn = true }
            fieldFocused = true
        }
    }

    private func send() {
        let text = ask.trimmingCharacters(in: .whitespacesAndNewlines)
        if beat == 3, phase == .idle {
            // No folder yet: the field opens the folder panel, the same as dropping one.
            if let url = FolderPicker.choose() { take(url) }
            return
        }
        guard beat == 4, let ref else { return }
        complete(ref, ask: text.isEmpty ? nil : text, file: nil)
    }

    private func complete(_ ref: FolderRef, ask: String?, file: URL?) {
        UserDefaults.standard.set(true, forKey: "onboarding.done")
        finish(ref, ask, file)
    }
}

// MARK: - The sentence that edits itself

private struct Headline: View {
    let size: CGFloat
    let beat: Int
    let deleting: Bool
    let striking: Bool
    let inserting: Bool
    let caretOn: Bool
    let reduceMotion: Bool

    @State private var peopleWidth: CGFloat = 0
    @State private var machinesWidth: CGFloat = 0

    var body: some View {
        let em = size
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text("Code, written for ")

            // "people": red, struck, then folded away.
            word("people", width: $peopleWidth)
                .foregroundStyle(deleting ? Theme.deleteText : Theme.text)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: 0xFF3B30, opacity: deleting ? 0.14 : 0)))
                .overlay(alignment: .leading) {
                    // The strike: 0.055 em thick at 54 % from the top, drawn left to right.
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(Theme.deleteText)
                            .frame(width: max(0, proxy.size.width - 0.16 * em), height: 0.055 * em)
                            .scaleEffect(x: striking ? 1 : 0, y: 1, anchor: .leading)
                            .offset(x: 0.08 * em, y: proxy.size.height * 0.54)
                    }
                }
                .frame(width: beat == 1 ? peopleWidth : 0, alignment: .leading)
                .clipped()
                .opacity(beat == 1 ? 1 : 0)
                .padding(.trailing, beat == 1 ? 0.22 * em : 0)
                .animation(.easeInOut(duration: 0.6).delay(0.1), value: beat)

            // "machines": typed in green, then plain.
            word("machines", width: $machinesWidth)
                .foregroundStyle(beat == 1 ? Theme.addText : Theme.text)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(hex: 0x34C759, opacity: beat == 1 ? 0.17 : 0)))
                .animation(.easeInOut(duration: 0.7).delay(0.3), value: beat)
                .frame(width: inserting ? machinesWidth : 0, alignment: .leading)
                .clipped()
                .opacity(inserting ? 1 : 0)

            Text(".")

            // The caret: 3 pt × 0.86 em, blue, blinking every 1.1 s.
            TimelineView(.periodic(from: .now, by: 0.55)) { context in
                let blinkOff = caretOn && !reduceMotion
                    && Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 1
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent)
                    .frame(width: 3, height: 0.86 * em)
                    .opacity(blinkOff ? 0 : 1)
            }
            .padding(.leading, 5)
            .alignmentGuide(.firstTextBaseline) { d in d.height - 0.08 * em }
            .opacity(beat == 1 ? 1 : 0)
            .frame(width: beat == 1 ? nil : 0)
        }
        .modifier(AnimatedFontSize(size: size))
        .foregroundStyle(Theme.text)
        .lineLimit(1)
        .fixedSize()
    }

    /// A word with the canvas's 0.1 em side padding, measuring its own natural width.
    private func word(_ text: String, width: Binding<CGFloat>) -> some View {
        Text(text)
            .padding(.horizontal, 0.1 * size)
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width.wrappedValue = $0 }
    }
}

/// Animates the headline from 52 pt to 34 pt at real font sizes, so the text stays sharp.
@Animatable
private struct AnimatedFontSize: ViewModifier {
    var size: CGFloat

    func body(content: Content) -> some View {
        content
            .font(.system(size: size, weight: .semibold))
            .tracking(-0.022 * size)
            .lineSpacing(0.12 * size)
    }
}

/// slFall: rows drop 22 pt into place and fade in, one after another.
private struct Fall: ViewModifier {
    let shown: Bool
    let delay: Double
    let duration: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : -22)
            .animation(reduceMotion ? nil : .timingCurve(0.2, 0.9, 0.2, 1, duration: duration).delay(delay), value: shown)
    }
}
