import SwiftUI

/// An `NSTextField` wrapper that correctly handles IME composition (Korean, Japanese, Chinese, etc.).
///
/// During active IME composition the field editor holds a "marked" (underlined) range that represents
/// in-progress input. This view reports only the **committed** portion of the text – everything
/// outside that marked range – so callers never see intermediate composition states.
struct ComposeAwareTextField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String = ""
    var onCommittedTextChange: (String) -> Void
    var onSubmit: () -> Void

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField()
        field.stringValue = text
        if !placeholder.isEmpty {
            field.placeholderAttributedString = NSAttributedString(
                string: placeholder,
                attributes: [
                    .foregroundColor: NSColor.tertiaryLabelColor,
                    .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium),
                ]
            )
        }
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        field.cell?.lineBreakMode = .byTruncatingTail
        field.delegate = context.coordinator
        // Auto-focus on appear
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            field.window?.makeFirstResponder(field)
        }
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if text.isEmpty && !nsView.stringValue.isEmpty {
            nsView.stringValue = ""
            (nsView.currentEditor() as? NSTextView)?.string = ""
            return
        }
        // Only update if the field is not currently being edited (avoid fighting the user)
        guard nsView.currentEditor() == nil else { return }
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: ComposeAwareTextField

        init(_ parent: ComposeAwareTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let fullText = field.stringValue
            parent.text = fullText

            // Extract committed text by excluding the marked (composing) range
            let committed: String
            if let editor = field.currentEditor() as? NSTextView {
                let nsMarkedRange = editor.markedRange()
                if nsMarkedRange.length > 0, let markedRange = Range(nsMarkedRange, in: fullText) {
                    var result = fullText
                    result.removeSubrange(markedRange)
                    committed = result
                } else {
                    committed = fullText
                }
            } else {
                committed = fullText
            }

            parent.onCommittedTextChange(committed)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                parent.onSubmit()
                return true
            }
            return false
        }
    }
}
