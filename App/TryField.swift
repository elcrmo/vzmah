import SwiftUI
import RefleksyCore

/// A text field that uses the keyboard directly, before it is enabled in Settings.
struct TryField: UIViewRepresentable {
    final class Coordinator: NSObject, UITextViewDelegate, TextTarget {
        weak var field: UITextView?
        var keyboard: KeyboardRootView?

        var textBeforeCursor: String {
            guard let field, let range = field.selectedTextRange,
                  let before = field.textRange(from: field.beginningOfDocument, to: range.start) else { return "" }
            return field.text(in: before) ?? ""
        }
        var textAfterCursor: String {
            guard let field, let range = field.selectedTextRange,
                  let after = field.textRange(from: range.end, to: field.endOfDocument) else { return "" }
            return field.text(in: after) ?? ""
        }
        var selectedText: String {
            guard let field, let range = field.selectedTextRange else { return "" }
            return field.text(in: range) ?? ""
        }
        func insert(_ text: String) { field?.insertText(text) }
        func deleteBackward() { field?.deleteBackward() }
        func moveCursor(by characters: Int) {
            guard let field, let range = field.selectedTextRange,
                  let place = field.position(from: range.start, offset: characters) else { return }
            field.selectedTextRange = field.textRange(from: place, to: place)
        }

        func textViewDidChange(_ textView: UITextView) { keyboard?.fieldChanged() }
        func textViewDidChangeSelection(_ textView: UITextView) { keyboard?.fieldChanged() }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let field = UITextView()
        field.font = .systemFont(ofSize: 19)
        field.backgroundColor = .clear
        context.coordinator.field = field
        let keyboard = KeyboardRootView(target: context.coordinator)
        context.coordinator.keyboard = keyboard
        keyboard.onDismiss = { [weak field] in field?.resignFirstResponder() }
        // The simulator check uses this to show the installed keyboard extension instead.
        if !ProcessInfo.processInfo.arguments.contains("--system-keyboard") { field.inputView = keyboard }
        field.delegate = context.coordinator
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { field.becomeFirstResponder() }
        return field
    }

    func updateUIView(_ field: UITextView, context: Context) {}
}
