import UIKit
import RefleksyCore

/// Shown in place of the keys after "+": picks an icon for a button that inserts `text`.
final class ButtonMaker: UIView {
    var onDone: ((QuickButton?) -> Void)?

    private static let icons = [
        "envelope", "phone", "house", "mappin.and.ellipse", "person", "creditcard", "link", "globe",
        "briefcase", "building.2", "signature", "text.quote", "number", "calendar", "clock", "star",
        "heart", "hand.wave", "hand.thumbsup", "face.smiling", "cart", "gift", "car", "airplane",
    ]
    private static let columns = 8

    init(text: String) {
        super.init(frame: .zero)
        backgroundColor = .systemBackground

        let title = UILabel()
        title.text = "Выбери значок"
        title.font = .boldSystemFont(ofSize: 17)
        let cancel = UIButton(type: .system, primaryAction: UIAction(title: "Отмена") { [weak self] _ in self?.onDone?(nil) })
        cancel.setContentHuggingPriority(.required, for: .horizontal)
        let preview = UILabel()
        preview.text = "Кнопка вставит: \(text)"
        preview.font = .systemFont(ofSize: 15)
        preview.textColor = .secondaryLabel
        preview.lineBreakMode = .byTruncatingMiddle

        let grid = UIStackView()
        grid.axis = .vertical
        grid.distribution = .fillEqually
        for start in stride(from: 0, to: Self.icons.count, by: Self.columns) {
            let row = UIStackView(arrangedSubviews: Self.icons[start ..< start + Self.columns].map { icon in
                let button = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in
                    self?.onDone?(QuickButton(.text, icon: icon, text: text))
                })
                let configuration = UIImage.SymbolConfiguration(pointSize: 20, weight: .medium)
                button.setImage(UIImage(systemName: icon, withConfiguration: configuration), for: .normal)
                button.tintColor = .label
                button.accessibilityLabel = icon
                return button
            })
            row.distribution = .fillEqually
            grid.addArrangedSubview(row)
        }

        // The icons take all the height that the text leaves.
        for view in [title, cancel, preview] { view.setContentHuggingPriority(.required, for: .vertical) }
        grid.setContentHuggingPriority(UILayoutPriority(1), for: .vertical)

        let header = UIStackView(arrangedSubviews: [title, cancel])
        let stack = UIStackView(arrangedSubviews: [header, preview, grid])
        stack.axis = .vertical
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}
