import UIKit

/// The user's shortcuts: a swipe down on a key inserts its text.
final class ShortcutsPanel: ListPanel {
    /// Asks for a key for the text just written in the field.
    var onAdd: (() -> Void)?
    var onInsert: ((String) -> Void)?

    private let options = Settings.shared
    private let list = UIStackView()

    /// `draft` is the text a new shortcut would insert, empty if there is none.
    init(draft: String) {
        super.init(title: "Ярлыки")
        if draft.isEmpty {
            stack.addArrangedSubview(hint("Чтобы добавить ярлык, напиши его текст в поле и снова удержи backspace."))
        } else {
            let add = textButton("Добавить: \(draft)") { [weak self] in self?.onAdd?() }
            add.setImage(UIImage(systemName: "plus"), for: .normal)
            add.setTitleColor(.systemBlue, for: .normal)
            stack.addArrangedSubview(add)
        }
        list.axis = .vertical
        list.spacing = 8
        stack.addArrangedSubview(list)
        fill()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func fill() {
        list.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (key, text) in options.shortcuts.sorted(by: { $0.key < $1.key }) {
            let letter = UILabel()
            letter.text = key.uppercased()
            letter.font = .boldSystemFont(ofSize: 18)
            letter.textAlignment = .center
            letter.widthAnchor.constraint(equalToConstant: 28).isActive = true
            let insert = textButton(text) { [weak self] in self?.onInsert?(text) }
            let remove = iconButton("trash", "Удалить ярлык \(key.uppercased())") { [weak self] in
                self?.options.shortcuts[key] = nil
                self?.fill()
            }
            remove.tintColor = .systemRed
            let line = UIStackView(arrangedSubviews: [letter, insert, remove])
            line.spacing = 10
            line.alignment = .center
            list.addArrangedSubview(line)
        }
    }

    private func hint(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .systemFont(ofSize: 15)
        label.textColor = .secondaryLabel
        return label
    }

    private func textButton(_ title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction { _ in action() })
        button.setTitle(title, for: .normal)
        button.setTitleColor(.label, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16)
        button.titleLabel?.lineBreakMode = .byTruncatingTail
        button.contentHorizontalAlignment = .leading
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true
        return button
    }
}
