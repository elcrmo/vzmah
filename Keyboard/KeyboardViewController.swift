import UIKit
import RefleksyCore

final class ProxyTarget: TextTarget {
    private unowned let controller: UIInputViewController
    init(_ controller: UIInputViewController) { self.controller = controller }

    var textBeforeCursor: String { controller.textDocumentProxy.documentContextBeforeInput ?? "" }
    var textAfterCursor: String { controller.textDocumentProxy.documentContextAfterInput ?? "" }
    var selectedText: String { controller.textDocumentProxy.selectedText ?? "" }
    func insert(_ text: String) { controller.textDocumentProxy.insertText(text) }
    func deleteBackward() { controller.textDocumentProxy.deleteBackward() }
    func moveCursor(by characters: Int) {
        controller.textDocumentProxy.adjustTextPosition(byCharacterOffset: characters)
    }
}

final class KeyboardViewController: UIInputViewController {
    private var target: ProxyTarget!
    private var keyboard: KeyboardRootView!

    override func viewDidLoad() {
        super.viewDidLoad()
        target = ProxyTarget(self)
        keyboard = KeyboardRootView(target: target)
        keyboard.onGlobe = { [weak self] in self?.advanceToNextInputMode() }
        keyboard.hasFullAccess = { [weak self] in self?.hasFullAccess ?? false }
        keyboard.onDismiss = { [weak self] in self?.dismissKeyboard() }
        // The controller keeps its own input view: replacing it leaves the keyboard blank.
        view.addSubview(keyboard)
        NSLayoutConstraint.activate([
            keyboard.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            keyboard.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            keyboard.topAnchor.constraint(equalTo: view.topAnchor),
            keyboard.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        keyboard.showsGlobe = needsInputModeSwitchKey
        readTraits()
        keyboard.fieldChanged()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        keyboard.didAppear()
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        Backup.save()
    }

    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [.left, .right, .bottom] }

    override func textDidChange(_ textInput: UITextInput?) {
        guard keyboard != nil else { return }
        keyboard.showsGlobe = needsInputModeSwitchKey
        // The field's traits are often not known yet when the keyboard appears.
        readTraits()
        keyboard.fieldChanged()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        guard keyboard != nil else { return }
        keyboard.fieldChanged()
    }

    private func readTraits() {
        let proxy = textDocumentProxy
        keyboard.traits = FieldTraits(keyboardType: proxy.keyboardType ?? .default,
                                      content: proxy.textContentType ?? nil,
                                      autocorrection: proxy.autocorrectionType ?? .default,
                                      capitalization: proxy.autocapitalizationType ?? .sentences)
    }
}
