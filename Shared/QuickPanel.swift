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

    /// Nil for the user's own buttons: those keep the symbol they were made with.
    var packIcon: Icon? {
        switch action {
        case .copy: return .copy
        case .cut: return .cut
        case .paste: return .paste
        case .cursorStart: return .cursorStart
        case .cursorEnd: return .cursorEnd
        case .emoji: return .emoji
        case .hideKeyboard: return .hide
        case .settings: return .settings
        case .text: return nil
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
    private static let buttonsPerPage = 10

    var onButton: ((QuickButton) -> Void)?
    var onAdd: (() -> Void)?
    var onDigit: ((Character) -> Void)?
    /// A word offered as the next one was tapped.
    var onWord: ((Int) -> Void)?

    /// Lets a swipe that starts on a button turn the page.
    private final class Pager: UIScrollView {
        override func touchesShouldCancel(in view: UIView) -> Bool { true }
    }

    private let pager = Pager()
    private let pages = UIStackView()
    /// Words likely to come next, over the buttons while they are offered.
    private let words = UIStackView()
    /// Words put away with the buttons key; they stay away until others are offered.
    private var dismissed: [String] = []
    private var shownWords: [String] = []
    private var buttons: [QuickButton] = []
    private var look = Look(Settings.shared)
    private var fullHeight: NSLayoutConstraint!
    private var symbolSize: CGFloat = 17

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        pager.isPagingEnabled = true
        pager.showsHorizontalScrollIndicator = false
        pager.delaysContentTouches = false
        pager.translatesAutoresizingMaskIntoConstraints = false
        pages.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pager)
        words.translatesAutoresizingMaskIntoConstraints = false
        words.isHidden = true
        addSubview(words)
        pager.addSubview(pages)
        fullHeight = pager.heightAnchor.constraint(equalToConstant: 30)
        NSLayoutConstraint.activate([
            pager.leadingAnchor.constraint(equalTo: leadingAnchor),
            pager.trailingAnchor.constraint(equalTo: trailingAnchor),
            pager.topAnchor.constraint(equalTo: topAnchor),
            fullHeight,
            words.leadingAnchor.constraint(equalTo: leadingAnchor),
            words.trailingAnchor.constraint(equalTo: trailingAnchor),
            words.topAnchor.constraint(equalTo: topAnchor),
            words.heightAnchor.constraint(equalTo: pager.heightAnchor),
            pages.leadingAnchor.constraint(equalTo: pager.contentLayoutGuide.leadingAnchor),
            pages.trailingAnchor.constraint(equalTo: pager.contentLayoutGuide.trailingAnchor),
            pages.topAnchor.constraint(equalTo: pager.contentLayoutGuide.topAnchor),
            pages.bottomAnchor.constraint(equalTo: pager.contentLayoutGuide.bottomAnchor),
            pages.heightAnchor.constraint(equalTo: pager.frameLayoutGuide.heightAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ buttons: [QuickButton], look: Look, height: CGFloat) {
        guard buttons != self.buttons || look != self.look || height != fullHeight.constant || pages.arrangedSubviews.isEmpty else { return }
        fullHeight.constant = height
        symbolSize = min(17, height * 0.5)
        self.buttons = buttons
        self.look = look
        backgroundColor = look.band(0)
        pages.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var items = buttons.filter { !$0.isHidden }.map { item in
            button(image: image(item), title: item.title) { [weak self] in self?.onButton?(item) }
        }
        items.append(button(image: look.icons.image(.plus, size: symbolSize), title: "Своя кнопка") { [weak self] in self?.onAdd?() })
        for start in stride(from: 0, to: items.count, by: Self.buttonsPerPage) {
            var page: [UIView] = Array(items[start ..< min(start + Self.buttonsPerPage, items.count)])
            // A short later page keeps the button size of the first one.
            while start > 0, page.count < Self.buttonsPerPage { page.append(UIView()) }
            addPage(page)
        }
        addPage("1234567890".map { digit in
            button(image: nil, title: String(digit)) { [weak self] in self?.onDigit?(digit) }
        })
    }

    func showWords(_ offered: [String]) {
        if offered != dismissed { dismissed = [] }
        let offered = offered == dismissed ? [] : offered
        guard offered != shownWords || words.isHidden != offered.isEmpty else { return }
        shownWords = offered
        words.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let row = UIStackView()
        row.distribution = .fillEqually
        words.addArrangedSubview(row)
        for (index, word) in offered.enumerated() {
            let button = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in self?.onWord?(index) })
            button.setTitle(word, for: .normal)
            button.titleLabel?.font = look.wordFont.withSize(max(look.wordFont.pointSize + 3, 14))
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.tintColor = look.theme[.letters]
            button.accessibilityLabel = "Следующее слово: \(word)"
            row.addArrangedSubview(button)
        }
        if !offered.isEmpty {
            // The user's own buttons stay one tap away.
            let back = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in
                self?.dismissed = offered
                self?.showWords(offered)
            })
            back.setImage(UIImage(systemName: "square.grid.2x2", withConfiguration: UIImage.SymbolConfiguration(pointSize: symbolSize - 2)), for: .normal)
            back.tintColor = look.theme[.letters]
            back.accessibilityLabel = "Кнопки"
            back.widthAnchor.constraint(equalToConstant: 44).isActive = true
            words.addArrangedSubview(back)
        }
        words.isHidden = offered.isEmpty
        words.backgroundColor = look.band(0)
        pager.isHidden = !offered.isEmpty
    }

    private func addPage(_ views: [UIView]) {
        let page = UIStackView(arrangedSubviews: views)
        page.distribution = .fillEqually
        pages.addArrangedSubview(page)
        page.widthAnchor.constraint(equalTo: pager.frameLayoutGuide.widthAnchor).isActive = true
    }

    private func image(_ item: QuickButton) -> UIImage? {
        if let icon = item.packIcon { return look.icons.image(icon, size: symbolSize) }
        return UIImage(systemName: item.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: symbolSize, weight: .medium))
    }

    private func button(image: UIImage?, title: String, action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction { _ in action() })
        if let image {
            button.setImage(image, for: .normal)
        } else {
            button.setTitle(title, for: .normal)
            button.titleLabel?.font = look.letterFont.withSize(symbolSize + 2)
        }
        button.tintColor = look.theme[.letters]
        button.accessibilityLabel = title
        return button
    }
}
