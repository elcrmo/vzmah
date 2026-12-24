import UIKit
import RefleksyCore

final class SuggestionBar: UIView {
    var onPick: ((Int) -> Void)?

    private let scroll = UIScrollView()
    private let stack = UIStackView()
    private var theme = Theme.all[0]

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.showsHorizontalScrollIndicator = false
        stack.axis = .horizontal
        stack.spacing = 4
        scroll.translatesAutoresizingMaskIntoConstraints = false
        addSubview(scroll)
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func apply(_ theme: Theme) {
        self.theme = theme
        backgroundColor = theme.bands[0]
    }

    func show(_ bar: Engine.Bar, notice: String?) {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if let notice {
            stack.addArrangedSubview(button(notice, isSelected: true, index: nil))
            scroll.contentOffset = .zero
            return
        }
        for (index, item) in bar.items.enumerated() {
            stack.addArrangedSubview(button(item, isSelected: index == bar.selected, index: index))
        }
        layoutIfNeeded()
        if stack.arrangedSubviews.indices.contains(bar.selected) {
            scroll.scrollRectToVisible(stack.arrangedSubviews[bar.selected].frame.insetBy(dx: -40, dy: 0), animated: false)
        }
    }

    private func button(_ title: String, isSelected: Bool, index: Int?) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
        configuration.attributedTitle = AttributedString(title, attributes: AttributeContainer([
            .font: UIFont.systemFont(ofSize: 17, weight: isSelected ? .bold : .regular),
            .foregroundColor: theme.text.withAlphaComponent(isSelected ? 1 : 0.6),
        ]))
        let button = UIButton(configuration: configuration)
        if let index {
            button.addAction(UIAction { [weak self] _ in self?.onPick?(index) }, for: .touchUpInside)
        }
        return button
    }
}
