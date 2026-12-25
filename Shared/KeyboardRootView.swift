import UIKit
import RefleksyCore

/// How the current text field wants to be typed into.
struct FieldTraits: Equatable {
    var autocorrects = true
    var capitalization = AutoCapitalization.sentences
    var kind = FieldKind.text

    init() {}

    init(keyboardType: UIKeyboardType, content: UITextContentType?, autocorrection: UITextAutocorrectionType,
         capitalization: UITextAutocapitalizationType) {
        let isAddress = [.URL, .emailAddress, .webSearch, .twitter].contains(keyboardType)
        autocorrects = autocorrection != .no && !(isAddress && keyboardType != .webSearch && keyboardType != .twitter)
        // Many sign-in fields say what they hold only through the content type.
        if keyboardType == .emailAddress || content == .emailAddress { kind = .email }
        if keyboardType == .URL || content == .URL { kind = .url }
        if kind != .text { autocorrects = false }
        switch capitalization {
        case _ where kind != .text: self.capitalization = .none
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
    /// Whether the clipboard may be used. The app itself always may.
    var hasFullAccess: () -> Bool = { true }
    var showsGlobe = false { didSet { if showsGlobe != oldValue { rebuildLayout() } } }
    var traits = FieldTraits() {
        didSet {
            guard traits != oldValue else { return }
            if traits.kind != oldValue.kind { adaptToField() }
            applyOptions()
        }
    }

    private let engine: Engine
    private let target: TextTarget
    private let options = Settings.shared
    private let background = BackgroundView()
    private let keys = KeysView()
    private let words = WordsView()
    private let quickPanel = QuickPanel()
    /// Settings, emoji and other screens over the keys.
    private var overlay: UIView?
    private var page = KeyboardPage.letters
    private var height: NSLayoutConstraint!
    private var quickHeight: NSLayoutConstraint!
    private var wordsHeight: NSLayoutConstraint!
    /// The field reports our own edits back to us half way through; those are ignored.
    private var isEditing = false
    /// Counts edits, so that a cursor on its way to the start or end stops when typing goes on.
    private var editCount = 0
    /// Shown in place of the words until the next key.
    private var message: String?
    /// Text waiting for the key that becomes its shortcut.
    private var newShortcut: String?
    private var settingsObserver: NSObjectProtocol?

    init(target: TextTarget) {
        var personal: [Language: PersonalWords] = [:]
        for language in Language.allCases {
            personal[language] = PersonalWords(url: Backup.wordsURL(language))
            personal[language]?.onSave = Backup.saveSoon
        }
        self.target = target
        engine = Engine(target: target, language: Settings.shared.language, personal: personal)
        engine.preparesCorrections = true
        super.init(frame: CGRect(x: 0, y: 0, width: 390, height: 260), inputViewStyle: .keyboard)
        allowsSelfSizing = true
        translatesAutoresizingMaskIntoConstraints = false
        buildViews()
        applyOptions()
        rebuildLayout()
        loadDictionaries()
        Backup.saveSoon()
        settingsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { _ in Backup.saveSoon() }
    }

    deinit { if let settingsObserver { NotificationCenter.default.removeObserver(settingsObserver) } }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func buildViews() {
        for view in [background, quickPanel, keys, words] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        height = heightAnchor.constraint(equalToConstant: 260)
        height.priority = UILayoutPriority(999)
        wordsHeight = words.heightAnchor.constraint(equalToConstant: WordsView.height)
        quickHeight = quickPanel.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            height,
            quickHeight,
            wordsHeight,
            background.leadingAnchor.constraint(equalTo: leadingAnchor),
            background.trailingAnchor.constraint(equalTo: trailingAnchor),
            background.topAnchor.constraint(equalTo: topAnchor),
            background.bottomAnchor.constraint(equalTo: bottomAnchor),
            quickPanel.leadingAnchor.constraint(equalTo: leadingAnchor),
            quickPanel.trailingAnchor.constraint(equalTo: trailingAnchor),
            quickPanel.topAnchor.constraint(equalTo: topAnchor),
            words.leadingAnchor.constraint(equalTo: leadingAnchor),
            words.trailingAnchor.constraint(equalTo: trailingAnchor),
            words.topAnchor.constraint(equalTo: keys.topAnchor),
            keys.leadingAnchor.constraint(equalTo: leadingAnchor),
            keys.trailingAnchor.constraint(equalTo: trailingAnchor),
            keys.topAnchor.constraint(equalTo: quickPanel.bottomAnchor),
            keys.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        keys.delegate = self
        quickPanel.onButton = { [weak self] in self?.perform($0) }
        quickPanel.onAdd = { [weak self] in self?.addQuickButton() }
        quickPanel.onDigit = { [weak self] digit in self?.edit { $0.type(digit) } }
        let hide = UISwipeGestureRecognizer(target: self, action: #selector(hideQuickPanel))
        hide.direction = .down
        hide.numberOfTouchesRequired = 2
        quickPanel.addGestureRecognizer(hide)
    }

    @objc private func hideQuickPanel() { setQuickPanel(shown: false) }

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

    /// The window gets its gestures only once the keyboard is on screen.
    func didAppear() {
        keys.receiveTouchesAtOnce()
        keys.prepareSymbols()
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
        editCount += 1
        message = nil
        action(engine)
        isEditing = false
        refresh()
    }

    private func refresh() {
        keys.shift = engine.shift
        words.show(engine.bar, notice: newShortcut == nil ? message ?? engine.notice : "Нажми клавишу для ярлыка")
        if engine.notice != nil { hideNotice(after: 0.5) }
    }

    /// The words come back soon after "Выучено …".
    private func hideNotice(after delay: TimeInterval) {
        let edits = editCount
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.editCount == edits, self.engine.notice != nil else { return }
            self.engine.clearNotice()
            self.refresh()
        }
    }

    /// Address fields always have the bottom row: it holds "@" or "/".
    private var showsBottomRow: Bool { options.showsBottomRow || traits.kind != .text }

    /// Addresses are typed in English; afterwards the usual language returns.
    private func adaptToField() {
        let language = traits.kind == .text ? options.language : .english
        if engine.language != language { engine.use(language) }
        page = .letters
        rebuildLayout()
    }

    private func applyOptions() {
        engine.autocorrects = options.autocorrects && traits.autocorrects
        engine.capitalization = options.capitalizes ? traits.capitalization : .none
        engine.optionsChanged()
        let look = Look(options)
        words.apply(look)
        keys.look = look
        keys.swipeLength = options.swipeLength
        background.apply(look)
        quickPanel.show(options.quickButtons, look: look, height: CGFloat(options.panelHeight))
        updateHeight()
        refresh()
    }

    private func rebuildLayout() {
        keys.page = page
        keys.language = engine.language
        keys.layout = Layout.make(language: engine.language, page: page, showsGlobe: showsGlobe,
                                  showsBottomRow: showsBottomRow, field: traits.kind)
        keys.carryTouchesOver()
    }

    private func updateHeight() {
        let isLandscape = traitCollection.verticalSizeClass == .compact
        let row = isLandscape ? min(CGFloat(options.rowHeight), 38) : CGFloat(options.rowHeight)
        quickHeight.constant = options.showsQuickPanel ? CGFloat(options.panelHeight) : 0
        keys.topInset = KeysView.topInset(rowHeight: row, wordSize: CGFloat(options.wordSize))
        wordsHeight.constant = WordsView.height(wordSize: CGFloat(options.wordSize))
        let fullHeight = quickHeight.constant + keys.topInset + row * (showsBottomRow ? 4 : 3)
        // Lists need room even when the keyboard itself is low.
        let isRoomy = overlay == nil || overlay is EmojiPanel
        let listHeight: CGFloat = overlay is AppearancePanel || overlay is SettingsPanel ? 440 : 260
        height.constant = isRoomy ? fullHeight : max(fullHeight, isLandscape ? 160 : listHeight)
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        updateHeight()
    }

    private func show(_ page: KeyboardPage) {
        self.page = page
        rebuildLayout()
    }

    // MARK: Screens over the keys

    private func present(_ view: UIView) {
        guard overlay == nil else { return }
        keys.cancelTouches()
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: leadingAnchor),
            view.trailingAnchor.constraint(equalTo: trailingAnchor),
            view.topAnchor.constraint(equalTo: topAnchor),
            view.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        overlay = view
        setKeysHidden(true)
        updateHeight()
    }

    private func dismissOverlay(message: String? = nil) {
        overlay?.removeFromSuperview()
        overlay = nil
        setKeysHidden(false)
        page = .letters
        rebuildLayout()
        updateHeight()
        self.message = message
        refresh()
    }

    /// Screens may be see-through, but only down to the background.
    private func setKeysHidden(_ isHidden: Bool) {
        for view in [quickPanel, keys, words] { view.isHidden = isHidden }
    }

    private func showSettings() {
        let settings = SettingsPanel()
        settings.onChange = { [weak self] in
            self?.applyOptions()
            self?.rebuildLayout()
        }
        settings.onForgetWords = { [weak self] in self?.engine.personal.values.forEach { $0.removeAll() } }
        settings.onClose = { [weak self] in
            guard let self else { return }
            self.dismissOverlay(message: self.options.showsBottomRow ? nil : "Символы: свайп вправо на shift")
        }
        settings.onAppearance = { [weak self] in
            self?.dismissOverlay()
            self?.showAppearance()
        }
        present(settings)
    }

    private func showAppearance() {
        let panel = AppearancePanel(showsPreview: traitCollection.verticalSizeClass != .compact)
        panel.hasFullAccess = hasFullAccess
        panel.onChange = { [weak self] in self?.applyOptions() }
        panel.onClose = { [weak self] in self?.dismissOverlay() }
        present(panel)
    }

    private func showEmoji() {
        let emoji = EmojiPanel(look: Look(options), lettersTitle: engine.language == .russian ? "АБВ" : "ABC")
        emoji.onPick = { [weak self] text in
            self?.options.noteEmoji(text)
            self?.edit { $0.insert(text) }
        }
        emoji.onBackspace = { [weak self] in self?.edit { $0.backspace() } }
        emoji.onClose = { [weak self] in self?.dismissOverlay() }
        present(emoji)
    }

    // MARK: Shortcuts

    private func showShortcuts() {
        let draft = QuickButton.draftText(in: target)
        let list = ShortcutsPanel(draft: draft)
        list.onAdd = { [weak self] in
            self?.newShortcut = draft
            self?.dismissOverlay()
        }
        list.onInsert = { [weak self] text in
            self?.dismissOverlay()
            self?.edit { $0.insert(text) }
        }
        list.onClose = { [weak self] in self?.dismissOverlay() }
        present(list)
    }

    /// True if the key was wanted for a new shortcut, so it types nothing.
    private func takeForShortcut(_ character: Character?) -> Bool {
        guard let text = newShortcut else { return false }
        newShortcut = nil
        if let character {
            options.shortcuts[String(character)] = text
            say("Ярлык: свайп вниз на «\(character)»")
        } else {
            say("Ярлык не добавлен")
        }
        return true
    }

    // MARK: Panel above the keys

    private func setQuickPanel(shown: Bool) {
        guard options.showsQuickPanel != shown else { return }
        options.showsQuickPanel = shown
        updateHeight()
    }

    private func addQuickButton() {
        let text = QuickButton.draftText(in: target)
        guard !text.isEmpty else { return say("Сначала напиши текст кнопки, потом «+»") }
        let maker = ButtonMaker(text: text)
        maker.onDone = { [weak self] button in
            guard let self else { return }
            if let button {
                self.options.quickButtons.insert(button, at: 0)
                self.applyOptions()
            }
            self.dismissOverlay(message: button == nil ? nil : "Кнопка добавлена на панель")
        }
        present(maker)
    }

    private func perform(_ button: QuickButton) {
        switch button.action {
        case .text: edit { $0.insert(button.text) }
        case .settings: showSettings()
        case .emoji: showEmoji()
        case .hideKeyboard: onDismiss?()
        case .cursorStart: walkCursor(by: -10_000)
        case .cursorEnd: walkCursor(by: 10_000)
        case .copy, .cut, .paste:
            guard hasFullAccess() else { return say("Нужен «Полный доступ» в настройках iPhone") }
            useClipboard(button.action)
        }
    }

    private func useClipboard(_ action: QuickButton.Action) {
        if action == .paste {
            guard let text = UIPasteboard.general.string, !text.isEmpty else { return say("В буфере нет текста") }
            return edit { $0.insert(text) }
        }
        let text = target.selectedText
        guard !text.isEmpty else { return say("Сначала выдели текст") }
        UIPasteboard.general.string = text
        if action == .cut { edit { $0.backspace() } }
        say(action == .cut ? "Вырезано" : "Скопировано")
    }

    /// The field shows the keyboard only the text near the cursor, so a long way takes several steps.
    private func walkCursor(by distance: Int, stuck: Int = 0, stepsLeft: Int = 300) {
        let before = target.textBeforeCursor, after = target.textAfterCursor
        edit { $0.moveCursor(by: distance) }
        let edits = editCount
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
            guard let self, stepsLeft > 0, self.editCount == edits else { return }
            let hasMoved = self.target.textBeforeCursor != before || self.target.textAfterCursor != after
            // Blank lines look alike, so one step without a change is not the end yet.
            if hasMoved || stuck < 3 {
                self.walkCursor(by: distance, stuck: hasMoved ? 0 : stuck + 1, stepsLeft: stepsLeft - 1)
            }
        }
    }

    private func say(_ text: String) {
        message = text
        refresh()
    }
}

extension KeyboardRootView: KeysViewDelegate {
    func keysView(_ view: KeysView, tapped key: Key, at point: KeyPoint?) {
        switch key.kind {
        case .page(let page): return show(page)
        case .character(let c): if takeForShortcut(c) { return }
        default: if takeForShortcut(nil) { return }
        }
        switch key.kind {
        case .character(let c): edit { $0.type(c, at: point) }
        case .backspace: edit { $0.backspace() }
        case .enter: edit { $0.enter() }
        case .space:
            keys.flashMiddleRow()
            edit { $0.space() }
            if page != .letters { show(.letters) }
        case .shift: edit { $0.toggleShift() }
        case .globe: onGlobe?()
        case .settings: showSettings()
        case .page: break
        }
    }

    func keysView(_ view: KeysView, picked alternate: Character) {
        if takeForShortcut(alternate) { return }
        edit { $0.type(alternate) }
    }

    func keysView(_ view: KeysView, swiped swipe: Swipe, from key: Key) {
        if takeForShortcut(nil) { return }
        if swipe == .down, case .character(let c) = key.kind, let text = options.shortcuts[String(c)] {
            return edit { $0.insert(text) }
        }
        switch (key.kind, swipe) {
        case (.backspace, .left): return showEmoji()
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
            keys.flashMiddleRow()
            edit { $0.space() }
            if page != .letters { show(.letters) }
        case .left:
            keys.flashMiddleRow(.left)
            edit { $0.deleteWord() }
        case .down:
            keys.flashMiddleRow(.down)
            edit { options.invertsSwipes ? $0.previousOption() : $0.nextOption() }
        case .up:
            keys.flashMiddleRow(.up)
            edit { options.invertsSwipes ? $0.nextOption() : $0.previousOption() }
        }
    }

    func keysViewLockedShift(_ view: KeysView) { edit { $0.lockShift() } }

    func keysView(_ view: KeysView, held key: Key) {
        if key.kind == .backspace { return showShortcuts() }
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

    func keysView(_ view: KeysView, swipedWithTwoFingers swipe: Swipe) { setQuickPanel(shown: swipe == .up) }

    private func switchLanguage() {
        edit { $0.use($0.language.next) }
        if traits.kind == .text { options.language = engine.language }
        page = .letters
        rebuildLayout()
        // The space key shows the change itself.
        message = showsBottomRow ? nil : engine.language.title
        refresh()
    }
}
