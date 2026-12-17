//
//  Prompt.swift
//  silicon
//
//  The prompt in its three places: centred in an empty window, docked at the
//  bottom of an open file, and turned into the working capsule while the model
//  reads and writes. Plus the card that sits above it when an ask can't go.
//

import SwiftUI

// MARK: - Centred, nothing open

struct CenterPrompt: View {
    let folderName: String
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    let send: () -> Void

    @Environment(ProviderStore.self) private var providers

    var body: some View {
        VStack(spacing: 18) {
            Text(folderName)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)

            HStack(spacing: 10) {
                ModelChip(name: providers.active.chipName)
                TextField("Describe a change", text: $text,
                          prompt: Text("Describe a change to any file").foregroundStyle(Theme.secondary))
                    .textFieldStyle(.plain)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.text)
                    .focused(focused)
                    .onSubmit(send)
                SendButton(size: 38, enabled: !trimmed.isEmpty, action: send)
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .frame(width: 620, height: 60)
            .canvasGlass(0.8, in: Capsule())
            .overlay { HairlineRing(shape: Capsule(), opacity: 0.12) }
            .fieldShadow()

            Text(footer)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
        }
        .padding(.bottom, 40)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var footer: String {
        let where_ = providers.active.kind == .apple ? "Runs on this Mac." : "Sends to \(providers.active.name)."
        return "\(where_) Changes land in the file as lines to Keep or Undo.  ⌘K to ask."
    }
}

// MARK: - Docked, a file open

/// 640 by 56 at the bottom of the file. Turns into the working capsule while the
/// model runs, and holds the ask that didn't go when a problem card is up.
struct DockedPrompt: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding
    let placeholder: String
    let session: EditSession
    let send: () -> Void
    let stop: () -> Void
    /// Shows "⌘ J Terminal" between the field and Send.
    var terminal: (() -> Void)? = nil

    @Environment(ProviderStore.self) private var providers
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let running = session.isRunning
        ZStack {
            // The soft glow, then the crisp ring, both spinning while the model works.
            SpinningGradient(reduceMotion: reduceMotion)
                .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
                .padding(-8)
                .blur(radius: 16)
                .opacity(running ? 0.5 : 0)
            SpinningGradient(reduceMotion: reduceMotion)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .opacity(running ? 1 : 0)

            ZStack {
                if running {
                    WorkingContent(session: session, stop: stop)
                        .transition(.opacity)
                } else if let problem = session.problem {
                    HeldAsk(ask: session.asked, problem: problem)
                } else {
                    idle
                        .transition(.opacity.combined(with: .offset(y: 4)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .canvasGlass(session.problem == nil ? 0.94 : 0.97,
                         in: RoundedRectangle(cornerRadius: 26.5, style: .continuous))
            .overlay { HairlineRing(shape: RoundedRectangle(cornerRadius: 26.5, style: .continuous), opacity: 0.10) }
            .shadow(color: .black.opacity(0.10), radius: 18, y: 14)
            .padding(1.5)
        }
        .frame(width: 640, height: 56)
        .animation(.easeOut(duration: 0.6), value: running)
    }

    private var idle: some View {
        HStack(spacing: 10) {
            ModelChip(name: providers.active.chipName, height: 32, fontSize: 12, sparkle: 13)
            TextField("Ask for a change", text: $text,
                      prompt: Text(placeholder).foregroundStyle(Theme.secondary))
                .textFieldStyle(.plain)
                .font(.system(size: 15))
                .foregroundStyle(Theme.text)
                .focused(focused)
                .onSubmit(send)
            if let terminal {
                Button(action: terminal) {
                    HStack(spacing: 6) {
                        Text("⌘ J")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 6)
                            .frame(height: 20)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white))
                            .overlay(HairlineRing(shape: RoundedRectangle(cornerRadius: 6, style: .continuous), opacity: 0.16))
                            .shadow(color: .black.opacity(0.06), radius: 0.5, y: 1)
                        Text("Terminal")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.tertiary)
                    }
                    .padding(.horizontal, 8)
                    .frame(height: 28)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open the terminal")
            }
            SendButton(size: 36, enabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, action: send)
        }
        .padding(.leading, terminal == nil ? 10 : 9.5)
        .padding(.trailing, 8)
    }
}

/// The conic Apple Intelligence gradient, turning once every 2.6 seconds.
private struct SpinningGradient: View {
    let reduceMotion: Bool

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.6) / 2.6
            AngularGradient(colors: Theme.intelligence + [Theme.intelligence[0]], center: .center)
                .frame(width: 760, height: 760)
                .rotationEffect(.degrees(reduceMotion ? 0 : turn * 360))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// “Check the HTTP status before decoding”, Reading WeatherClient.swift, line 7, 2.1 s, Stop ⌘ .
private struct WorkingContent: View {
    let session: EditSession
    let stop: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            TimelineView(.animation(paused: reduceMotion)) { context in
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8
                let wave = (1 - cos(phase * 2 * .pi)) / 2   // 0 → 1 → 0, ease-in-out
                GradientSparkle(size: 18)
                    .rotationEffect(.degrees(reduceMotion ? 0 : 90 * wave))
                    .scaleEffect(reduceMotion ? 1 : 1 - 0.18 * wave)
            }
            .frame(width: 34, height: 34)
            .background(Circle().fill(.black.opacity(0.04)))

            VStack(alignment: .leading, spacing: 1) {
                Text("“\(session.asked)”")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                (Text(session.verb).fontWeight(.semibold).foregroundStyle(Theme.text)
                    + Text("\u{00A0} \(session.detail)").foregroundStyle(Theme.tertiary))
                    .font(.system(size: 12))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TimelineView(.periodic(from: .now, by: 0.1)) { context in
                let seconds = session.startedAt.map { context.date.timeIntervalSince($0) } ?? 0
                Text(String(format: "%.1f s", seconds))
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }

            Button(action: stop) {
                HStack(spacing: 7) {
                    RoundedRectangle(cornerRadius: 2).fill(Theme.text).frame(width: 8, height: 8)
                        .frame(width: 10, height: 10)
                    Text("Stop").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
                    KeyCap(text: "⌘ .")
                }
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .frame(height: 34)
                .background(Capsule().fill(.black.opacity(0.06)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop")
        }
        .padding(.leading, 10)
        .padding(.trailing, 9)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(.black.opacity(0.05))
                    Capsule()
                        .fill(LinearGradient(colors: Array(Theme.intelligence.prefix(3)), startPoint: .leading, endPoint: .trailing))
                        .frame(width: proxy.size.width * session.progress)
                        .animation(.linear(duration: 0.1), value: session.progress)
                }
            }
            .frame(height: 2)
            .padding(.horizontal, 28)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
    }
}

/// The ask that didn't go: a status dot, the words, "Not sent", a grey send button.
private struct HeldAsk: View {
    let ask: String
    let problem: Problem

    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(problem.dot).frame(width: 8, height: 8)
            Text(ask)
                .font(.system(size: 14))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(problem.state)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondary)
            SendButton(size: 38, enabled: false) {}
                .disabled(true)
        }
        .padding(.leading, 16)
        .padding(.trailing, 9)
    }
}

// MARK: - Problem card

struct ProblemCard: View {
    let problem: Problem
    let resolution: EditSession.Resolution
    let first: () -> Void
    let second: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch resolution {
            case .none: self.open
            case .done:
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white, Theme.addText)
                    Text(problem.done).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                }
            case .later:
                Text(problem.later).font(.system(size: 13)).foregroundStyle(Theme.tertiary)
            }
        }
        .padding(.top, 18)
        .padding(.horizontal, 18)
        .padding(.bottom, 16)
        .frame(width: 640, alignment: .leading)
        .canvasGlass(0.92, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay { HairlineRing(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), opacity: 0.12) }
        .shadow(color: .black.opacity(0.14), radius: 24, y: 18)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private var open: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: problem.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(problem.ink)
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(problem.iconBackground))
                VStack(alignment: .leading, spacing: 0) {
                    Text(problem.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(problem.body)
                        .font(.system(size: 13))
                        .lineSpacing(13 * 0.45 - 3)
                        .foregroundStyle(Theme.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 4)
                    if problem.progress {
                        HStack(spacing: 10) {
                            DownloadBar(reduceMotion: reduceMotion)
                            Text("macOS is downloading it")
                                .font(.system(size: 12))
                                .foregroundStyle(Theme.secondary)
                        }
                        .padding(.top, 12)
                    }
                    if let code = problem.code {
                        Text(code)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(Theme.tertiary)
                            .padding(.horizontal, 10)
                            .frame(height: 24)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.groupedFill))
                            .padding(.top, 10)
                    }
                }
            }
            HStack(spacing: 8) {
                Text(problem.foot)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(problem.second, action: second)
                    .buttonStyle(.pill(.quiet, height: 30, font: .system(size: 13), horizontal: 14))
                    .keyboardShortcut(.cancelAction)
                Button(problem.first, action: first)
                    .buttonStyle(.pill(.blue, height: 30, font: .system(size: 13, weight: .semibold), horizontal: 16))
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 14)
        }
    }
}

/// An indeterminate bar: 40% of the gradient sliding across, as macOS downloads the model.
private struct DownloadBar: View {
    let reduceMotion: Bool

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(paused: reduceMotion)) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
                let width = proxy.size.width * 0.4
                Capsule()
                    .fill(LinearGradient(colors: Theme.intelligence, startPoint: .leading, endPoint: .trailing))
                    .frame(width: width, height: 4)
                    .offset(x: reduceMotion ? 0 : -width + t * (proxy.size.width + width))
            }
        }
        .frame(height: 4)
        .background(Capsule().fill(.black.opacity(0.08)))
        .clipShape(Capsule())
        .accessibilityLabel("Downloading the model")
    }
}
