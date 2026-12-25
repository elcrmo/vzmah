import UIKit
import RefleksyCore

/// Themes, fonts and colours, with a small keyboard on top that shows every change.
final class AppearancePanel: ListPanel {
    var onChange: (() -> Void)?

    private let options = Settings.shared
    private let preview: KeyboardPreview
    private let themes = ChipRow()
    private let fonts = ChipRow()
    private let fontNote = UILabel()
    private let colors = UIStackView()
    /// The colour being edited; its sliders are open.
    private var editedRole: ColorRole?

    init(showsPreview: Bool) {
        preview = KeyboardPreview()
        super.init(title: "Внешний вид", pinned: showsPreview ? preview : nil)
        build()
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func build() {
        add(caption("Тема"), themes)
        add(caption("Шрифт"), fonts)
        fontNote.numberOfLines = 0
        fontNote.font = .systemFont(ofSize: 14)
        fontNote.textColor = .secondaryLabel
        add(fontNote)
        addSlider("Размер букв", Settings.letterSizes, options.letterSize) { $0.letterSize = $1 }
        addSlider("Толщина букв", Settings.weightRange, Float(options.letterWeight)) { $0.letterWeight = Int($1) }
        addSlider("Размер слов", Settings.wordSizes, options.wordSize) { $0.wordSize = $1 }
        addSlider("Толщина слов", Settings.weightRange, Float(options.wordWeight)) { $0.wordWeight = Int($1) }
        add(caption("Цвета"), colors)
        colors.axis = .vertical
        colors.spacing = 10
    }

    private func add(_ views: UIView...) { views.forEach(stack.addArrangedSubview) }

    private func caption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .boldSystemFont(ofSize: 16)
        return label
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
            self.changed()
        }, for: .valueChanged)
        add(row(title, slider))
    }

    private func changed() {
        preview.refresh()
        onChange?()
    }

    private func refresh() {
        listThemes()
        listFonts()
        listColors()
        preview.refresh()
    }

    // MARK: Themes

    private func listThemes() {
        var chips = options.themes.map { theme in
            ChipRow.Chip(title: theme.name, isSelected: theme.name == options.theme.name) { [weak self] in
                self?.options.theme = theme
                self?.refresh()
                self?.onChange?()
            }
        }
        chips.append(ChipRow.Chip(title: "+ Своя", isSelected: false) { [weak self] in
            guard let self else { return }
            self.options.theme = self.ownCopy(of: self.options.theme)
            self.refresh()
            self.onChange?()
        })
        if options.theme.isCustom {
            chips.append(ChipRow.Chip(title: "Удалить тему", isSelected: false, isDestructive: true) { [weak self] in
                guard let self else { return }
                self.options.deleteTheme(self.options.theme)
                self.refresh()
                self.onChange?()
            })
        }
        themes.show(chips)
    }

    private func ownCopy(of theme: Theme) -> Theme {
        let names = Set(options.themes.map(\.name))
        var copy = theme
        copy.isCustom = true
        copy.name = (1...).lazy.map { "Своя \($0)" }.first { !names.contains($0) } ?? "Своя"
        return copy
    }

    // MARK: Fonts

    private func listFonts() {
        let choices = [(FontStore.system, "Системный"), (FontStore.rounded, "Округлый")]
            + options.fonts.map { ($0.id, $0.title) }
        var chips = choices.map { id, title in
            ChipRow.Chip(title: title, isSelected: id == options.font) { [weak self] in self?.choose(id) }
        }
        chips.append(ChipRow.Chip(title: "+ Из буфера", isSelected: false) { [weak self] in self?.importFont() })
        let isOwn = options.fonts.contains { $0.id == options.font }
        if isOwn {
            chips.append(ChipRow.Chip(title: "Удалить шрифт", isSelected: false, isDestructive: true) { [weak self] in
                guard let self else { return }
                let id = self.options.font
                self.options.fonts.removeAll { $0.id == id }
                FontStore.delete(id)
                self.choose(FontStore.system)
            })
        }
        fonts.show(chips)
        fontNote.text = isOwn ? "Толщина меняется только у системного и округлого шрифта."
            : "Свой шрифт: в приложении Refleksy выбери файл TTF или OTF, вернись сюда и нажми «+ Из буфера»."
    }

    private func choose(_ id: String) {
        options.font = id
        listFonts()
        changed()
    }

    private func importFont() {
        guard hasFullAccess() else {
            fontNote.text = "Чтобы взять шрифт из буфера, включи клавиатуре «Полный доступ» в настройках iPhone."
            return
        }
        guard let data = FontStore.fromClipboard(), let font = FontStore.save(data) else {
            fontNote.text = "В буфере нет шрифта. Сначала выбери файл в приложении Refleksy."
            return
        }
        options.fonts.removeAll { $0.id == font.id }
        options.fonts.append(font)
        choose(font.id)
    }

    var hasFullAccess: () -> Bool = { true }

    // MARK: Colours

    private func listColors() {
        colors.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for role in ColorRole.allCases {
            let swatch = Swatch(options.theme[role])
            let line = row(role.title, swatch)
            colors.addArrangedSubview(line)
            line.isUserInteractionEnabled = true
            line.addGestureRecognizer(ActionTap { [weak self] in
                guard let self else { return }
                self.editedRole = self.editedRole == role ? nil : role
                self.listColors()
            })
            guard role == editedRole else { continue }
            let editor = ColorEditor(options.theme[role])
            editor.onChange = { [weak self, weak swatch] color in
                swatch?.color = color
                self?.set(role, to: color)
            }
            colors.addArrangedSubview(editor)
        }
    }

    /// Changing a ready theme makes a copy of it, so the original stays.
    private func set(_ role: ColorRole, to color: UIColor) {
        let isNew = !options.theme.isCustom
        var theme = isNew ? ownCopy(of: options.theme) : options.theme
        theme[role] = color
        options.theme = theme
        if isNew { listThemes() }
        changed()
    }
}

/// A row of buttons that scrolls sideways.
final class ChipRow: UIScrollView {
    struct Chip {
        var title: String
        var isSelected: Bool
        var isDestructive = false
        var action: () -> Void
    }

    private let row = UIStackView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        showsHorizontalScrollIndicator = false
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor),
            row.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor),
            heightAnchor.constraint(equalToConstant: 34),
        ])
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func touchesShouldCancel(in view: UIView) -> Bool { true }

    func show(_ chips: [Chip]) {
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for chip in chips {
            var style = chip.isSelected ? UIButton.Configuration.filled() : UIButton.Configuration.gray()
            style.title = chip.title
            style.cornerStyle = .capsule
            style.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12)
            if chip.isDestructive { style.baseForegroundColor = .systemRed }
            row.addArrangedSubview(UIButton(configuration: style, primaryAction: UIAction { _ in chip.action() }))
        }
    }
}

private final class ActionTap: UITapGestureRecognizer {
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        super.init(target: nil, action: nil)
        addTarget(self, action: #selector(run))
    }

    @objc private func run() { action() }
}

private final class Swatch: UIView {
    var color: UIColor { didSet { backgroundColor = color } }

    init(_ color: UIColor) {
        self.color = color
        super.init(frame: .zero)
        backgroundColor = color
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor.systemGray.cgColor
        widthAnchor.constraint(equalToConstant: 44).isActive = true
        heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }
}

/// Four sliders: hue, saturation, brightness and opacity.
private final class ColorEditor: UIStackView {
    var onChange: ((UIColor) -> Void)?
    private var sliders: [UISlider] = []

    init(_ color: UIColor) {
        super.init(frame: .zero)
        axis = .vertical
        spacing = 4
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        color.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        let parts = [("Оттенок", hue), ("Насыщенность", saturation), ("Яркость", brightness), ("Непрозрачность", alpha)]
        for (title, value) in parts {
            let label = UILabel()
            label.text = title
            label.font = .systemFont(ofSize: 14)
            label.textColor = .secondaryLabel
            label.widthAnchor.constraint(equalToConstant: 120).isActive = true
            let slider = UISlider()
            slider.value = Float(value)
            slider.accessibilityLabel = title
            slider.addAction(UIAction { [weak self] _ in self?.report() }, for: .valueChanged)
            sliders.append(slider)
            addArrangedSubview(UIStackView(arrangedSubviews: [label, slider]))
        }
    }

    required init(coder: NSCoder) { fatalError("not used") }

    private func report() {
        let values = sliders.map { CGFloat($0.value) }
        onChange?(UIColor(hue: values[0], saturation: values[1], brightness: values[2], alpha: values[3]))
    }
}

/// A small keyboard that does nothing but show the current look.
private final class KeyboardPreview: UIView {
    private let keys = KeysView()
    private let words = WordsView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemGray3
        isUserInteractionEnabled = false
        for view in [keys, words] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
            view.leadingAnchor.constraint(equalTo: leadingAnchor).isActive = true
            view.trailingAnchor.constraint(equalTo: trailingAnchor).isActive = true
            view.topAnchor.constraint(equalTo: topAnchor).isActive = true
        }
        keys.bottomAnchor.constraint(equalTo: bottomAnchor).isActive = true
        words.heightAnchor.constraint(equalToConstant: WordsView.height).isActive = true
        heightAnchor.constraint(equalToConstant: 164).isActive = true
        words.show(Engine.Bar(items: ["превет", "привет", "приветы"], selected: 1), notice: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func refresh() {
        let look = Look(.shared)
        keys.look = look
        words.apply(look)
    }
}
