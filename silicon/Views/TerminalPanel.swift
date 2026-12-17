//
//  TerminalPanel.swift
//  silicon
//
//  ⌘J: the prompt capsule grows into a terminal across the bottom of the window.
//  One tab, the folder's zsh. An error line offers to ask the model about it.
//

import SwiftUI

struct TerminalPanel: View {
    let terminal: Terminal
    let folderName: String
    let modelName: String
    let hide: () -> Void
    /// "Ask Apple Intelligence" on a failed command.
    let ask: (String) -> Void

    @State private var line = ""
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            header
            output
            input
        }
        .overlay(alignment: .top) {
            Capsule()
                .fill(.black.opacity(0.16))
                .frame(width: 36, height: 4)
                .padding(.top, 6)
                .accessibilityHidden(true)
        }
        .onAppear { focused = true }
        .onExitCommand(perform: hide)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Terminal")
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                HStack(spacing: 7) {
                    if terminal.isRunning {
                        RunningDot(reduceMotion: reduceMotion)
                    }
                    Text(folderName).fontWeight(.semibold)
                    Text("zsh").foregroundStyle(Theme.secondary)
                }
                .font(.system(size: 12))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Capsule().fill(.white))
                .overlay(HairlineRing(shape: Capsule(), opacity: 0.10))
                .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                .accessibilityAddTraits(.isSelected)

                Text("+")
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.tertiary)
                    .frame(width: 26, height: 26)
                    .accessibilityHidden(true)
            }
            .padding(2)
            .frame(height: 30)
            .background(Capsule().fill(.black.opacity(0.05)))

            Text(terminal.displayPath)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
                .lineLimit(1)
                .truncationMode(.head)

            Spacer(minLength: 0)

            Button(action: hide) {
                HStack(spacing: 6) {
                    Text("Hide")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.text)
                    Text("⌘ J")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiary)
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white))
                        .overlay(HairlineRing(shape: RoundedRectangle(cornerRadius: 6, style: .continuous), opacity: 0.16))
                }
                .padding(.leading, 12)
                .padding(.trailing, 6)
                .frame(height: 28)
                .background(Capsule().fill(.black.opacity(0.05)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide the terminal")
        }
        .padding(.top, 6)
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .frame(height: 46)
    }

    // MARK: Output

    private var output: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    ForEach(terminal.lines) { item in
                        row(item).id(item.id)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 6)
            }
            .defaultScrollAnchor(.bottom)
            .scrollIndicators(.automatic)
            .onChange(of: terminal.lines.count) {
                if let last = terminal.lines.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
        }
        .padding(.top, 4)
        .font(.system(size: 12.5, design: .monospaced))
        .accessibilityLabel("Terminal output")
    }

    @ViewBuilder
    private func row(_ item: Terminal.Line) -> some View {
        HStack(spacing: 0) {
            switch item.kind {
            case .command:
                Text("\(folderName) % ").foregroundStyle(Theme.secondary)
                Text(item.text).fontWeight(.medium).foregroundStyle(Theme.text)
            case .output:
                Text(item.text.isEmpty ? " " : item.text).foregroundStyle(Theme.text)
            case .error:
                Text(item.text).foregroundStyle(Theme.deleteText)
                if item.id == lastErrorID, let command = item.command {
                    Button { ask(command) } label: {
                        HStack(spacing: 5) {
                            SparkleIcon(size: 10, color: Theme.linkPressed)
                            Text("Ask \(modelName)")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Theme.linkPressed)
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(Capsule().fill(Theme.accent.opacity(0.10)))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 12)
                }
            }
        }
        .lineLimit(1)
        .textSelection(.enabled)
        .frame(minHeight: 20, alignment: .leading)
    }

    /// Only the newest failure offers to ask about it.
    private var lastErrorID: UUID? {
        terminal.lines.last(where: { $0.kind == .error })?.id
    }

    // MARK: Input

    private var input: some View {
        HStack(spacing: 0) {
            Text("\(folderName) % ")
                .foregroundStyle(Theme.secondary)
                .accessibilityHidden(true)
            TextField("Command", text: $line,
                      prompt: Text("Run a command, try swift test").foregroundStyle(Theme.secondary))
                .textFieldStyle(.plain)
                .foregroundStyle(Theme.text)
                .tint(Theme.accent)
                .focused($focused)
                .autocorrectionDisabled()
                .onSubmit {
                    terminal.run(line)
                    line = ""
                }
                .onKeyPress(.upArrow) {
                    if let previous = terminal.previous(before: line) { line = previous }
                    return .handled
                }
            Text("Return to run")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
        }
        .background {
            // ⌃C stops the running command, as in any terminal.
            if terminal.isRunning {
                Button("Interrupt", action: terminal.interrupt)
                    .keyboardShortcut("c", modifiers: .control)
                    .hidden()
            }
        }
        .font(.system(size: 12.5, design: .monospaced))
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .frame(height: 46)
        .overlay(alignment: .top) { Rectangle().fill(.black.opacity(0.10)).frame(height: 0.5) }
    }
}

/// The tab's blue dot while a command runs.
private struct RunningDot: View {
    let reduceMotion: Bool
    @State private var on = false
    var body: some View {
        Circle()
            .fill(Theme.accent)
            .frame(width: 6, height: 6)
            .opacity(on ? 1 : 0.35)
            .onAppear {
                guard !reduceMotion else { on = true; return }
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { on = true }
            }
            .accessibilityLabel("Running")
    }
}
