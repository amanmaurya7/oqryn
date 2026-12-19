import AppKit
import SwiftUI

/// A native multiline prompt field. Intercept Return before NSTextView can
/// insert a line break, while respecting input-method composition.
struct PromptEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var focusRequested: Bool
    let onSend: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder

        let editor = PromptTextView(frame:NSRect(x:0,y:0,width:620,height:85))
        editor.delegate = context.coordinator
        editor.drawsBackground = false
        editor.isRichText = false
        editor.isAutomaticQuoteSubstitutionEnabled = false
        editor.isAutomaticDashSubstitutionEnabled = false
        editor.isAutomaticTextReplacementEnabled = false
        editor.isAutomaticSpellingCorrectionEnabled = false
        editor.font = .systemFont(ofSize:16)
        editor.textColor = NSColor(Theme.ink)
        editor.insertionPointColor = NSColor(Theme.ink)
        editor.textContainerInset = NSSize(width:1,height:5)
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.containerSize = NSSize(width:0,height:CGFloat.greatestFiniteMagnitude)
        editor.minSize = NSSize(width:0,height:60)
        editor.maxSize = NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        editor.string = text
        editor.setAccessibilityLabel("Message")
        scroll.documentView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let editor = scroll.documentView as? PromptTextView else { return }
        editor.onSend = onSend
        editor.textColor = NSColor(Theme.ink)
        editor.insertionPointColor = NSColor(Theme.ink)
        if editor.string != text && !editor.hasMarkedText() {
            editor.string = text
            editor.setSelectedRange(NSRange(location:(text as NSString).length,length:0))
        }
        if focusRequested {
            DispatchQueue.main.async {
                if let window = editor.window {
                    window.makeFirstResponder(editor)
                    if focusRequested { focusRequested = false }
                }
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptEditor
        init(_ parent: PromptEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            if parent.text != editor.string { parent.text = editor.string }
        }
    }
}

final class PromptTextView: NSTextView {
    var onSend: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        let isReturn = event.keyCode == 36 || event.keyCode == 76
        if isReturn && !hasMarkedText() && !event.modifierFlags.contains(.shift) && !event.modifierFlags.contains(.option) {
            onSend?()
            return
        }
        if isReturn && !hasMarkedText() && (event.modifierFlags.contains(.shift) || event.modifierFlags.contains(.option)) {
            insertNewline(nil)
            return
        }
        super.keyDown(with:event)
    }
}
