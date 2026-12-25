import UIKit
import RefleksyCore

/// How the current text field wants to be typed into.
struct FieldTraits: Equatable {
    var autocorrects = true
    var capitalization = AutoCapitalization.sentences

    init() {}

    init(keyboardType: UIKeyboardType, autocorrection: UITextAutocorrectionType,
         capitalization: UITextAutocapitalizationType) {
        let isAddress = [.URL, .emailAddress, .webSearch, .twitter].contains(keyboardType)
        autocorrects = autocorrection != .no && !(isAddress && keyboardType != .webSearch && keyboardType != .twitter)
        switch capitalization {
        case .none: self.capitalization = .none
        case .words: self.capitalization = .words
        case .allCharacters: self.capitalization = .all
        default: self.capitalization = .sentences
        }
    }
}

/// The whole keyboard. The extension shows it, and so does the app's try-out field.
final class KeyboardRootView: UIInputView {
    var onGlobe: (() -> Void)?
    var onDismiss: (() -> Void)?
    var showsGlobe = false { didSet { if showsGlobe != oldValue { rebuildLayout() } } }
    var traits = FieldTraits() { didSet { if traits != oldValue { applyOptions() } } }

    private let engine: Engine
    private let options = Settings.shared
    private let keys = KeysView()
    private let words = WordsView()
    private var panel: SettingsPanel?
    private var page = KeyboardPage.letters
    private var height: NSLayoutConstraint!
    /// The field reports our own edits back to us half way through; those are ignored.
    private var isEditing = false
    /// Shown in place of the words until the next key.
    private var message: String?

    init(target: TextTarget) {
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        var personal: [Language: PersonalWords] = [:]
        for language in Language.allCases {
            personal[language] = PersonalWords(url: folder?.appendingPathComponent("words-\(language.rawValue).json"))
        }
        engine = Engine(target: target, language: Settings.shared.language, personal: personal)
        super.init(frame: CGRect(x: 0, y: 0, width: 390, height: 260), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        translatesAutoresizingMaskIntoConstraints = false
        buildViews()
        applyOptions()
        rebuildLayout()
        loadDictionaries()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func buildViews() {
        for view in [keys, words] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        height = heightAnchor.constraint(equalToConstant: 260)
        height.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            height,
            words.leadingAnchor.constraint(equalTo: leadingAnchor),
            words.trailingAnchor.constraint(equalTo: trailingAnchor),
            words.topAnchor.constraint(equalTo: topAnchor),
            words.heightAnchor.constraint(equalToConstant: WordsView.height),
            keys.leadingAnchor.constraint(equalTo: leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: trailingAnchor),
            keys.topAnchor.constraint(equalTo: topAnchor),
            keys.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        keys.delegate = self
    }

    private func loadDictionaries() {
        // The current language first, so that it is ready sooner.
        let order = [engine.language, engine.language.next]
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for language in order {
                guard let url = Bundle.main.url(forResource: language.rawValue, withExtension: "txt"),
                      let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { continue }
                let lexicon = Lexicon(language: language, data: data)
                DispatchQueue.main.async {
                    self?.engine.install(lexicon)
                    self?.refresh()
                }
            }
        }
    }

    // MARK: State

    func fieldChanged() {
        guard !isEditing else { return }
        message = nil
        engine.contextChanged()
        refresh()
    }

    private func edit(_ action: (Engine) -> Void) {
        isEditing = true
        message = nil
        action(engine)
        isEditing = false
        refresh()
    }

    private func refresh() {
        keys.shift = engine.shift
        words.show(engine.bar, notice: message ?? engine.notice)
    }

    private func applyOptions() {
        engine.autocorrects = options.autocorrects && traits.autocorrects
        engine.capitalization = options.capitalizes ? traits.capitalization : .none
        engine.optionsChanged()
        words.apply(options.theme)
        keys.theme = options.theme
        backgroundColor = options.theme.bands[options.showsBottomRow ? 3 : 2]
        updateHeight()
        refresh()
    }

    private func rebuildLayout() {
        keys.cancelTouches()
        keys.page = page
        keys.language = engine.language
        keys.layout = Layout.make(language: engine.language, page: page, showsGlobe: showsGlobe,
                                  showsBottomRow: options.showsBottomRow)
    }

    private func updateHeight() {
        let isLandscape = traitCollection.verticalSizeClass == .compact
        let row = isLandscape ? min(CGFloat(options.rowHeight), 38) : CGFloat(options.rowHeight)
        let keysHeight = KeysView.topInset + row * (options.showsBottomRow ? 4 : 3)
        // Settings need room even when the keyboard itself is low.
        height.constant = panel == nil ? keysHeight : max(keysHeight, isLandscape ? 160 : 260)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateHeight()
    }

    private func show(_ page: KeyboardPage) {
        self.page = page
        rebuildLayout()
    }

    private func showSettings() {
        guard panel == nil else { return }
        keys.cancelTouches()
        let panel = SettingsPanel()
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.onChange = { [weak self] in
            self?.applyOptions()
            self?.rebuildLayout()
        }
        panel.onForgetWords = { [weak self] in self?.engine.personal.values.forEach { $0.removeAll() } }
        panel.onClose = { [weak self] in
            guard let self else { return }
            self.panel?.removeFromSuperview()
            self.panel = nil
            self.page = .letters
            self.rebuildLayout()
            self.updateHeight()
            if !self.options.showsBottomRow { self.message = "Символы: свайп вправо на shift" }
            self.refresh()
        }
        addSubview(panel)
        NSLayoutConstraint.activate([
            panel.leadingAnchor.constraint(equalTo: leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: trailingAnchor),
            panel.topAnchor.constraint(equalTo: topAnchor),
            panel.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        self.panel = panel
        updateHeight()
    }
}

extension KeyboardRootView: KeysViewDelegate {
    func keysView(_ view: KeysView, tapped key: Key, at point: KeyPoint?) {
        switch key.kind {
        case .character(let c): edit { $0.type(c, at: point) }
        case .backspace: edit { $0.backspace() }
        case .enter: edit { $0.enter() }
        case .space:
            edit { $0.space() }
            if page != .letters { show(.letters) }
        case .shift: edit { $0.toggleShift() }
        case .globe: onGlobe?()
        case .page(let page): show(page)
        case .settings: showSettings()
        }
    }

    func keysView(_ view: KeysView, picked alternate: Character) {
        edit { $0.type(alternate) }
    }

    func keysView(_ view: KeysView, swiped swipe: Swipe, from key: Key) {
        switch (key.kind, swipe) {
        case (.space, .left), (.space, .right), (.shift, .up): return switchLanguage()
        case (.shift, .right): return show(.numbers)
        case (.shift, .down), (.page, .down): onGlobe?(); return
        case (.page, .right): return show(page == .letters ? .numbers : .letters)
        case (.backspace, .up): return edit { $0.enter() }
        case (.backspace, .down): onDismiss?(); return
        default: break
        }
        switch swipe {
        case .right:
            edit { $0.space() }
            if page != .letters { show(.letters) }
        case .left: edit { $0.deleteWord() }
        case .down: edit { options.invertsSwipes ? $0.previousOption() : $0.nextOption() }
        case .up: edit { options.invertsSwipes ? $0.nextOption() : $0.previousOption() }
        }
    }

    func keysViewLockedShift(_ view: KeysView) { edit { $0.lockShift() } }

    func keysView(_ view: KeysView, held key: Key) {
        guard key.kind == .shift else { return showSettings() }
        options.autocorrects.toggle()
        applyOptions()
        message = options.autocorrects ? "Автокоррекция включена" : "Автокоррекция выключена"
        refresh()
    }

    func keysView(_ view: KeysView, movedCursorBy columns: Int, rows: Int) {
        edit { engine in
            for _ in 0 ..< abs(rows) { engine.moveCursorVertically(down: rows > 0) }
            if columns != 0 { engine.moveCursor(by: columns) }
        }
    }

    private func switchLanguage() {
        edit { $0.switchLanguage() }
        options.language = engine.language
        page = .letters
        rebuildLayout()
        message = engine.language.title
        refresh()
    }
}
