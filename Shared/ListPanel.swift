import UIKit

/// A scrolling list shown in place of the keys.
class ListPanel: UIView {
    var onClose: (() -> Void)?
    let stack = UIStackView()

    /// `pinned` stays on top while the list scrolls.
    init(title: String, pinned: UIView? = nil) {
        super.init(frame: .zero)
        backgroundColor = .systemBackground
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 14
        addSubview(scroll)
        if let pinned {
            pinned.translatesAutoresizingMaskIntoConstraints = false
            addSubview(pinned)
            NSLayoutConstraint.activate([
                pinned.leadingAnchor.constraint(equalTo: leadingAnchor),
                pinned.trailingAnchor.constraint(equalTo: trailingAnchor),
                pinned.topAnchor.constraint(equalTo: topAnchor),
            ])
        }
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: pinned?.bottomAnchor ?? topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32),
        ])
        let done = UIButton(type: .system, primaryAction: UIAction(title: "Готово") { [weak self] _ in self?.onClose?() })
        done.titleLabel?.font = .boldSystemFont(ofSize: 17)
        stack.addArrangedSubview(row(title, done, bold: true))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func row(_ title: String, _ control: UIView, bold: Bool = false) -> UIView {
        let label = UILabel()
        label.text = title
        label.font = bold ? .boldSystemFont(ofSize: 17) : .systemFont(ofSize: 16)
        label.adjustsFontSizeToFitWidth = true
        control.setContentCompressionResistancePriority(.required, for: .horizontal)
        control.setContentHuggingPriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [label, control])
        row.alignment = .center
        row.spacing = 12
        return row
    }

    func addSwitch(_ title: String, _ value: Bool, _ apply: @escaping (Bool) -> Void) {
        let toggle = UISwitch()
        toggle.isOn = value
        toggle.accessibilityLabel = title
        toggle.addAction(UIAction { [weak toggle] _ in
            if let toggle { apply(toggle.isOn) }
        }, for: .valueChanged)
        stack.addArrangedSubview(row(title, toggle))
    }

    func iconButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction { _ in action() })
        button.setImage(UIImage(systemName: symbol), for: .normal)
        button.accessibilityLabel = label
        button.widthAnchor.constraint(equalToConstant: 36).isActive = true
        button.heightAnchor.constraint(equalToConstant: 32).isActive = true
        return button
    }
}
