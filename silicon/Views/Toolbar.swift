//
//  Toolbar.swift
//  silicon
//
//  The capsule at the top right of the window: the model button, the gear, and
//  the model menu that drops from it. Sizes and words are the canvas's.
//

import SwiftUI

struct ToolbarCapsule: View {
    /// White fill strength: 0.72 while onboarding assembles the window, 0.74 after.
    var opacity: Double = 0.74
    /// Nil hides the terminal button (onboarding). True draws it blue, as on the canvas.
    var terminalOpen: Bool? = nil
    var toggleTerminal: () -> Void = {}

    @Environment(ProviderStore.self) private var providers
    @Environment(\.openSettings) private var openSettings
    @State private var menuOpen = false

    var body: some View {
        HStack(spacing: 2) {
            Button { withAnimation(.easeOut(duration: 0.18)) { menuOpen.toggle() } } label: {
                HStack(spacing: 6) {
                    SparkleIcon(size: 14)
                    Text(providers.active.chipName)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.text)
                    Glyph.chevronDown
                        .stroke(Theme.text, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
                        .frame(width: 9, height: 9)
                }
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(Capsule().fill(.black.opacity(menuOpen ? 0.07 : 0)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Model: \(providers.active.chipName)")

            if let terminalOpen {
                Button(action: toggleTerminal) {
                    TerminalGlyph(color: terminalOpen ? .white : Theme.text)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(terminalOpen ? Theme.accent : .clear))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Terminal, Command J")
                .accessibilityAddTraits(terminalOpen ? .isSelected : [])
            }

            Button { openSettings() } label: {
                GearIcon()
                    .frame(width: 30, height: 30)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 4)
        .frame(height: 36)
        .canvasGlass(opacity, in: Capsule())
        .overlay { HairlineRing(shape: Capsule(), opacity: 0.10) }
        .shadow(color: .black.opacity(0.07), radius: 8, y: 6)
        .overlay(alignment: .topTrailing) {
            if menuOpen {
                ZStack(alignment: .topTrailing) {
                    // A click anywhere else closes the menu, as a menu does.
                    Color.clear
                        .frame(width: 6000, height: 6000)
                        .contentShape(Rectangle())
                        .onTapGesture { close() }
                    ModelMenu(close: close, addProvider: { close(); openSettings() })
                        .offset(y: 44)
                        .transition(.scale(scale: 0.96, anchor: .topTrailing).combined(with: .opacity))
                }
            }
        }
        .onExitCommand { if menuOpen { close() } }
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.18)) { menuOpen = false }
    }
}

/// "On this Mac", then the providers that are turned on, then "Add a provider…".
struct ModelMenu: View {
    let close: () -> Void
    let addProvider: () -> Void
    @Environment(ProviderStore.self) private var providers

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header("On this Mac", top: 6)
            row(providers.apple)
            let others = providers.providers.filter { $0.kind != .apple && $0.enabled }
            if !others.isEmpty {
                header("Providers", top: 8)
                ForEach(others) { row($0) }
            }
            Rectangle().fill(.black.opacity(0.12)).frame(height: 0.5)
                .padding(.vertical, 6).padding(.horizontal, 10)
            Button(action: addProvider) {
                HStack(spacing: 8) {
                    Color.clear.frame(width: 14)
                    Text("Add a provider…").foregroundStyle(Theme.text)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10)
                .frame(height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(MenuRowStyle(selected: false))
        }
        .font(.system(size: 13))
        .padding(6)
        .frame(width: 268)
        .canvasGlass(0.86, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { HairlineRing(shape: RoundedRectangle(cornerRadius: 16, style: .continuous), opacity: 0.12) }
        .shadow(color: .black.opacity(0.16), radius: 22, y: 18)
    }

    private func header(_ text: String, top: CGFloat) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Theme.secondary)
            .padding(.top, top).padding(.bottom, 4).padding(.horizontal, 10)
    }

    private func row(_ provider: Provider) -> some View {
        let selected = provider.id == providers.activeID
        let caption: String = provider.id == providers.defaultID ? "Default"
            : (provider.kind == .apple ? "" : provider.menuCaption)
        return Button {
            providers.activeID = provider.id
            close()
        } label: {
            HStack(spacing: 8) {
                Text(selected ? "✓" : "").frame(width: 14, alignment: .leading)
                Text(provider.chipName).lineLimit(1)
                Spacer(minLength: 8)
                Text(caption)
                    .foregroundStyle(selected ? .white.opacity(0.85) : Theme.secondary)
            }
            .foregroundStyle(selected ? .white : Theme.text)
            .padding(.horizontal, 10)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowStyle(selected: selected))
    }
}

/// A menu row: blue when chosen or hovered, as macOS menus highlight.
struct MenuRowStyle: ButtonStyle {
    var selected: Bool
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selected ? Theme.accent : (hovering ? .black.opacity(0.05) : .clear)))
            .onHover { hovering = $0 }
    }
}

/// The terminal button's glyph: a rounded window with a prompt chevron and a cursor line.
struct TerminalGlyph: View {
    var color: Color = Theme.text
    var body: some View {
        Canvas { context, size in
            let s = size.width / 16
            let frame = Path(roundedRect: CGRect(x: 1.5 * s, y: 2.5 * s, width: 13 * s, height: 11 * s),
                             cornerRadius: 2.5 * s, style: .continuous)
            var prompt = Path()
            prompt.move(to: CGPoint(x: 4.5 * s, y: 6 * s))
            prompt.addLine(to: CGPoint(x: 6.5 * s, y: 8 * s))
            prompt.addLine(to: CGPoint(x: 4.5 * s, y: 10 * s))
            prompt.move(to: CGPoint(x: 8.5 * s, y: 10.5 * s))
            prompt.addLine(to: CGPoint(x: 11.5 * s, y: 10.5 * s))
            let style = StrokeStyle(lineWidth: 1.3 * s, lineCap: .round, lineJoin: .round)
            context.stroke(frame, with: .color(color), style: style)
            context.stroke(prompt, with: .color(color), style: style)
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}
