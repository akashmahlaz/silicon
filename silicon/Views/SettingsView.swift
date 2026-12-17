//
//  SettingsView.swift
//  silicon
//
//  Silicon › Settings… (⌘,): General, Providers, Editor and Account, copied from
//  the SettingsTabs and Settings › Providers frames of the design canvas (900 × 640).
//

import AuthenticationServices
import SwiftUI

// MARK: - Pieces the canvas repeats

/// The canvas switch: 38 × 22 track, 18 pt knob.
struct CanvasSwitch: View {
    @Binding var isOn: Bool
    var label: String

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Theme.accent : Color.black.opacity(0.14))
                Circle()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
                    .frame(width: 18, height: 18)
                    .padding(2)
            }
            .frame(width: 38, height: 22)
            .animation(.easeOut(duration: 0.18), value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

/// The canvas segmented control: grey track, the chosen option on a white chip.
struct CanvasSegments<Option: Hashable & Identifiable>: View {
    let options: [Option]
    @Binding var selection: Option
    let title: (Option) -> String
    var height: CGFloat = 24
    var radius: CGFloat = 8

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in
                let on = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.system(size: 12, weight: on && height > 24 ? .medium : .regular))
                        .foregroundStyle(on ? Theme.text : Theme.tertiary)
                        .lineLimit(1)
                        .padding(.horizontal, height > 24 ? 12 : 10)
                        .frame(height: height)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: radius - 2, style: .continuous)
                                    .fill(.white)
                                    .shadow(color: .black.opacity(0.12), radius: 1.5, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.black.opacity(0.06)))
        .animation(.easeOut(duration: 0.15), value: selection)
    }
}

/// A grey grouped card with hairlines between its rows.
private struct GroupCard<Content: View>: View {
    var horizontal: CGFloat = 16
    var vertical: CGFloat = 2
    var radius: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Rectangle().fill(Theme.hairline).frame(height: 0.5) }
                    row
                }
            }
        }
        .padding(.horizontal, horizontal)
        .padding(.vertical, vertical)
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.groupedFill))
    }
}

private struct RowText: View {
    let label: String
    var sub: String = ""
    var subSize: CGFloat = 11.5

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 13)).foregroundStyle(Theme.text)
            if !sub.isEmpty {
                Text(sub).font(.system(size: subSize)).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.secondary)
            .padding(.horizontal, 4)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The ↑↓ marks a pop-up button shows (viewBox 9 × 12 on the canvas).
private struct UpDown: View {
    var body: some View {
        CanvasShape(viewBox: 12) { p in
            p.move(to: CGPoint(x: 1.5, y: 4.5)); p.addLine(to: CGPoint(x: 4.5, y: 1.5)); p.addLine(to: CGPoint(x: 7.5, y: 4.5))
            p.move(to: CGPoint(x: 1.5, y: 7.5)); p.addLine(to: CGPoint(x: 4.5, y: 10.5)); p.addLine(to: CGPoint(x: 7.5, y: 7.5))
        }
        .stroke(Theme.tertiary, style: StrokeStyle(lineWidth: 1.2, lineCap: .round, lineJoin: .round))
        .frame(width: 12, height: 12)
        .frame(width: 9, alignment: .leading)
    }
}

/// The small padlock (viewBox 12).
private struct Lock: View {
    var color: Color = Theme.secondary
    var body: some View {
        ZStack {
            CanvasShape(viewBox: 12) { p in
                p.addRoundedRect(in: CGRect(x: 2, y: 5.5, width: 8, height: 5.5), cornerSize: CGSize(width: 1.2, height: 1.2))
            }.fill(color)
            CanvasShape(viewBox: 12) { p in
                p.move(to: CGPoint(x: 3.8, y: 5.5))
                p.addLine(to: CGPoint(x: 3.8, y: 4))
                p.addArc(center: CGPoint(x: 6, y: 4), radius: 2.2, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addLine(to: CGPoint(x: 8.2, y: 5.5))
            }.stroke(color, lineWidth: 1.2)
        }
        .frame(width: 12, height: 12)
    }
}

private struct SquareButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(symbol)
                .font(.system(size: 16))
                .foregroundStyle(Theme.text)
                .frame(width: 28, height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.black.opacity(0.06)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Tab icons (viewBox 20, stroked at 1.4)

private enum TabIcon {
    static func shape(_ tab: SettingsTab) -> CanvasShape {
        switch tab {
        case .general:
            CanvasShape(viewBox: 20) { p in
                p.addEllipse(in: CGRect(x: 7.2, y: 7.2, width: 5.6, height: 5.6))
                let spokes: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                    (10, 2.5, 10, 4.5), (10, 15.5, 10, 17.5), (2.5, 10, 4.5, 10), (15.5, 10, 17.5, 10),
                    (4.7, 4.7, 6.1, 6.1), (13.9, 13.9, 15.3, 15.3), (4.7, 15.3, 6.1, 13.9), (13.9, 6.1, 15.3, 4.7),
                ]
                for s in spokes {
                    p.move(to: CGPoint(x: s.0, y: s.1)); p.addLine(to: CGPoint(x: s.2, y: s.3))
                }
            }
        case .providers:
            CanvasShape(viewBox: 20) { p in
                p.addLines([CGPoint(x: 10, y: 2.5), CGPoint(x: 11.7, y: 7.1), CGPoint(x: 16.5, y: 9), CGPoint(x: 11.7, y: 10.9),
                            CGPoint(x: 10, y: 15.5), CGPoint(x: 8.3, y: 10.9), CGPoint(x: 3.5, y: 9), CGPoint(x: 8.3, y: 7.1)])
                p.closeSubpath()
            }
        case .editor:
            CanvasShape(viewBox: 20) { p in
                p.move(to: CGPoint(x: 4, y: 4.5)); p.addLine(to: CGPoint(x: 16, y: 4.5))
                p.move(to: CGPoint(x: 4, y: 8.5)); p.addLine(to: CGPoint(x: 16, y: 8.5))
                p.move(to: CGPoint(x: 4, y: 12.5)); p.addLine(to: CGPoint(x: 11, y: 12.5))
                p.addLines([CGPoint(x: 13.5, y: 15.5), CGPoint(x: 16.5, y: 12.5), CGPoint(x: 15, y: 11),
                            CGPoint(x: 12, y: 14), CGPoint(x: 11.5, y: 16)])
                p.closeSubpath()
            }
        case .account:
            CanvasShape(viewBox: 20) { p in
                p.addEllipse(in: CGRect(x: 7, y: 3.5, width: 6, height: 6))
                p.move(to: CGPoint(x: 4, y: 17))
                p.addCurve(to: CGPoint(x: 10, y: 12.5), control1: CGPoint(x: 4.7, y: 14), control2: CGPoint(x: 7.1, y: 12.5))
                p.addCurve(to: CGPoint(x: 16, y: 17), control1: CGPoint(x: 12.9, y: 12.5), control2: CGPoint(x: 15.3, y: 14))
            }
        }
    }
}

extension SettingsTab {
    var title: String {
        switch self {
        case .general: "General"
        case .providers: "Providers"
        case .editor: "Editor"
        case .account: "Account"
        }
    }
}

// MARK: - The window

struct SettingsView: View {
    @AppStorage(SettingsTab.key) private var tabRaw = SettingsTab.general.rawValue
    private var tab: SettingsTab { SettingsTab(rawValue: tabRaw) ?? .general }

    var body: some View {
        VStack(spacing: 0) {
            header
            Group {
                switch tab {
                case .general: GeneralPane()
                case .providers: ProvidersPane()
                case .editor: EditorPane()
                case .account: AccountPane()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(width: 900, height: 640)
        .background(Theme.window)
        .ignoresSafeArea()
    }

    private var header: some View {
        VStack(spacing: 0) {
            Text(tab.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.text)
                .padding(.top, 15)
            HStack(spacing: 4) {
                ForEach(SettingsTab.allCases) { item in
                    let on = item == tab
                    Button {
                        tabRaw = item.rawValue
                    } label: {
                        VStack(spacing: 3) {
                            TabIcon.shape(item)
                                .stroke(on ? Theme.accent : Theme.tertiary,
                                        style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                                .frame(width: 20, height: 20)
                            Text(item.title)
                                .font(.system(size: 11))
                                .foregroundStyle(on ? Theme.accent : Theme.tertiary)
                        }
                        .frame(width: 78, height: 52)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(on ? Color.black.opacity(0.06) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                }
            }
            .padding(.top, 10)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 104)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.black.opacity(0.12)).frame(height: 0.5) }
    }
}

// MARK: - General

private struct GeneralPane: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ProviderStore.self) private var providers

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 0) {
            GroupCard {
                row(RowText(label: "Reopen the last folder", sub: "Otherwise Silicon starts on your recent folders.")) {
                    CanvasSwitch(isOn: $settings.reopenLastFolder, label: "Reopen the last folder")
                }
                row(RowText(label: "Open at login")) {
                    CanvasSwitch(isOn: $settings.openAtLogin, label: "Open at login")
                }
                row(RowText(label: "Tell me when a long change is ready",
                            sub: "A notification when the model finishes and you’re in another app.")) {
                    CanvasSwitch(isOn: $settings.notifyWhenReady, label: "Tell me when a long change is ready")
                }
                row(RowText(label: "Default model", sub: "Used for every new folder.")) {
                    defaultModelMenu
                }
                row(RowText(label: "Saving", sub: "Every edit is saved as you type. Undo goes back through all of it.")) {
                    Text("Always on").font(.system(size: 13)).foregroundStyle(Theme.tertiary)
                }
            }
            Text("Silicon is light only, so the window always matches the onboarding and the code reads the same everywhere.")
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.secondary)
                .padding(.horizontal, 4)
                .padding(.top, 14)
        }
        .padding(.top, 22)
        .padding(.horizontal, 120)
        .padding(.bottom, 24)
    }

    private func row<Trailing: View>(_ text: RowText, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 16) {
            text.padding(.vertical, 8)
            trailing()
        }
        .frame(minHeight: 52)
    }

    private var usable: [Provider] {
        providers.providers.filter { $0.kind == .apple || ($0.enabled && $0.hasKey) }
    }

    private var defaultModelMenu: some View {
        Menu {
            Picker("Default model", selection: Binding(
                get: { providers.defaultID },
                set: { providers.defaultID = $0; providers.activeID = $0 })) {
                ForEach(usable) { provider in
                    Text(provider.chipName).tag(provider.id)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 8) {
                Text(providers.providers.first { $0.id == providers.defaultID }?.chipName ?? "Apple Intelligence")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                UpDown()
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(.white)
                .shadow(color: .black.opacity(0.06), radius: 1, y: 1))
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.black.opacity(0.16), lineWidth: 0.5))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

// MARK: - Editor

private struct EditorPane: View {
    @Environment(AppSettings.self) private var settings
    @State private var selected: Int?
    @State private var adding = false
    @State private var newPattern = ""
    @FocusState private var newFocused: Bool

    var body: some View {
        @Bindable var settings = settings
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(text: "WHAT THE MODEL MAY DO")
                GroupCard(vertical: 4) {
                    power("Change files", options: AppSettings.WriteMode.allCases, selection: $settings.writeMode,
                          title: \.rawValue, note: settings.writeMode.note)
                    power("Run terminal commands", options: AppSettings.RunMode.allCases, selection: $settings.runMode,
                          title: \.rawValue, note: settings.runMode.note)
                    power("Reach the internet", options: AppSettings.WebMode.allCases, selection: $settings.webMode,
                          title: \.rawValue, note: settings.webMode.note)
                }
                SectionTitle(text: "TEXT").padding(.top, 18)
                GroupCard(vertical: 0) {
                    HStack {
                        Text("Font").font(.system(size: 13)).foregroundStyle(Theme.text)
                        Spacer()
                        Text("SF Mono \(Int(settings.fontSize))")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(Theme.tertiary)
                    }
                    .frame(height: 44)
                    HStack {
                        Text("Wrap long lines").font(.system(size: 13)).foregroundStyle(Theme.text)
                        Spacer()
                        Button(settings.wrapLines ? "On" : "Off") { settings.wrapLines.toggle() }
                            .buttonStyle(.plain)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.tertiary)
                            .accessibilityLabel("Wrap long lines")
                            .accessibilityValue(settings.wrapLines ? "On" : "Off")
                    }
                    .frame(height: 44)
                }
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(text: "FILES THE MODEL NEVER OPENS")
                VStack(spacing: 0) {
                    ForEach(Array(settings.blocked.enumerated()), id: \.offset) { index, name in
                        let on = selected == index
                        HStack(spacing: 8) {
                            padlock(on ? .white : Theme.secondary)
                            Text(name)
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundStyle(on ? .white : Theme.text)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? Theme.accent : .clear))
                        .contentShape(Rectangle())
                        .onTapGesture { selected = index }
                    }
                    if adding {
                        HStack(spacing: 8) {
                            padlock(Theme.secondary)
                            TextField("", text: $newPattern, prompt: Text("*.key"))
                                .textFieldStyle(.plain)
                                .font(.system(size: 12.5, design: .monospaced))
                                .focused($newFocused)
                                .autocorrectionDisabled()
                                .onSubmit(commitPattern)
                                .onExitCommand { adding = false; newPattern = "" }
                        }
                        .padding(.horizontal, 8)
                        .frame(height: 32)
                    }
                }
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.groupedFill))

                HStack(spacing: 2) {
                    SquareButton(symbol: "+", label: "Add a file or pattern") {
                        adding = true
                        newPattern = ""
                        newFocused = true
                    }
                    SquareButton(symbol: "−", label: "Remove the selected pattern") {
                        guard let selected, settings.blocked.indices.contains(selected) else { return }
                        settings.blocked.remove(at: selected)
                        self.selected = nil
                    }
                }
                .padding(.top, 8)

                Text("Silicon leaves these out of what it sends, whichever provider you use. Secret files are listed here from the start.")
                    .font(.system(size: 11.5))
                    .lineSpacing(11.5 * 0.45 - 3)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            .frame(width: 270)
        }
        .padding(.top, 20)
        .padding(.horizontal, 64)
        .padding(.bottom, 24)
    }

    private func power<O: Hashable & Identifiable>(_ label: String, options: [O], selection: Binding<O>,
                                                    title: KeyPath<O, String>, note: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text(label).font(.system(size: 13)).foregroundStyle(Theme.text)
                Spacer()
                CanvasSegments(options: options, selection: selection, title: { $0[keyPath: title] })
                    .accessibilityLabel(label)
            }
            Text(note).font(.system(size: 11.5)).foregroundStyle(Theme.secondary)
        }
        .padding(.vertical, 12)
    }

    /// The padlock on each row (viewBox 12 × 14).
    private func padlock(_ color: Color) -> some View {
        ZStack {
            Path { p in
                p.addRoundedRect(in: CGRect(x: 1, y: 6, width: 10, height: 7), cornerSize: CGSize(width: 2, height: 2))
            }.fill(color)
            Path { p in
                p.move(to: CGPoint(x: 3.5, y: 6))
                p.addLine(to: CGPoint(x: 3.5, y: 4))
                p.addArc(center: CGPoint(x: 6, y: 4), radius: 2.5, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                p.addLine(to: CGPoint(x: 8.5, y: 6))
            }.stroke(color, lineWidth: 1.4)
        }
        .frame(width: 12, height: 14)
    }

    private func commitPattern() {
        let pattern = newPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pattern.isEmpty, !settings.blocked.contains(pattern) {
            settings.blocked.append(pattern)
            selected = settings.blocked.count - 1
        }
        adding = false
        newPattern = ""
    }
}

// MARK: - Account

private struct AccountPane: View {
    @Environment(Account.self) private var account
    @State private var confirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                Text(account.initial)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(LinearGradient(colors: [Color(hex: 0x8E8E93), Color(hex: 0x48484A)],
                                                             startPoint: UnitPoint(x: 0.33, y: 0),
                                                             endPoint: UnitPoint(x: 0.67, y: 1))))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text(account.isSignedIn ? (account.name.isEmpty ? "Signed in" : account.name) : "Not signed in")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(subline)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.tertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if account.isSignedIn {
                    Button("Sign Out") { account.signOut() }
                        .buttonStyle(.pill(.white, height: 28, font: .system(size: 13), horizontal: 14))
                } else {
                    SignInWithAppleButton(.signIn) { request in
                        account.configure(request)
                    } onCompletion: { result in
                        account.complete(result)
                    }
                    .signInWithAppleButtonStyle(.black)
                    .frame(width: 150, height: 28)
                    .clipShape(Capsule())
                }
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.groupedFill))

            GroupCard {
                RowText(label: "Your code", sub: "Stays on this Mac. It goes to a provider only when you ask that provider.")
                    .frame(minHeight: 52)
                RowText(label: "Your keys", sub: "In your Keychain, never in Silicon’s files.")
                    .frame(minHeight: 52)
                RowText(label: "Sign in with Apple", sub: "Manage in System Settings › Apple Account › Sign in with Apple.")
                    .frame(minHeight: 52)
            }
            .padding(.top, 16)

            HStack {
                Text("Deleting your account removes it from Silicon. Your folders stay on this Mac.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.secondary)
                Spacer()
                Button("Delete Account…") { confirming = true }
                    .buttonStyle(.plain)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.deleteText)
                    .padding(.horizontal, 14)
                    .frame(height: 28)
                    .contentShape(Capsule())
            }
            .padding(.top, 22)

            if confirming {
                HStack(spacing: 12) {
                    Text("Delete your Silicon account? This can’t be undone.")
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Cancel") { confirming = false }
                        .buttonStyle(.pill(.quiet, height: 28, font: .system(size: 13), horizontal: 14))
                        .keyboardShortcut(.cancelAction)
                    Button {
                        confirming = false
                        account.delete()
                    } label: {
                        Text("Delete")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .frame(height: 28)
                            .background(Capsule().fill(Theme.deleteText))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 14)
                .padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                .cardShadow(ring: 0.14, blur: 30, y: 10, opacity: 0.10)
                .padding(.top, 12)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Delete your Silicon account?")
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: confirming)
        .padding(.top, 26)
        .padding(.horizontal, 150)
        .padding(.bottom, 24)
        .task { await account.refresh() }
    }

    private var subline: String {
        guard account.isSignedIn else { return "Sign in with Apple to use Silicon" }
        return account.emailHidden ? "Signed in with Apple · email hidden with Hide My Email" : "Signed in with Apple"
    }
}

// MARK: - Providers

private struct ProvidersPane: View {
    @Environment(ProviderStore.self) private var store
    @State private var selectedID = "apple"
    @State private var adding = false
    @State private var editingKey = false
    @State private var keyDraft = ""
    @State private var keyVersion = 0
    @State private var models: [String] = []
    @State private var testLabel = "Test connection"
    @State private var ollamaRunning = false

    private var selected: Provider { store.providers.first { $0.id == selectedID } ?? store.apple }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            list.frame(width: 300)
            detail.frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(.top, 20)
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .frame(height: 536)
        .sheet(isPresented: $adding) {
            AddProviderSheet { provider in
                selectedID = provider.id
            }
        }
        .task(id: "\(selectedID)-\(keyVersion)") { await loadModels() }
        .onChange(of: selectedID) {
            editingKey = false
            keyDraft = ""
            testLabel = "Test connection"
        }
    }

    // MARK: List

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    group("On this Mac", [store.apple])
                    group("Providers", store.builtInList)
                    if !store.customList.isEmpty { group("Custom", store.customList) }
                }
                .padding(6)
            }
            .scrollIndicators(.never)
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.groupedFill))

            HStack(spacing: 2) {
                SquareButton(symbol: "+", label: "Add a provider") { adding = true }
                SquareButton(symbol: "−", label: "Remove the selected provider") {
                    guard selected.kind == .custom else { return }
                    store.remove(selected)
                    selectedID = "apple"
                }
                .disabled(selected.kind != .custom)
                .opacity(selected.kind == .custom ? 1 : 0.5)
                Text("Keys are kept in your Keychain.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .padding(.leading, 8)
            }
            .padding(.top, 8)
        }
    }

    private func group(_ title: String, _ items: [Provider]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 8)
                .padding(.horizontal, 10)
                .padding(.bottom, 4)
            ForEach(items) { provider in
                listRow(provider)
            }
        }
    }

    private func listRow(_ provider: Provider) -> some View {
        let on = provider.id == selectedID
        let ready = provider.kind == .apple || provider.hasKey && provider.needsKey || (provider.kind == .ollama && ollamaRunning)
        return Button {
            selectedID = provider.id
        } label: {
            HStack(spacing: 10) {
                ProviderTile(provider: provider, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(provider.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(on ? .white : Theme.text)
                    Text(status(provider))
                        .font(.system(size: 11))
                        .foregroundStyle(on ? Color.white.opacity(0.85) : Theme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Circle()
                    .fill(ready && provider.enabled ? (on ? Color.white : Theme.kept) : .clear)
                    .frame(width: 8, height: 8)
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? Theme.accent : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func status(_ provider: Provider) -> String {
        let isDefault = store.defaultID == provider.id
        switch provider.kind {
        case .apple: return isDefault ? "On this Mac · Default" : "On this Mac"
        case .ollama: return ollamaRunning ? (isDefault ? "Running · Default" : "Running") : "Not running"
        default:
            guard provider.hasKey else { return "Not set up" }
            return isDefault ? "Key in Keychain · Default" : "Key in Keychain"
        }
    }

    // MARK: Detail

    private var detail: some View {
        let provider = selected
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                ProviderTile(provider: provider, size: 48)
                VStack(alignment: .leading, spacing: 0) {
                    Text(provider.name)
                        .font(.system(size: 20, weight: .semibold))
                        .tracking(-0.2)
                        .foregroundStyle(Theme.text)
                    Text(provider.about)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if store.defaultID == provider.id {
                    Text("Default")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.linkPressed)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(Capsule().fill(Theme.accent.opacity(0.10)))
                }
            }
            .padding(.top, 4)
            .padding(.horizontal, 2)

            GroupCard(horizontal: 14, vertical: 0, radius: 12) {
                if provider.kind == .apple { appleFields } else { remoteFields(provider) }
            }

            HStack(spacing: 8) {
                Text(provider.kind == .apple
                     ? "Nothing you write leaves this Mac unless you turn on Private Cloud Compute."
                     : "Silicon talks to this provider directly. No Silicon server in between.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                Spacer(minLength: 0)
                if provider.kind != .apple {
                    Button(testLabel) { Task { await test(provider) } }
                        .buttonStyle(.pill(.quiet, height: 28, font: .system(size: 13), horizontal: 14))
                }
                if store.defaultID != provider.id, provider.kind == .apple || provider.isReady {
                    Button("Use as default") {
                        store.defaultID = provider.id
                        store.activeID = provider.id
                    }
                    .buttonStyle(.pill(.blue, height: 28, font: .system(size: 13, weight: .medium), horizontal: 14))
                }
            }
        }
    }

    private func field<Trailing: View>(_ label: String, help: String = "", @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.system(size: 13)).foregroundStyle(Theme.text)
                if !help.isEmpty {
                    Text(help).font(.system(size: 11)).foregroundStyle(Theme.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.vertical, 8)
        .frame(minHeight: 48)
    }

    @ViewBuilder
    private var appleFields: some View {
        let apple = store.apple
        field("Use for edits", help: "Silicon sends your request and the open file to the model on this Mac.") {
            CanvasSwitch(isOn: Binding(get: { apple.enabled }, set: { var p = apple; p.enabled = $0; store.update(p) }),
                         label: "Use for edits")
        }
        field("Model") {
            Menu {
                Button("On-device") {}
            } label: {
                HStack(spacing: 6) {
                    Text("On-device").font(.system(size: 13)).foregroundStyle(Theme.text)
                    UpDown()
                }
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        field("Allow Private Cloud Compute", help: "Only when a file is too long for this Mac.") {
            CanvasSwitch(isOn: Binding(get: { store.allowPrivateCloudCompute },
                                       set: { store.allowPrivateCloudCompute = $0 }),
                         label: "Allow Private Cloud Compute")
        }
        field("Status") {
            Text(appleStatus.text)
                .font(.system(size: 13, weight: appleStatus.ready ? .medium : .regular))
                .foregroundStyle(appleStatus.ready ? Theme.addText : Theme.secondary)
        }
    }

    private var appleStatus: (text: String, ready: Bool) {
        switch AppleModel.unavailable {
        case nil: ("Ready", true)
        case .appleNotEnabled: ("Turn on Apple Intelligence", false)
        case .appleNotEligible: ("Not available on this Mac", false)
        case .appleNotReady: ("Downloading…", false)
        default: ("Unavailable", false)
        }
    }

    @ViewBuilder
    private func remoteFields(_ provider: Provider) -> some View {
        field("Enabled") {
            CanvasSwitch(isOn: Binding(get: { provider.enabled }, set: { var p = provider; p.enabled = $0; store.update(p) }),
                         label: "Enabled")
        }
        if provider.needsKey {
            field("API key", help: editingKey ? "Press Return to save it in your Keychain"
                  : provider.hasKey ? "Stored in your Keychain" : "Paste a key to load this provider’s models") {
                keyValue(provider)
            }
        }
        if provider.kind == .custom {
            field("Speaks") {
                Menu {
                    Picker("Speaks", selection: Binding(get: { provider.style },
                                                        set: { var p = provider; p.style = $0; store.update(p) })) {
                        ForEach(APIStyle.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } label: {
                    HStack(spacing: 6) {
                        Text(provider.style.rawValue).font(.system(size: 13)).foregroundStyle(Theme.text)
                        UpDown()
                    }
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
            }
        }
        field("Base address", help: provider.kind == .custom ? "Requests go only here" : "") {
            if provider.kind == .custom || provider.kind == .ollama {
                TextField("", text: Binding(get: { provider.baseAddress },
                                            set: { var p = provider; p.baseAddress = $0; store.update(p) }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.tertiary)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    .frame(maxWidth: 300)
            } else {
                Text(provider.baseAddress)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Theme.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 300, alignment: .trailing)
            }
        }
        let canLoad = provider.hasKey
        field("Model", help: canLoad || !provider.model.isEmpty ? "" : "Models load after you add a key") {
            if canLoad {
                Menu {
                    ForEach(models.isEmpty && !provider.model.isEmpty ? [provider.model] : models, id: \.self) { id in
                        Button(id) { var p = provider; p.model = id; store.update(p) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(provider.model.isEmpty ? "Choose a model" : provider.model)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        UpDown()
                    }
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
            } else {
                Text(provider.model.isEmpty ? "None" : provider.model)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.secondary)
            }
        }
    }

    @ViewBuilder
    private func keyValue(_ provider: Provider) -> some View {
        if editingKey {
            SecureField("", text: $keyDraft, prompt: Text("Paste a key"))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .padding(.horizontal, 10)
                .frame(width: 240, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xF2F2F4)))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.black.opacity(0.12), lineWidth: 0.5))
                .onSubmit { saveKey(provider) }
                .onExitCommand { editingKey = false; keyDraft = "" }
        } else if provider.hasKey {
            Button {
                editingKey = true
            } label: {
                HStack(spacing: 6) {
                    Lock()
                    Text("••••••••••••••••" + String((Keychain.get(provider.keychainAccount) ?? "").suffix(4)))
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(Theme.text)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("API key stored in your Keychain. Replace it")
        } else {
            Button("Add key…") { editingKey = true }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Theme.link)
        }
    }

    private func saveKey(_ provider: Provider) {
        let key = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        keyDraft = ""
        editingKey = false
        guard !key.isEmpty else { return }
        Keychain.set(key, for: provider.keychainAccount)
        if !provider.enabled {
            var p = provider
            p.enabled = true
            store.update(p)
        }
        keyVersion += 1
    }

    // MARK: Network

    private func loadModels() async {
        let provider = selected
        if store.builtInList.contains(where: { $0.kind == .ollama }), let ollama = store.builtInList.first(where: { $0.kind == .ollama }) {
            ollamaRunning = !(await RemoteModel.models(ollama, key: nil)).isEmpty
        }
        guard provider.kind != .apple, provider.hasKey else {
            models = []
            return
        }
        let key = provider.needsKey ? Keychain.get(provider.keychainAccount) : nil
        models = await RemoteModel.models(provider, key: key)
    }

    private func test(_ provider: Provider) async {
        if provider.needsKey, !provider.hasKey {
            testLabel = "Add a key first"
            return
        }
        if provider.model.isEmpty {
            testLabel = "Choose a model first"
            return
        }
        testLabel = "Testing…"
        let key = provider.needsKey ? Keychain.get(provider.keychainAccount) : nil
        if await RemoteModel.test(provider, key: key) != nil {
            testLabel = "Couldn’t connect"
        } else {
            testLabel = "Connected ✓"
        }
    }
}

/// The rounded letter tile in the provider list; the sparkle on black for Apple.
struct ProviderTile: View {
    let provider: Provider
    var size: CGFloat = 28

    var body: some View {
        let colors = provider.tileColors
        ZStack {
            RoundedRectangle(cornerRadius: size * (size > 40 ? 12.0 / 48 : 8.0 / 28), style: .continuous)
                .fill(colors.background)
            if provider.kind == .apple {
                Glyph.sparkle.fill(.white).frame(width: size * (size > 40 ? 0.5 : 15.0 / 28), height: size * (size > 40 ? 0.5 : 15.0 / 28))
            } else {
                Text(provider.tileLetter)
                    .font(.system(size: size > 40 ? 20 : 13, weight: .semibold))
                    .foregroundStyle(colors.foreground)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Add a custom provider

private struct AddProviderSheet: View {
    let added: (Provider) -> Void

    @Environment(ProviderStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var address = ""
    @State private var style: APIStyle = .openAI
    @State private var key = ""
    @State private var model = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Add a custom provider")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.text)
            Text("Any server that speaks the OpenAI or Anthropic API.")
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 12) {
                labeled("Name") { input(TextField("", text: $name, prompt: Text("Company gateway"))) }
                labeled("Base address") {
                    input(TextField("", text: $address, prompt: Text("https://ai.example.com/v1")), mono: true)
                }
                labeled("Speaks") {
                    CanvasSegments(options: APIStyle.allCases, selection: $style, title: \.rawValue, height: 26, radius: 9)
                        .accessibilityLabel("API format")
                }
                labeled("API key") { input(SecureField("", text: $key, prompt: Text("Paste a key"))) }
                labeled("Model ID") { input(TextField("", text: $model, prompt: Text("coder-large")), mono: true) }
            }
            .padding(.top, 18)

            HStack(alignment: .top, spacing: 6) {
                Lock().padding(.top, 1)
                Text("The key goes into your Keychain and is only ever sent to this address.")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 122)
            .padding(.top, 14)

            HStack(spacing: 8) {
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.pill(.quiet, height: 30, font: .system(size: 13), horizontal: 16))
                    .keyboardShortcut(.cancelAction)
                Button("Add Provider", action: add)
                    .buttonStyle(.pill(.blue, height: 30, font: .system(size: 13, weight: .medium), horizontal: 16))
                    .keyboardShortcut(.defaultAction)
                    .disabled(URL(string: address.trimmingCharacters(in: .whitespaces))?.scheme == nil)
            }
            .padding(.top, 22)
        }
        .padding(24)
        .frame(width: 500)
        .background(Theme.window)
    }

    private func labeled<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(Theme.text)
                .frame(width: 110, alignment: .trailing)
            content()
        }
    }

    private func input<Field: View>(_ field: Field, mono: Bool = false) -> some View {
        field
            .textFieldStyle(.plain)
            .font(mono ? .system(size: 12, design: .monospaced) : .system(size: 13))
            .autocorrectionDisabled()
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xF2F2F4)))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.black.opacity(0.12), lineWidth: 0.5))
    }

    private func add() {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let provider = store.addCustom(name: title.isEmpty ? "New provider" : title,
                                       baseAddress: address.trimmingCharacters(in: .whitespacesAndNewlines),
                                       style: style, key: key, model: model.trimmingCharacters(in: .whitespacesAndNewlines))
        key = ""
        added(provider)
        dismiss()
    }
}
