import UIKit

/// Emoji in place of the keys. A swipe down or the letters key closes it.
final class EmojiPanel: UIView {
    var onPick: ((String) -> Void)?
    var onBackspace: (() -> Void)?
    var onClose: (() -> Void)?

    private static let categories: [[String]] = {
        guard let url = Bundle.main.url(forResource: "emoji", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").map { $0.split(separator: " ").map(String.init) }
    }()
    /// The emoji that come in skin tones.
    private static let toneBases: Set<String> = {
        guard let url = Bundle.main.url(forResource: "emoji-tones", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return Set(text.split(whereSeparator: \.isWhitespace).map(String.init))
    }()

    /// The tone goes right after the first character, in place of a variation selector there.
    static func toned(_ emoji: String, _ tone: Int) -> String {
        guard (1 ... 5).contains(tone), let first = emoji.unicodeScalars.first,
              let modifier = Unicode.Scalar(0x1F3FA + tone) else { return emoji }
        var rest = Array(emoji.unicodeScalars.dropFirst())
        if rest.first == "\u{FE0F}" { rest.removeFirst() }
        var scalars = String.UnicodeScalarView()
        scalars.append(first)
        scalars.append(modifier)
        scalars.append(contentsOf: rest)
        return String(scalars)
    }

    private func shown(_ emoji: String) -> String {
        Self.toneBases.contains(emoji) ? Self.toned(emoji, Settings.shared.emojiTones[emoji] ?? 0) : emoji
    }

    /// Recent ones first, then the categories in the order of emoji.txt.
    private static let tabs = [
        ("clock", "Недавние"), ("face.smiling", "Смайлики"), ("person", "Люди"), ("pawprint", "Природа"),
        ("fork.knife", "Еда"), ("sportscourt", "Активности"), ("car", "Путешествия"), ("lightbulb", "Предметы"),
        ("heart", "Символы"), ("flag", "Флаги"),
    ]

    private final class Cell: UICollectionViewCell {
        let label = UILabel()
        override init(frame: CGRect) {
            super.init(frame: frame)
            label.font = .systemFont(ofSize: 30)
            label.textAlignment = .center
            label.frame = contentView.bounds
            label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            contentView.addSubview(label)
            let pressed = UIView()
            pressed.backgroundColor = .systemGray.withAlphaComponent(0.35)
            pressed.layer.cornerRadius = 8
            selectedBackgroundView = pressed
        }
        required init?(coder: NSCoder) { fatalError("not used") }
    }

    private let sections = [Settings.shared.recentEmoji] + EmojiPanel.categories
    private let flow = UICollectionViewFlowLayout()
    private lazy var grid = UICollectionView(frame: .zero, collectionViewLayout: flow)
    private var tabButtons: [UIButton] = []
    private let theme: Theme
    /// The skin tones of one emoji, while a finger holds it.
    private var tones: UIView?

    init(look: Look, lettersTitle: String) {
        let theme = look.theme
        self.theme = theme
        super.init(frame: .zero)
        backgroundColor = look.band(0)
        flow.scrollDirection = .horizontal
        flow.minimumLineSpacing = 0
        flow.minimumInteritemSpacing = 0
        grid.backgroundColor = .clear
        grid.showsHorizontalScrollIndicator = false
        grid.dataSource = self
        grid.delegate = self
        grid.register(Cell.self, forCellWithReuseIdentifier: "emoji")

        let bar = UIStackView()
        bar.distribution = .fillEqually
        let letters = barButton(title: lettersTitle, label: "Буквы", theme) { [weak self] in self?.onClose?() }
        bar.addArrangedSubview(letters)
        for (index, tab) in Self.tabs.enumerated() where sections.indices.contains(index) && !sections[index].isEmpty {
            let button = barButton(symbol: tab.0, label: tab.1, theme) { [weak self] in self?.open(index) }
            button.tag = index
            tabButtons.append(button)
            bar.addArrangedSubview(button)
        }
        bar.addArrangedSubview(barButton(symbol: "delete.left", label: "Стереть", theme) { [weak self] in self?.onBackspace?() })

        for view in [grid, bar] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            grid.leadingAnchor.constraint(equalTo: leadingAnchor),
            grid.trailingAnchor.constraint(equalTo: trailingAnchor),
            grid.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            grid.bottomAnchor.constraint(equalTo: bar.topAnchor),
            bar.leadingAnchor.constraint(equalTo: leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.heightAnchor.constraint(equalToConstant: 42),
        ])
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(held(_:)))
        hold.minimumPressDuration = 0.4
        grid.addGestureRecognizer(hold)
        let close = UISwipeGestureRecognizer(target: self, action: #selector(swipedDown))
        close.direction = .down
        close.delegate = self
        addGestureRecognizer(close)
        markTab()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Whole rows of about 44 points, whatever the keyboard's height is.
        let height = grid.bounds.height
        guard height > 0 else { return }
        let side = (height / max((height / 44).rounded(.down), 1)).rounded(.down)
        let size = CGSize(width: 44, height: side)
        if flow.itemSize != size { flow.itemSize = size }
    }

    @objc private func swipedDown() { onClose?() }

    @objc private func held(_ hold: UILongPressGestureRecognizer) {
        guard hold.state == .began, let path = grid.indexPathForItem(at: hold.location(in: grid)),
              let cell = grid.cellForItem(at: path) else { return }
        let base = sections[path.section][path.item]
        guard Self.toneBases.contains(base) else { return }
        showTones(of: base, over: cell.convert(cell.bounds, to: self))
    }

    private func showTones(of base: String, over place: CGRect) {
        hideTones()
        let row = UIStackView()
        row.distribution = .fillEqually
        row.backgroundColor = theme[.row3].withAlphaComponent(1)
        row.layer.cornerRadius = 10
        row.layer.shadowOpacity = 0.25
        row.layer.shadowRadius = 6
        let chosen = Settings.shared.emojiTones[base] ?? 0
        for tone in 0 ... 5 {
            let emoji = Self.toned(base, tone)
            let button = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in
                Settings.shared.emojiTones[base] = tone == 0 ? nil : tone
                self?.hideTones()
                self?.grid.reloadData()
                self?.onPick?(emoji)
            })
            button.setTitle(emoji, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 28)
            button.accessibilityLabel = tone == 0 ? "Без оттенка" : "Оттенок \(tone)"
            if tone == chosen {
                button.backgroundColor = theme[.pressedKey]
                button.layer.cornerRadius = 8
            }
            row.addArrangedSubview(button)
        }
        let width = min(6 * 44, bounds.width - 8), height: CGFloat = 46
        let x = min(max(place.midX - width / 2, 4), bounds.width - width - 4)
        let y = place.minY - height - 4 >= 0 ? place.minY - height - 4 : place.maxY + 4
        row.frame = CGRect(x: x, y: y, width: width, height: height)
        addSubview(row)
        tones = row
    }

    private func hideTones() {
        tones?.removeFromSuperview()
        tones = nil
    }

    private func open(_ section: Int) {
        guard let place = grid.layoutAttributesForItem(at: IndexPath(item: 0, section: section)) else { return }
        let furthest = max(grid.contentSize.width - grid.bounds.width, 0)
        grid.setContentOffset(CGPoint(x: min(place.frame.minX, furthest), y: 0), animated: false)
        markTab()
    }

    private func markTab() {
        let section = grid.indexPathsForVisibleItems.min()?.section ?? tabButtons.first?.tag
        for button in tabButtons { button.alpha = button.tag == section ? 1 : 0.5 }
    }

    private func barButton(title: String? = nil, symbol: String? = nil, label: String, _ theme: Theme,
                           action: @escaping () -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction { _ in action() })
        if let symbol {
            let configuration = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
            button.setImage(UIImage(systemName: symbol, withConfiguration: configuration), for: .normal)
        }
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 14, weight: .medium)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.tintColor = theme[.letters]
        button.accessibilityLabel = label
        return button
    }
}

extension EmojiPanel: UICollectionViewDataSource, UICollectionViewDelegate, UIGestureRecognizerDelegate {
    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "emoji", for: indexPath)
        (cell as? Cell)?.label.text = shown(sections[indexPath.section][indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        hideTones()
        onPick?(shown(sections[indexPath.section][indexPath.item]))
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        markTab()
        hideTones()
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
