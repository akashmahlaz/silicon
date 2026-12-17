//
//  CodeEditor.swift
//  silicon
//
//  The open file: an AppKit NSTextView (TextKit 2) in a scroll view, with a line
//  number gutter drawn by an NSRulerView. Mono 13 on 22 point lines, the gutter
//  46 wide and the text 26 to its right, caret in the accent blue, as the canvas.
//

import AppKit
import SwiftUI

struct CodeEditor: NSViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat
    var lineHeight: CGFloat
    var wrap: Bool
    /// The file shown. A new file resets the undo stack and scrolls to the top.
    var fileID: URL?
    var onEdit: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true

        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.insertionPointColor = NSColor(Theme.accent)
        textView.textContainerInset = NSSize(width: 0, height: 10)
        textView.textContainer?.lineFragmentPadding = 0

        let ruler = LineNumberRuler(scrollView: scrollView, orientation: .verticalRuler)
        ruler.clientView = textView
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true

        scrollView.contentView.postsBoundsChangedNotifications = true
        context.coordinator.observe(scrollView.contentView, ruler: ruler)

        context.coordinator.textView = textView
        context.coordinator.ruler = ruler
        apply(to: textView, scrollView: scrollView, ruler: ruler, replacingText: true)
        context.coordinator.look = "\(fontSize)-\(lineHeight)-\(wrap)"
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView, let ruler = context.coordinator.ruler else { return }
        let newFile = context.coordinator.fileID != fileID
        let changed = textView.string != text
        if newFile { textView.undoManager?.removeAllActions() }
        let look = "\(fontSize)-\(lineHeight)-\(wrap)"
        if newFile || changed || look != context.coordinator.look {
            apply(to: textView, scrollView: scrollView, ruler: ruler, replacingText: newFile || changed)
            context.coordinator.look = look
        }
        if newFile { textView.scroll(.zero) }
        context.coordinator.fileID = fileID
    }

    // MARK: Look

    private var font: NSFont { .monospacedSystemFont(ofSize: fontSize, weight: .regular) }

    private var attributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        paragraph.lineBreakMode = wrap ? .byWordWrapping : .byClipping
        // Lines taller than the font put the spare room above the glyphs; this
        // lifts them back to the middle of the 22 point line, as CSS line-height does.
        let glyphs = font.ascender - font.descender
        return [.font: font,
                .foregroundColor: NSColor(Theme.text),
                .paragraphStyle: paragraph,
                .baselineOffset: (lineHeight - glyphs) / 2]
    }

    private func apply(to textView: NSTextView, scrollView: NSScrollView, ruler: LineNumberRuler, replacingText: Bool) {
        textView.typingAttributes = attributes
        textView.defaultParagraphStyle = attributes[.paragraphStyle] as? NSParagraphStyle
        if replacingText, let storage = textView.textStorage {
            let selection = textView.selectedRange()
            storage.setAttributedString(NSAttributedString(string: text, attributes: attributes))
            let length = (text as NSString).length
            textView.setSelectedRange(NSRange(location: min(selection.location, length), length: 0))
        } else if let storage = textView.textStorage {
            storage.setAttributes(attributes, range: NSRange(location: 0, length: storage.length))
        }

        // Wrap Lines, from Settings › Editor and the View menu.
        if wrap {
            textView.isHorizontallyResizable = false
            textView.textContainer?.widthTracksTextView = true
            scrollView.hasHorizontalScroller = false
        } else {
            textView.isHorizontallyResizable = true
            textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            textView.textContainer?.widthTracksTextView = false
            textView.textContainer?.size = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            scrollView.hasHorizontalScroller = true
        }

        ruler.font = font
        ruler.lineHeight = lineHeight
        ruler.needsDisplay = true
    }

    // MARK: Coordinator

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CodeEditor
        var fileID: URL?
        var look = ""
        weak var textView: NSTextView?
        weak var ruler: LineNumberRuler?
        private var observer: NSObjectProtocol?

        init(_ parent: CodeEditor) {
            self.parent = parent
            self.fileID = parent.fileID
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }

        func observe(_ clipView: NSClipView, ruler: LineNumberRuler) {
            observer = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification, object: clipView, queue: .main
            ) { [weak ruler] _ in
                MainActor.assumeIsolated { ruler?.needsDisplay = true }
            }
        }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            parent.text = textView.string
            ruler?.needsDisplay = true
            parent.onEdit()
        }
    }
}

// MARK: - Line numbers

/// The gutter: 46 wide, numbers right-aligned in the secondary grey.
final class LineNumberRuler: NSRulerView {
    var font: NSFont = .monospacedSystemFont(ofSize: 13, weight: .regular)
    var lineHeight: CGFloat = 22

    private var cachedText = ""
    private var lineStarts: [Int] = [0]

    override init(scrollView: NSScrollView?, orientation: NSRulerView.Orientation) {
        super.init(scrollView: scrollView, orientation: orientation)
        ruleThickness = 72   // 46 for the numbers, then the canvas's 26 before the text
    }

    required init(coder: NSCoder) {
        super.init(coder: coder)
        ruleThickness = 72
    }

    override var requiredThickness: CGFloat { ruleThickness }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.setFill()
        dirtyRect.fill()
        drawHashMarksAndLabels(in: dirtyRect)
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let textView = clientView as? NSTextView,
              let layoutManager = textView.textLayoutManager,
              let content = layoutManager.textContentManager else { return }
        refreshLineStarts(textView.string)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(Theme.secondary),
            .paragraphStyle: paragraph,
        ]
        let glyphs = font.ascender - font.descender
        let visible = textView.visibleRect
        let origin = textView.textContainerOrigin
        let documentStart = content.documentRange.location
        let start = layoutManager.textViewportLayoutController.viewportRange?.location

        var drewAny = false
        layoutManager.enumerateTextLayoutFragments(from: start, options: [.ensuresLayout]) { fragment in
            let frame = fragment.layoutFragmentFrame
            if frame.minY + origin.y > visible.maxY { return false }
            let offset = content.offset(from: documentStart, to: fragment.rangeInElement.location)
            let number = line(at: offset)
            let top = convert(NSPoint(x: 0, y: frame.minY + origin.y), from: textView).y
            let box = NSRect(x: 0, y: top + (lineHeight - glyphs) / 2, width: 46, height: glyphs + 2)
            ("\(number)" as NSString).draw(in: box, withAttributes: attrs)
            drewAny = true
            return true
        }
        if !drewAny {
            // An empty file still shows line 1.
            let top = convert(NSPoint(x: 0, y: origin.y), from: textView).y
            ("1" as NSString).draw(in: NSRect(x: 0, y: top + (lineHeight - glyphs) / 2, width: 46, height: glyphs + 2),
                                   withAttributes: attrs)
        }
    }

    private func refreshLineStarts(_ text: String) {
        guard text != cachedText else { return }
        cachedText = text
        var starts = [0]
        var index = 0
        for unit in text.utf16 {
            index += 1
            if unit == 0x0A { starts.append(index) }
        }
        lineStarts = starts
    }

    /// 1-based line number for a UTF-16 offset.
    private func line(at offset: Int) -> Int {
        var low = 0, high = lineStarts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if lineStarts[mid] <= offset { low = mid } else { high = mid - 1 }
        }
        return low + 1
    }
}
