//
//  Icons.swift
//  silicon
//
//  The small glyphs drawn on the design canvas, traced from its SVG paths
//  so they match exactly: the sparkle, folder, file, chevrons, gear and send arrow.
//

import SwiftUI

/// Draws a path written in a design's viewBox, scaled to the frame it is given.
struct CanvasShape: Shape {
    let viewBox: CGFloat
    let build: (inout Path) -> Void

    func path(in rect: CGRect) -> Path {
        var path = Path()
        build(&path)
        let scale = min(rect.width, rect.height) / viewBox
        return path.applying(CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

enum Glyph {
    /// The four-point sparkle with a small one below it (viewBox 16).
    static let sparkle = CanvasShape(viewBox: 16) { p in
        p.addLines([CGPoint(x: 8, y: 1.5), CGPoint(x: 9.3, y: 5.1), CGPoint(x: 13, y: 6.5), CGPoint(x: 9.3, y: 7.9),
                    CGPoint(x: 8, y: 11.5), CGPoint(x: 6.7, y: 7.9), CGPoint(x: 3, y: 6.5), CGPoint(x: 6.7, y: 5.1)])
        p.closeSubpath()
        p.addLines([CGPoint(x: 12.5, y: 10.5), CGPoint(x: 13.1, y: 12.1), CGPoint(x: 14.7, y: 12.7), CGPoint(x: 13.1, y: 13.3),
                    CGPoint(x: 12.5, y: 14.9), CGPoint(x: 11.9, y: 13.3), CGPoint(x: 10.3, y: 12.7), CGPoint(x: 11.9, y: 12.1)])
        p.closeSubpath()
    }

    /// Folder (viewBox 16), filled.
    static let folder = CanvasShape(viewBox: 16) { p in
        p.move(to: CGPoint(x: 1.5, y: 4))
        p.addArc(tangent1End: CGPoint(x: 1.5, y: 2.5), tangent2End: CGPoint(x: 3, y: 2.5), radius: 1.5)
        p.addLine(to: CGPoint(x: 6.2, y: 2.5))
        p.addLine(to: CGPoint(x: 7.6, y: 3.9))
        p.addLine(to: CGPoint(x: 13, y: 3.9))
        p.addArc(tangent1End: CGPoint(x: 14.5, y: 3.9), tangent2End: CGPoint(x: 14.5, y: 5.4), radius: 1.5)
        p.addLine(to: CGPoint(x: 14.5, y: 12))
        p.addArc(tangent1End: CGPoint(x: 14.5, y: 13.5), tangent2End: CGPoint(x: 13, y: 13.5), radius: 1.5)
        p.addLine(to: CGPoint(x: 3, y: 13.5))
        p.addArc(tangent1End: CGPoint(x: 1.5, y: 13.5), tangent2End: CGPoint(x: 1.5, y: 12), radius: 1.5)
        p.closeSubpath()
    }

    /// Page with a folded corner (viewBox 16), stroked at 1.1.
    static let file = CanvasShape(viewBox: 16) { p in
        p.move(to: CGPoint(x: 4, y: 1.75))
        p.addLine(to: CGPoint(x: 9, y: 1.75))
        p.addLine(to: CGPoint(x: 12.25, y: 5))
        p.addLine(to: CGPoint(x: 12.25, y: 14.25))
        p.addLine(to: CGPoint(x: 4, y: 14.25))
        p.closeSubpath()
        p.move(to: CGPoint(x: 9, y: 1.75))
        p.addLine(to: CGPoint(x: 9, y: 5))
        p.addLine(to: CGPoint(x: 12.25, y: 5))
    }

    /// Disclosure chevron pointing right (viewBox 10), stroked at 1.4.
    static let chevronRight = CanvasShape(viewBox: 10) { p in
        p.move(to: CGPoint(x: 3, y: 2))
        p.addLine(to: CGPoint(x: 6.5, y: 5))
        p.addLine(to: CGPoint(x: 3, y: 8))
    }

    /// Pop-up chevron pointing down (viewBox 10), stroked at 1.4.
    static let chevronDown = CanvasShape(viewBox: 10) { p in
        p.move(to: CGPoint(x: 2, y: 3.5))
        p.addLine(to: CGPoint(x: 5, y: 6.5))
        p.addLine(to: CGPoint(x: 8, y: 3.5))
    }

    /// Send arrow (viewBox 14), stroked at 1.8.
    static let send = CanvasShape(viewBox: 14) { p in
        p.move(to: CGPoint(x: 7, y: 12))
        p.addLine(to: CGPoint(x: 7, y: 2))
        p.move(to: CGPoint(x: 2.5, y: 6.5))
        p.addLine(to: CGPoint(x: 7, y: 2))
        p.addLine(to: CGPoint(x: 11.5, y: 6.5))
    }

    /// Gear: a ring and eight spokes (viewBox 16), stroked at 1.3.
    static let gear = CanvasShape(viewBox: 16) { p in
        p.addEllipse(in: CGRect(x: 5.8, y: 5.8, width: 4.4, height: 4.4))
        let spokes: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (8, 1.5, 8, 3.5), (8, 12.5, 8, 14.5), (1.5, 8, 3.5, 8), (12.5, 8, 14.5, 8),
            (3.4, 3.4, 4.8, 4.8), (11.2, 11.2, 12.6, 12.6), (3.4, 12.6, 4.8, 11.2), (11.2, 4.8, 12.6, 3.4),
        ]
        for s in spokes {
            p.move(to: CGPoint(x: s.0, y: s.1))
            p.addLine(to: CGPoint(x: s.2, y: s.3))
        }
    }
}

// MARK: - Ready-made glyph views

struct SparkleIcon: View {
    var size: CGFloat = 14
    var color: Color = Theme.text
    var body: some View {
        Glyph.sparkle.fill(color).frame(width: size, height: size)
    }
}

/// The working capsule's sparkle, filled with the Apple Intelligence gradient.
struct GradientSparkle: View {
    var size: CGFloat = 18
    var body: some View {
        Glyph.sparkle
            .fill(LinearGradient(colors: [Color(hex: 0x0894FF), Color(hex: 0xC959DD), Color(hex: 0xFF2E54)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
    }
}

struct FolderIcon: View {
    var color: Color = Theme.folder
    var size: CGFloat = 16
    var body: some View { Glyph.folder.fill(color).frame(width: size, height: size) }
}

struct FileIcon: View {
    var color: Color = Theme.secondary
    var size: CGFloat = 16
    var body: some View {
        Glyph.file
            .stroke(color, style: StrokeStyle(lineWidth: 1.1 * size / 16, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

struct Chevron: View {
    var open = false
    var color: Color = Theme.secondary
    var body: some View {
        Glyph.chevronRight
            .stroke(color, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
            .frame(width: 10, height: 10)
            .rotationEffect(.degrees(open ? 90 : 0))
            .animation(.easeOut(duration: 0.2), value: open)
    }
}

struct GearIcon: View {
    var body: some View {
        Glyph.gear
            .stroke(Theme.text, style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            .frame(width: 16, height: 16)
    }
}

/// The round blue send button: 38 in the centred field, 36 when docked.
struct SendButton: View {
    var size: CGFloat = 38
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Glyph.send
                .stroke(.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(width: size >= 38 ? 14 : 13, height: size >= 38 ? 14 : 13)
                .frame(width: size, height: size)
                .background(Circle().fill(enabled ? Theme.accent : Color(hex: 0xC7C7CC)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Send")
    }
}

/// The app icon as drawn on the canvas: gradient, 24% white die, prompt chevron and cursor bar.
struct AppIconView: View {
    var size: CGFloat = 72

    private static let prompt = CanvasShape(viewBox: 24) { p in
        p.move(to: CGPoint(x: 2, y: 2))
        p.addLine(to: CGPoint(x: 13, y: 12))
        p.addLine(to: CGPoint(x: 2, y: 22))
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        ZStack(alignment: .topLeading) {
            // 160deg in CSS runs from top, slightly left, to bottom, slightly right.
            shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0x5AC8FA), location: 0),
                                              .init(color: Color(hex: 0x0A84FF), location: 0.45),
                                              .init(color: Color(hex: 0x3634A3), location: 1)],
                                      startPoint: UnitPoint(x: 0.33, y: 0), endPoint: UnitPoint(x: 0.67, y: 1)))
            RoundedRectangle(cornerRadius: size * 0.64 * 0.22, style: .continuous)
                .fill(.white.opacity(0.24))
                .overlay(RoundedRectangle(cornerRadius: size * 0.64 * 0.22, style: .continuous)
                    .strokeBorder(.white.opacity(0.30), lineWidth: max(0.5, size / 300)))
                .frame(width: size * 0.64, height: size * 0.64)
                .offset(x: size * 0.18, y: size * 0.18)
            Self.prompt
                .stroke(.white, style: StrokeStyle(lineWidth: 4.4 * size * 0.24 / 24, lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.24, height: size * 0.24)
                .offset(x: size * 0.30, y: size * 0.38)
            Capsule().fill(.white)
                .frame(width: size * 0.075, height: size * 0.36)
                .offset(x: size * 0.56, y: size * 0.32)
            shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.40), location: 0),
                                              .init(color: .white.opacity(0), location: 0.36)],
                                      startPoint: UnitPoint(x: 0.4, y: 0), endPoint: UnitPoint(x: 0.6, y: 1)))
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .shadow(color: .black.opacity(0.18), radius: max(2, size / 10) / 2, y: max(1, size / 24))
        .accessibilityLabel("Silicon app icon")
    }
}
