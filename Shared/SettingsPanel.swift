import UIKit
import RefleksyCore

/// Settings shown in place of the keys. Every option is free and open.
final class SettingsPanel: UIView {
    var onChange: (() -> Void)?
    var onForgetWords: (() -> Void)?
    var onClose: (() -> Void)?

    private let options = Settings.shared
    private let stack = UIStackView()
    private let buttonList = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemBackground
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 14
        addSubview(scroll)
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32),
        ])
        build()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func build() {
        let done = UIButton(type: .system, primaryAction: UIAction(title: "Готово") { [weak self] _ in self?.onClose?() })
        done.titleLabel?.font = .boldSystemFont(ofSize: 17)
        stack.addArrangedSubview(row("Настройки", done, bold: true))

        let slider = UISlider()
        slider.minimumValue = Settings.rowHeights.lowerBound
        slider.maximumValue = Settings.rowHeights.upperBound
        slider.value = options.rowHeight
        slider.isContinuous = false
        slider.widthAnchor.constraint(equalToConstant: 170).isActive = true
        slider.addAction(UIAction { [weak self, weak slider] _ in
            guard let self, let slider else { return }
            self.options.rowHeight = slider.value.rounded()
            self.onChange?()
        }, for: .valueChanged)
        stack.addArrangedSubview(row("Высота клавиш", slider))

        let themes = UISegmentedControl(items: Theme.all.map(\.name))
        themes.selectedSegmentIndex = Theme.all.firstIndex { $0.name == options.theme.name } ?? 0
        themes.addAction(UIAction { [weak self, weak themes] _ in
            guard let self, let themes else { return }
            self.options.theme = Theme.all[themes.selectedSegmentIndex]
            self.onChange?()
        }, for: .valueChanged)
        stack.addArrangedSubview(themes)

        addSwitch("Строка с пробелом", options.showsBottomRow) { $0.showsBottomRow = $1 }
        addSwitch("Панель над клавишами", options.showsQuickPanel) { $0.showsQuickPanel = $1 }
        addSwitch("Автокоррекция", options.autocorrects) { $0.autocorrects = $1 }
        addSwitch("Заглавная в начале предложения", options.capitalizes) { $0.capitalizes = $1 }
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

    private func listButtons() {
        buttonList.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let buttons = options.quickButtons
        for (index, item) in buttons.enumerated() {
            let up = iconButton("chevron.up", "Выше: \(item.title)") { $0.swapAt(index, index - 1) }
            up.isEnabled = index > 0
            let last: UIView
            if item.action == .text {
                let remove = iconButton("trash", "Удалить: \(item.title)") { $0.remove(at: index) }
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

    private func iconButton(_ symbol: String, _ label: String, change: @escaping (inout [QuickButton]) -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in
            self?.changeButtons(change)
            self?.listButtons()
        })
        button.setImage(UIImage(systemName: symbol), for: .normal)
        button.accessibilityLabel = label
        button.widthAnchor.constraint(equalToConstant: 36).isActive = true
        button.heightAnchor.constraint(equalToConstant: 32).isActive = true
        return button
    }

    private func changeButtons(_ change: (inout [QuickButton]) -> Void) {
        var buttons = options.quickButtons
        change(&buttons)
        options.quickButtons = buttons
        onChange?()
    }

    private func addSwitch(_ title: String, _ value: Bool, _ apply: @escaping (Settings, Bool) -> Void) {
        let toggle = UISwitch()
        toggle.isOn = value
        toggle.addAction(UIAction { [weak self, weak toggle] _ in
            guard let self, let toggle else { return }
            apply(self.options, toggle.isOn)
            self.onChange?()
        }, for: .valueChanged)
        stack.addArrangedSubview(row(title, toggle))
    }

    private func row(_ title: String, _ control: UIView, bold: Bool = false) -> UIView {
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
}
