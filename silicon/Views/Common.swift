//
//  Common.swift
//  silicon
//
//  Small pieces shared by every screen: the window reader, the glass surfaces,
//  the key caps, the pill buttons and the toast.
//

import SwiftUI
import AppKit

// MARK: - Window

/// Hands the hosting NSWindow to SwiftUI, so one window can resize itself
/// from onboarding (1060×680) to Open Folder (960×608) to the folder window (1280×800).
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: ReaderView, context: Context) {
        nsView.onWindow = onWindow
    }

    final class ReaderView: NSView {
        var onWindow: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow?(window) }
        }
    }
}

extension NSWindow {
    /// Resizes the content to `size`, keeping the window's top-left corner where it is.
    func resizeContent(to size: CGSize, animate: Bool) {
        var target = frameRect(forContentRect: NSRect(origin: .zero, size: size))
        target.origin.x = frame.minX
        target.origin.y = frame.maxY - target.height
        if let screen = screen?.visibleFrame {
            target.origin.x = min(max(target.origin.x, screen.minX), max(screen.minX, screen.maxX - target.width))
            target.origin.y = max(target.origin.y, screen.minY)
        }
        setFrame(target, display: true, animate: animate)
    }
}

// MARK: - Surfaces

extension View {
    /// The canvas's frosted white surfaces (toolbar capsule, prompt field, menus),
    /// drawn with Liquid Glass tinted to the canvas's white.
    func canvasGlass<S: Shape>(_ opacity: Double, in shape: S) -> some View {
        glassEffect(.regular.tint(.white.opacity(opacity)), in: shape)
    }

    /// Canvas card shadow: `0 0 0 .5px rgba(0,0,0,.12), 0 18px 44px rgba(0,0,0,.12)`.
    func cardShadow(ring: Double = 0.12, blur: CGFloat = 44, y: CGFloat = 18, opacity: Double = 0.12) -> some View {
        self
            .shadow(color: .black.opacity(ring), radius: 0.5)
            .shadow(color: .black.opacity(opacity), radius: blur / 2, y: y)
    }
}

/// The 0.5 pt ring every canvas card draws around itself.
struct HairlineRing<S: InsettableShape>: View {
    let shape: S
    var opacity = 0.12
    var body: some View {
        shape.strokeBorder(.black.opacity(opacity), lineWidth: 0.5)
    }
}

// MARK: - Key caps and buttons

/// "⌘ ." beside Stop, "⌘ J" beside Hide.
struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(Theme.tertiary)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(0.9)))
            .overlay(HairlineRing(shape: RoundedRectangle(cornerRadius: 6, style: .continuous), opacity: 0.10))
    }
}

/// Canvas pill buttons: blue (Keep, Continue, Open Folder…) or quiet grey (Undo, Not Now).
struct PillButtonStyle: ButtonStyle {
    enum Kind { case blue, quiet, white }
    var kind: Kind = .blue
    var height: CGFloat = 26
    var font: Font = .system(size: 12, weight: .semibold)
    var horizontal: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(kind == .blue ? Color.white : Theme.text)
            .padding(.horizontal, horizontal)
            .frame(height: height)
            .background(Capsule().fill(fill(pressed: configuration.isPressed)))
            .overlay {
                if kind == .white { Capsule().strokeBorder(.black.opacity(0.12), lineWidth: 0.5) }
            }
            .contentShape(Capsule())
    }

    private func fill(pressed: Bool) -> Color {
        switch kind {
        case .blue: pressed ? Color(hex: 0x0062C4) : Theme.accent
        case .quiet: .black.opacity(pressed ? 0.10 : 0.06)
        case .white: pressed ? Color(hex: 0xF2F2F4) : .white
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static func pill(_ kind: PillButtonStyle.Kind = .blue, height: CGFloat = 26,
                     font: Font = .system(size: 12, weight: .semibold), horizontal: CGFloat = 14) -> PillButtonStyle {
        PillButtonStyle(kind: kind, height: height, font: font, horizontal: horizontal)
    }
}

/// The "Apple Intelligence" chip in the prompt field.
struct ModelChip: View {
    let name: String
    var height: CGFloat = 34
    var fontSize: CGFloat = 13
    var sparkle: CGFloat = 14

    var body: some View {
        HStack(spacing: 6) {
            SparkleIcon(size: sparkle)
            Text(name).font(.system(size: fontSize, weight: .medium)).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, height == 34 ? 12 : 11)
        .frame(height: height)
        .background(Capsule().fill(.black.opacity(0.05)))
    }
}

// MARK: - Toast

/// "Moved WeatherCard.swift to the Trash" with Undo, gone after 4 seconds.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    var undo: (() -> Void)?

    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

struct ToastView: View {
    let toast: Toast
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text(toast.message)
                .font(.system(size: 13))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
            if let undo = toast.undo {
                Button { undo(); dismiss() } label: {
                    Text("Undo")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Capsule().fill(.black.opacity(0.06)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, toast.undo == nil ? 18 : 8)
        .frame(height: 44)
        .canvasGlass(0.9, in: Capsule())
        .overlay { HairlineRing(shape: Capsule(), opacity: 0.12) }
        .shadow(color: .black.opacity(0.14), radius: 15, y: 10)
        .task(id: toast.id) {
            try? await Task.sleep(for: .seconds(4))
            dismiss()
        }
    }
}

// MARK: - Folder picker

enum FolderPicker {
    /// The system open panel, set to "Choose one folder" as the canvas shows.
    static func choose() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.message = "Choose one folder"
        panel.prompt = "Open"
        return panel.runModal() == .OK ? panel.url : nil
    }
}
