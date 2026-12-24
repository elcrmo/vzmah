import UIKit
import RefleksyCore

final class ProxyTarget: TextTarget {
    private unowned let controller: UIInputViewController
    init(_ controller: UIInputViewController) { self.controller = controller }

    var textBeforeCursor: String { controller.textDocumentProxy.documentContextBeforeInput ?? "" }
    var hasSelection: Bool { !(controller.textDocumentProxy.selectedText ?? "").isEmpty }
    func insert(_ text: String) { controller.textDocumentProxy.insertText(text) }
    func deleteBackward() { controller.textDocumentProxy.deleteBackward() }
}

final class KeyboardViewController: UIInputViewController {
    private var target: ProxyTarget!
    private var keyboard: KeyboardRootView!

    override func viewDidLoad() {
        super.viewDidLoad()
        target = ProxyTarget(self)
        keyboard = KeyboardRootView(target: target)
        keyboard.onGlobe = { [weak self] in self?.advanceToNextInputMode() }
        inputView = keyboard
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        keyboard.showsGlobe = needsInputModeSwitchKey
        readTraits()
        keyboard.fieldChanged()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        guard keyboard != nil else { return }
        keyboard.showsGlobe = needsInputModeSwitchKey
        keyboard.fieldChanged()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        guard keyboard != nil else { return }
        keyboard.fieldChanged()
    }

    private func readTraits() {
        let proxy = textDocumentProxy
        keyboard.traits = FieldTraits(keyboardType: proxy.keyboardType ?? .default,
                                      autocorrection: proxy.autocorrectionType ?? .default,
                                      capitalization: proxy.autocapitalizationType ?? .sentences)
    }
}
