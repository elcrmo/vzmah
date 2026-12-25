import UIKit
import RefleksyCore

/// Every option is free and open.
final class SettingsPanel: ListPanel {
    var onChange: (() -> Void)?
    var onForgetWords: (() -> Void)?
    var onAppearance: (() -> Void)?

    private let options = Settings.shared
    private let buttonList = UIStackView()
    private let sample = HeightSample()

    init() {
        super.init(title: "Настройки")
        build()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func build() {
        let look = UIButton(type: .system, primaryAction: UIAction(title: "Темы, шрифты и цвета") { [weak self] _ in
            self?.onAppearance?()
        })
        look.titleLabel?.font = .systemFont(ofSize: 16)
        look.contentHorizontalAlignment = .leading
        stack.addArrangedSubview(look)

        addSlider("Высота клавиш", Settings.rowHeights, options.rowHeight) { $0.rowHeight = $1 }
        addSwitch("Панель над клавишами", options.showsQuickPanel) { $0.showsQuickPanel = $1 }
        addSlider("Высота панели", Settings.panelHeights, options.panelHeight) { $0.panelHeight = $1 }
        stack.addArrangedSubview(sample)
        sample.refresh()
        addSwitch("Строка с пробелом", options.showsBottomRow) { $0.showsBottomRow = $1 }
        addGliding()
        addSwitch("Автокоррекция", options.autocorrects) { $0.autocorrects = $1 }
        addSwitch("Заглавная в начале предложения", options.capitalizes) { $0.capitalizes = $1 }
        addSlider("Длина свайпа", Settings.swipeLengths, options.swipeLength) { $0.swipeLength = $1 }
        addSwitch("Свайп вверх листает вперёд", options.invertsSwipes) { $0.invertsSwipes = $1 }

        let caption = UILabel()
        caption.text = "Кнопки на панели"
        caption.font = .boldSystemFont(ofSize: 16)
        stack.addArrangedSubview(caption)
        buttonList.axis = .vertical
        buttonList.spacing = 8
        stack.addArrangedSubview(buttonList)
        listButtons()

        let forget = UIButton(type: .system)
        forget.setTitle("Забыть выученные слова", for: .normal)
        forget.setTitleColor(.systemRed, for: .normal)
        forget.contentHorizontalAlignment = .leading
        forget.addAction(UIAction { [weak self, weak forget] _ in
            self?.onForgetWords?()
            forget?.setTitle("Слова забыты", for: .normal)
            forget?.isEnabled = false
        }, for: .touchUpInside)
        stack.addArrangedSubview(forget)
    }

    private func addGliding() {
        let toggle = UISwitch()
        toggle.isOn = options.glides
        toggle.addAction(UIAction { [weak self, weak toggle] _ in
            guard let self, let toggle else { return }
            self.options.glides = toggle.isOn
            self.onChange?()
        }, for: .valueChanged)
        stack.addArrangedSubview(row("Ввод, не отрывая пальца", toggle))

        let sides = UISegmentedControl(items: ["Слева", "Нет", "Справа"])
        sides.selectedSegmentIndex = Settings.Side.allCases.firstIndex(of: options.side) ?? 1
        sides.addAction(UIAction { [weak self, weak sides, weak toggle] _ in
            guard let self, let sides else { return }
            self.options.side = Settings.Side.allCases[sides.selectedSegmentIndex]
            toggle?.setOn(self.options.glides, animated: true)
            self.onChange?()
        }, for: .valueChanged)
        stack.addArrangedSubview(row("Одной рукой", sides))
    }

    private func listButtons() {
        buttonList.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let buttons = options.quickButtons
        for (index, item) in buttons.enumerated() {
            let up = iconButton("chevron.up", "Выше: \(item.title)") { [weak self] in
                self?.changeButtons { $0.swapAt(index, index - 1) }
                self?.listButtons()
            }
            up.isEnabled = index > 0
            let last: UIView
            if item.action == .text {
                let remove = iconButton("trash", "Удалить: \(item.title)") { [weak self] in
                    self?.changeButtons { $0.remove(at: index) }
                    self?.listButtons()
                }
                remove.tintColor = .systemRed
                last = remove
            } else {
                let toggle = UISwitch()
                toggle.isOn = !item.isHidden
                toggle.addAction(UIAction { [weak self, weak toggle] _ in
                    self?.changeButtons { $0[index].isHidden = toggle?.isOn == false }
                }, for: .valueChanged)
                last = toggle
            }
            let icon = UIImageView(image: UIImage(systemName: item.symbol))
            icon.tintColor = .label
            icon.contentMode = .center
            icon.widthAnchor.constraint(equalToConstant: 28).isActive = true
            let controls = UIStackView(arrangedSubviews: [up, last])
            controls.alignment = .center
            controls.spacing = 14
            let line = UIStackView(arrangedSubviews: [icon, row(item.title, controls)])
            line.spacing = 8
            buttonList.addArrangedSubview(line)
        }
    }

    private func changeButtons(_ change: (inout [QuickButton]) -> Void) {
        var buttons = options.quickButtons
        change(&buttons)
        options.quickButtons = buttons
        sample.refresh()
        onChange?()
    }

    private func addSlider(_ title: String, _ range: ClosedRange<Float>, _ value: Float,
                           _ apply: @escaping (Settings, Float) -> Void) {
        let slider = UISlider()
        slider.minimumValue = range.lowerBound
        slider.maximumValue = range.upperBound
        slider.value = value
        slider.widthAnchor.constraint(equalToConstant: 170).isActive = true
        slider.addAction(UIAction { [weak self, weak slider] _ in
            guard let self, let slider else { return }
            apply(self.options, slider.value.rounded())
            self.sample.refresh()
        }, for: .valueChanged)
        // The keyboard itself, and this list with it, changes only at the end of the drag.
        slider.addAction(UIAction { [weak self] _ in self?.onChange?() }, for: [.touchUpInside, .touchUpOutside, .touchCancel])
        stack.addArrangedSubview(row(title, slider))
    }

    private func addSwitch(_ title: String, _ value: Bool, _ apply: @escaping (Settings, Bool) -> Void) {
        addSwitch(title, value) { [weak self] isOn in
            guard let self else { return }
            apply(self.options, isOn)
            self.sample.refresh()
            self.onChange?()
        }
    }
}

/// The panel and the top row in their real size: the keyboard itself is hidden behind the settings.
private final class HeightSample: UIView {
    private let background = BackgroundView()
    private let panel = QuickPanel()
    private let keys = KeysView()
    private var panelHeight: NSLayoutConstraint!
    private var keysHeight: NSLayoutConstraint!
    private var height: NSLayoutConstraint!

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        layer.cornerRadius = 8
        backgroundColor = .systemGray3
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        for view in [background, panel, keys] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.leadingAnchor.constraint(equalTo: leadingAnchor).isActive = true
            view.trailingAnchor.constraint(equalTo: trailingAnchor).isActive = true
        }
        panelHeight = panel.heightAnchor.constraint(equalToConstant: 0)
        keysHeight = keys.heightAnchor.constraint(equalToConstant: 0)
        height = heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            panelHeight, keysHeight, height,
            background.topAnchor.constraint(equalTo: topAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),
            panel.topAnchor.constraint(equalTo: topAnchor),
            keys.topAnchor.constraint(equalTo: panel.bottomAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func refresh() {
        let options = Settings.shared, look = Look(options)
        let row = CGFloat(options.rowHeight)
        background.apply(look)
        panel.show(options.quickButtons, look: look, height: CGFloat(options.panelHeight))
        keys.look = look
        keys.topInset = KeysView.topInset(rowHeight: row, wordSize: CGFloat(options.wordSize))
        panelHeight.constant = options.showsQuickPanel ? CGFloat(options.panelHeight) : 0
        keysHeight.constant = keys.topInset + row * CGFloat(keys.layout.rows.count)
        height.constant = panelHeight.constant + keys.topInset + row
    }
}
