//
//  OpenFolderView.swift
//  silicon
//
//  "Silicon, no folder open": the window you see before a folder is chosen,
//  and again after File › Close Folder. Copied from the OpenFolder frame
//  of the design canvas (960 × 608).
//

import SwiftUI

/// The big two-tone folder from the canvas (viewBox 44 × 36).
struct BigFolder: View {
    var missing = false

    var body: some View {
        ZStack {
            if missing {
                FolderBack()
                    .stroke(Color(hex: 0xA1A1A6), style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
            } else {
                FolderBack().fill(Color(hex: 0x6CB2F4))
                FolderFront().fill(Color(hex: 0x8AC4F8))
            }
        }
    }
}

private struct FolderBack: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 2, y: 7))
        p.addArc(tangent1End: CGPoint(x: 2, y: 3), tangent2End: CGPoint(x: 6, y: 3), radius: 4)
        p.addLine(to: CGPoint(x: 16, y: 3))
        p.addLine(to: CGPoint(x: 20, y: 7))
        p.addLine(to: CGPoint(x: 38, y: 7))
        p.addArc(tangent1End: CGPoint(x: 42, y: 7), tangent2End: CGPoint(x: 42, y: 11), radius: 4)
        p.addLine(to: CGPoint(x: 42, y: 30))
        p.addArc(tangent1End: CGPoint(x: 42, y: 34), tangent2End: CGPoint(x: 38, y: 34), radius: 4)
        p.addLine(to: CGPoint(x: 6, y: 34))
        p.addArc(tangent1End: CGPoint(x: 2, y: 34), tangent2End: CGPoint(x: 2, y: 30), radius: 4)
        p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 44, y: rect.height / 36)
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

private struct FolderFront: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 2, y: 13))
        p.addLine(to: CGPoint(x: 42, y: 13))
        p.addLine(to: CGPoint(x: 42, y: 30))
        p.addArc(tangent1End: CGPoint(x: 42, y: 34), tangent2End: CGPoint(x: 38, y: 34), radius: 4)
        p.addLine(to: CGPoint(x: 6, y: 34))
        p.addArc(tangent1End: CGPoint(x: 2, y: 34), tangent2End: CGPoint(x: 2, y: 30), radius: 4)
        p.closeSubpath()
        return p.applying(CGAffineTransform(scaleX: rect.width / 44, y: rect.height / 36)
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

struct OpenFolderView: View {
    /// Called with the folder the user chose, already saved to Recent.
    let open: (FolderRef) -> Void

    @Environment(RecentFolders.self) private var recents
    @State private var breathe = false
    @State private var dropHover = false
    @State private var targeted = false
    @State private var hoveredRow: UUID?

    var body: some View {
        ZStack(alignment: .topLeading) {
            start
                .frame(width: 420, alignment: .leading)
                .padding(.leading, 56)
                .padding(.top, 76)

            recentPanel
                .padding(.leading, 532)
                .padding(.top, 64)
                .padding(.trailing, 24)
                .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.window)
        .focusedSceneValue(\.chooseFolder, ChooseFolder(run: choose))
        .onAppear { recents.checkMissing() }
    }

    // MARK: Left column

    private var start: some View {
        VStack(alignment: .leading, spacing: 0) {
            AppIconView(size: 72)
                .scaleEffect(breathe ? 1.03 : 1)
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { breathe = true }
                }

            Text("Open a folder to start")
                .font(.system(size: 30, weight: .semibold))
                .tracking(-0.45)
                .foregroundStyle(Theme.text)
                .padding(.top, 24)

            Text("Silicon works inside one folder. The model can read and write only the files in it.")
                .font(.system(size: 14))
                .lineSpacing(14 * 0.45 - 3)
                .foregroundStyle(Theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            HStack(spacing: 10) {
                Button(action: choose) {
                    HStack(spacing: 10) {
                        Text("Open Folder…")
                        Text("⌘O").fontWeight(.regular).opacity(0.8)
                    }
                }
                .buttonStyle(.pill(.blue, height: 36, font: .system(size: 13, weight: .semibold), horizontal: 18))

                Button("New Folder…", action: choose)
                    .buttonStyle(.pill(.quiet, height: 36, font: .system(size: 13), horizontal: 16))
            }
            .padding(.top, 24)

            dropZone.padding(.top, 28)
        }
    }

    private var dropZone: some View {
        let lit = dropHover || targeted
        return Button(action: choose) {
            VStack(spacing: 10) {
                BigFolder().frame(width: 44, height: 36)
                Text("Drop a folder here")
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.text)
                Text("or onto Silicon in the Dock")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            .frame(width: 420, height: 168)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(lit ? Theme.accent.opacity(0.05) : Theme.terminalFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(lit ? Theme.accent : Color.black.opacity(0.18),
                                  style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            )
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .animation(.easeOut(duration: 0.2), value: lit)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Drop a folder here, or click to choose one")
        .onHover { dropHover = $0 }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: isFolder) else { return }
            take(url)
        }
        .onDropSessionUpdated { session in
            switch session.phase {
            case .entering, .active: targeted = true
            default: targeted = false
            }
        }
    }

    // MARK: Recent

    private var recentPanel: some View {
        ZStack(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Recent")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Text("Click to reopen")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)

                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(recents.items) { item in
                            if recents.missing.contains(item.id) {
                                missingRow(item)
                            } else {
                                row(item)
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
                .padding(.bottom, 52)
            }
            .padding(.top, 18)
            .padding(.horizontal, 10)
            .padding(.bottom, 10)

            Text("Each folder opens in its own window. Silicon keeps a bookmark to a folder only after you choose it, as macOS asks.")
                .font(.system(size: 11.5))
                .lineSpacing(11.5 * 0.4 - 3)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.groupedFill))
    }

    private func row(_ item: RecentFolder) -> some View {
        Button {
            open(FolderRef(id: item.id))
        } label: {
            HStack(spacing: 12) {
                BigFolder().frame(width: 28, height: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text(RecentFolders.shortPath(item.path))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 0) {
                    Text(Self.when(item.opened))
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.tertiary)
                    Text(Self.meta(item))
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 58)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(hoveredRow == item.id ? Color.black.opacity(0.04) : .clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { inside in hoveredRow = inside ? item.id : (hoveredRow == item.id ? nil : hoveredRow) }
        .accessibilityLabel("Open \(item.name), last opened \(Self.when(item.opened))")
    }

    private func missingRow(_ item: RecentFolder) -> some View {
        HStack(spacing: 12) {
            BigFolder(missing: true).frame(width: 28, height: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.secondary)
                Text("Moved or deleted since you last opened it")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button("Find…") {
                if let url = FolderPicker.choose() { recents.relink(FolderRef(id: item.id), to: url) }
            }
            .buttonStyle(.pill(.white, height: 26, font: .system(size: 12), horizontal: 12))
            Button("Remove") { recents.remove(FolderRef(id: item.id)) }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Theme.tertiary)
                .padding(.horizontal, 12)
                .frame(height: 26)
                .contentShape(Capsule())
        }
        .padding(.horizontal, 10)
        .frame(height: 58)
    }

    // MARK: Actions

    private func choose() {
        guard let url = FolderPicker.choose() else { return }
        take(url)
    }

    private func take(_ url: URL) {
        guard let ref = recents.add(url) else { return }
        open(ref)
    }

    private func isFolder(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    /// "Today, 2:04 PM", "Yesterday", "Mon 14 Dec", "2 Dec", as the canvas writes them.
    static func when(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "Today, " + date.formatted(.dateTime.hour().minute())
        }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        if let days = calendar.dateComponents([.day], from: date, to: .now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
        if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.day().month(.abbreviated))
        }
        return date.formatted(.dateTime.day().month(.abbreviated).year())
    }

    static func meta(_ item: RecentFolder) -> String {
        if item.keptChanges > 0 {
            return item.keptChanges == 1 ? "1 change kept" : "\(item.keptChanges) changes kept"
        }
        return item.fileCount == 1 ? "1 file" : "\(item.fileCount) files"
    }
}
