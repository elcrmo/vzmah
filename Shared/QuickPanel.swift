import UIKit
import RefleksyCore

extension QuickButton {
    var symbol: String {
        switch action {
        case .copy: return "doc.on.doc"
        case .cut: return "scissors"
        case .paste: return "doc.on.clipboard"
        case .cursorStart: return "arrow.left.to.line"
        case .cursorEnd: return "arrow.right.to.line"
        case .emoji: return "face.smiling"
        case .hideKeyboard: return "keyboard.chevron.compact.down"
        case .settings: return "gearshape"
        case .text: return icon
        }
    }

    var title: String {
        switch action {
        case .copy: return "Копировать"
        case .cut: return "Вырезать"
        case .paste: return "Вставить"
        case .cursorStart: return "Курсор в начало"
        case .cursorEnd: return "Курсор в конец"
        case .emoji: return "Эмодзи"
        case .hideKeyboard: return "Скрыть клавиатуру"
        case .settings: return "Настройки"
        case .text: return text
        }
    }
}

/// The strip above the keys: pages of buttons, then a page of digits.
final class QuickPanel: UIView {
    static let height: CGFloat = 44
    private static let buttonsPerPage = 10

    var onButton: ((QuickButton) -> Void)?
    var onAdd: (() -> Void)?
    var onDigit: ((Character) -> Void)?

    /// Lets a swipe that starts on a button turn the page.
    private final class Pager: UIScrollView {
        override func touchesShouldCancel(in view: UIView) -> Bool { true }
    }

    private let pager = Pager()
    private let pages = UIStackView()
    private var buttons: [QuickButton] = []
    private var theme = Theme.all[0]

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        pager.isPagingEnabled = true
        pager.showsHorizontalScrollIndicator = false
        pager.delaysContentTouches = false
        pager.translatesAutoresizingMaskIntoConstraints = false
        pages.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pager)
        pager.addSubview(pages)
        NSLayoutConstraint.activate([
            pager.leadingAnchor.constraint(equalTo: leadingAnchor),
            pager.trailingAnchor.constraint(equalTo: trailingAnchor),
            pager.topAnchor.constraint(equalTo: topAnchor),
            pager.heightAnchor.constraint(equalToConstant: Self.height),
            pages.leadingAnchor.constraint(equalTo: pager.contentLayoutGuide.leadingAnchor),
            pages.trailingAnchor.constraint(equalTo: pager.contentLayoutGuide.trailingAnchor),
            pages.topAnchor.constraint(equalTo: pager.contentLayoutGuide.topAnchor),
            pages.bottomAnchor.constraint(equalTo: pager.contentLayoutGuide.bottomAnchor),
            pages.heightAnchor.constraint(equalTo: pager.frameLayoutGuide.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ buttons: [QuickButton], theme: Theme) {
        guard pages.arrangedSubviews.isEmpty || buttons != self.buttons || theme.name != self.theme.name else { return }
        self.buttons = buttons
        self.theme = theme
        backgroundColor = theme.bands[0]
        pages.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var items = buttons.filter { !$0.isHidden }.map { item in
            button(symbol: item.symbol, title: item.title) { [weak self] in self?.onButton?(item) }
        }
        items.append(button(symbol: "plus", title: "Своя кнопка") { [weak self] in self?.onAdd?() })
        for start in stride(from: 0, to: items.count, by: Self.buttonsPerPage) {
            var page: [UIView] = Array(items[start ..< min(start + Self.buttonsPerPage, items.count)])
            // A short later page keeps the button size of the first one.
            while start > 0, page.count < Self.buttonsPerPage { page.append(UIView()) }
            addPage(page)
        }
        addPage("1234567890".map { digit in
            button(symbol: nil, title: String(digit)) { [weak self] in self?.onDigit?(digit) }
        })
    }

    private func addPage(_ views: [UIView]) {
        let page = UIStackView(arrangedSubviews: views)
        page.distribution = .fillEqually
        pages.addArrangedSubview(page)
        page.widthAnchor.constraint(equalTo: pager.frameLayoutGuide.widthAnchor).isActive = true
    }

    private func button(symbol: String?, title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction { _ in action() })
        if let symbol {
            let configuration = UIImage.SymbolConfiguration(pointSize: 17, weight: .medium)
            button.setImage(UIImage(systemName: symbol, withConfiguration: configuration), for: .normal)
        } else {
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 20, weight: .medium)
        }
        button.tintColor = theme.text
        button.accessibilityLabel = title
        return button
    }
}
