//
//  Theme.swift
//  silicon
//
//  Every colour, size and curve here is copied from the Silicon design canvas.
//  Light mode only.
//

import SwiftUI

extension Color {
    /// `#RRGGBB` with optional opacity, as written in the design canvas.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

enum Theme {
    // Text
    static let text = Color(hex: 0x1D1D1F)
    static let secondary = Color(hex: 0x6E6E73)
    static let tertiary = Color(hex: 0x4A4A4F)

    // Accent and links
    static let accent = Color(hex: 0x0071E3)
    static let link = Color(hex: 0x0066CC)
    static let linkPressed = Color(hex: 0x0058B0)

    // Surfaces
    static let desktop = Color(hex: 0xECEEF2)
    static let window = Color.white
    static let sidebar = Color(hex: 0xF4F5F7, opacity: 0.86)
    static let groupedFill = Color(hex: 0xF5F5F7)
    static let terminalFill = Color(hex: 0xFBFBFC)
    static let hairline = Color.black.opacity(0.10)

    // Diff
    static let deleteText = Color(hex: 0xC1121F)
    static let deleteLine = Color(hex: 0xFF3B30, opacity: 0.10)
    static let deleteWord = Color(hex: 0xFF3B30, opacity: 0.14)
    static let deleteStruck = Color(hex: 0x6E2228)
    static let addText = Color(hex: 0x1B7A33)
    static let addLine = Color(hex: 0x34C759, opacity: 0.14)
    static let addWord = Color(hex: 0x34C759, opacity: 0.17)
    static let addFresh = Color(hex: 0x34C759, opacity: 0.20)

    // File marks
    static let pending = Color(hex: 0xFF9F0A)
    static let kept = Color(hex: 0x34C759)

    // Terminal
    static let warn = Color(hex: 0xA05A00)

    // Folder icons
    static let folderHead = Color(hex: 0x3D96F0)
    static let folder = Color(hex: 0x6CB2F4)

    /// The Apple Intelligence gradient used on the working ring, sparkle and progress bar.
    static let intelligence: [Color] = [
        Color(hex: 0x0894FF), Color(hex: 0xC959DD), Color(hex: 0xFF2E54), Color(hex: 0xFF9004)
    ]

    // Type
    static let mono = Font.system(size: 13, design: .monospaced)
    static let monoLineHeight: CGFloat = 22

    /// cubic-bezier(.2,.9,.2,1), the onboarding transition curve.
    static let morph = Animation.timingCurve(0.2, 0.9, 0.2, 1, duration: 0.8)
    /// cubic-bezier(.32,.72,0,1), the terminal sheet curve.
    static let sheet = Animation.timingCurve(0.32, 0.72, 0, 1, duration: 0.45)
}

/// The three-layer shadow the design gives the glass prompt field.
struct FieldShadow: ViewModifier {
    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(0.05), radius: 3, y: 2)
            .shadow(color: .black.opacity(0.10), radius: 18, y: 14)
    }
}

extension View {
    func fieldShadow() -> some View { modifier(FieldShadow()) }
}
