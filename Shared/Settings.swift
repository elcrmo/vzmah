import UIKit
import RefleksyCore

/// Preferences. They live in the keyboard's own container, so no App Group and no
/// Full Access is needed.
final class Settings {
    static let shared = Settings()
    private let store = UserDefaults.standard

    static let rowHeights: ClosedRange<Float> = 40 ... 72
    static let letterSizes: ClosedRange<Float> = 16 ... 32
    static let wordSizes: ClosedRange<Float> = 9 ... 18
    static let weightRange: ClosedRange<Float> = 0 ... 6
    static let panelHeights: ClosedRange<Float> = 24 ... 48
    static let swipeLengths: ClosedRange<Float> = 16 ... 70
    static let percent: ClosedRange<Float> = 0 ... 100

    /// Where the keyboard stands: narrow at one side for typing with one hand.
    enum Side: String, CaseIterable { case left, both, right }

    enum Sound: String, CaseIterable {
        case off, system, click, knock, typewriter
        var title: String {
            switch self {
            case .off: return "Нет"
            case .system: return "Apple"
            case .click: return "Щелчок"
            case .knock: return "Тук"
            case .typewriter: return "Машинка"
            }
        }
    }

    enum Haptic: String, CaseIterable {
        case off, rigid, soft, medium, double
        var title: String {
            switch self {
            case .off: return "Нет"
            case .rigid: return "Чёткая"
            case .soft: return "Мягкая"
            case .medium: return "Обычная"
            case .double: return "Двойная"
            }
        }
        var style: UIImpactFeedbackGenerator.FeedbackStyle? {
            switch self {
            case .off: return nil
            case .rigid: return .rigid
            case .soft: return .soft
            case .medium, .double: return .medium
            }
        }
    }

    private init() {
        Backup.restoreIfNeeded(into: store)
        store.register(defaults: [
            "rowHeight": 54, "letterSize": 23, "wordSize": 11, "letterWeight": 3, "wordWeight": 3, "autocorrects": true,
            "panelHeight": 30, "glides": false, "predicts": true, "isSplit": false, "sound": Sound.off.rawValue, "soundVolume": 60, "soundsOnSwipes": false, "haptic": Haptic.off.rawValue, "hapticStrength": 60, "vibratesOnKeys": true, "vibratesOnSwipes": true, "swipeLength": GestureClassifier.usualLength, "tint": 35, "blur": 0, "jump": 70, "highlightsKeys": false, "hasGlassKeys": false,
            "capitalizes": true, "invertsSwipes": false, "showsBottomRow": true, "showsQuickPanel": true, "language": Language.russian.rawValue,
        ])
        #if targetEnvironment(simulator)
        // For the tests: a test that failed half way may have left a mode on.
        if store.bool(forKey: "resetsModes") { ["glides", "isSplit", "side"].forEach(store.removeObject) }
        #endif
    }

    var rowHeight: Float {
        get { clamp("rowHeight", Self.rowHeights) }
        set { store.set(newValue, forKey: "rowHeight") }
    }
    /// Setting a theme of the user's own also saves its colours.
    var theme: Theme {
        get { themes.first { $0.name == store.string(forKey: "theme") } ?? Theme.builtIn[0] }
        set {
            store.set(newValue.name, forKey: "theme")
            guard newValue.isCustom else { return }
            if let index = ownThemes.firstIndex(where: { $0.name == newValue.name }) {
                ownThemes[index] = newValue
            } else {
                ownThemes.append(newValue)
            }
        }
    }
    var themes: [Theme] { Theme.builtIn + ownThemes }
    private var ownThemes: [Theme] {
        get { load("ownThemes") ?? [] }
        set { save(newValue, "ownThemes") }
    }
    func deleteTheme(_ theme: Theme) {
        ownThemes.removeAll { $0.name == theme.name }
        store.removeObject(forKey: "theme")
    }
    /// A FontStore id.
    var font: String {
        get { store.string(forKey: "font") ?? FontStore.system }
        set { store.set(newValue, forKey: "font") }
    }
    var fonts: [FontStore.Item] {
        get { load("fonts") ?? [] }
        set { save(newValue, "fonts") }
    }
    var letterSize: Float {
        get { clamp("letterSize", Self.letterSizes) }
        set { store.set(newValue, forKey: "letterSize") }
    }
    var wordSize: Float {
        get { clamp("wordSize", Self.wordSizes) }
        set { store.set(newValue, forKey: "wordSize") }
    }
    /// Indices in Look.weights.
    var letterWeight: Int {
        get { Int(clamp("letterWeight", Self.weightRange)) }
        set { store.set(newValue, forKey: "letterWeight") }
    }
    var wordWeight: Int {
        get { Int(clamp("wordWeight", Self.weightRange)) }
        set { store.set(newValue, forKey: "wordWeight") }
    }
    var panelHeight: Float {
        get { clamp("panelHeight", Self.panelHeights) }
        set { store.set(newValue, forKey: "panelHeight") }
    }
    var background: Background {
        get { Background(rawValue: store.string(forKey: "background") ?? "") ?? .theme }
        set { store.set(newValue.rawValue, forKey: "background") }
    }
    var icons: IconSet {
        get { IconSet(rawValue: store.string(forKey: "icons") ?? "") ?? .system }
        set { store.set(newValue.rawValue, forKey: "icons") }
    }
    /// Grows with every new photo; 0 if there is none.
    var photoVersion: Int {
        get { store.integer(forKey: "photoVersion") }
        set { store.set(newValue, forKey: "photoVersion") }
    }
    var tint: Float {
        get { clamp("tint", Self.percent) }
        set { store.set(newValue, forKey: "tint") }
    }
    var blur: Float {
        get { clamp("blur", Self.percent) }
        set { store.set(newValue, forKey: "blur") }
    }
    /// How high a pressed letter jumps, in percent of the key height.
    var jump: Float {
        get { clamp("jump", Self.percent) }
        set { store.set(newValue, forKey: "jump") }
    }
    var highlightsKeys: Bool {
        get { store.bool(forKey: "highlightsKeys") }
        set { store.set(newValue, forKey: "highlightsKeys") }
    }
    var hasGlassKeys: Bool {
        get { store.bool(forKey: "hasGlassKeys") }
        set { store.set(newValue, forKey: "hasGlassKeys") }
    }
    var autocorrects: Bool {
        get { store.bool(forKey: "autocorrects") }
        set { store.set(newValue, forKey: "autocorrects") }
    }
    var capitalizes: Bool {
        get { store.bool(forKey: "capitalizes") }
        set { store.set(newValue, forKey: "capitalizes") }
    }
    var invertsSwipes: Bool {
        get { store.bool(forKey: "invertsSwipes") }
        set { store.set(newValue, forKey: "invertsSwipes") }
    }
    /// How far a finger has to go before it is a swipe, in points.
    var swipeLength: Float {
        get { clamp("swipeLength", Self.swipeLengths) }
        set { store.set(newValue, forKey: "swipeLength") }
    }
    var side: Side {
        get { Side(rawValue: store.string(forKey: "side") ?? "") ?? .both }
        set { store.set(newValue.rawValue, forKey: "side") }
    }
    /// Whether words are drawn without lifting the finger.
    var glides: Bool {
        get { store.bool(forKey: "glides") }
        set { store.set(newValue, forKey: "glides") }
    }
    /// Words likely to come next, on the panel above the keys.
    var predicts: Bool {
        get { store.bool(forKey: "predicts") }
        set { store.set(newValue, forKey: "predicts") }
    }
    /// The keys apart in two halves, for two thumbs.
    var isSplit: Bool {
        get { store.bool(forKey: "isSplit") }
        set { store.set(newValue, forKey: "isSplit") }
    }
    var sound: Sound {
        get { Sound(rawValue: store.string(forKey: "sound") ?? "") ?? .off }
        set { store.set(newValue.rawValue, forKey: "sound") }
    }
    var soundVolume: Float {
        get { clamp("soundVolume", Self.percent) }
        set { store.set(newValue, forKey: "soundVolume") }
    }
    var soundsOnSwipes: Bool {
        get { store.bool(forKey: "soundsOnSwipes") }
        set { store.set(newValue, forKey: "soundsOnSwipes") }
    }
    var haptic: Haptic {
        get { Haptic(rawValue: store.string(forKey: "haptic") ?? "") ?? .off }
        set { store.set(newValue.rawValue, forKey: "haptic") }
    }
    var hapticStrength: Float {
        get { clamp("hapticStrength", Self.percent) }
        set { store.set(newValue, forKey: "hapticStrength") }
    }
    var vibratesOnKeys: Bool {
        get { store.bool(forKey: "vibratesOnKeys") }
        set { store.set(newValue, forKey: "vibratesOnKeys") }
    }
    var vibratesOnSwipes: Bool {
        get { store.bool(forKey: "vibratesOnSwipes") }
        set { store.set(newValue, forKey: "vibratesOnSwipes") }
    }
    var showsBottomRow: Bool {
        get { store.bool(forKey: "showsBottomRow") }
        set { store.set(newValue, forKey: "showsBottomRow") }
    }
    var showsQuickPanel: Bool {
        get { store.bool(forKey: "showsQuickPanel") }
        set { store.set(newValue, forKey: "showsQuickPanel") }
    }
    var quickButtons: [QuickButton] {
        get { QuickButton.merged(load("quickButtons") ?? []) }
        set { save(newValue, "quickButtons") }
    }
    /// Text by the key that a swipe down inserts it from.
    var shortcuts: [String: String] {
        get { store.dictionary(forKey: "shortcuts") as? [String: String] ?? [:] }
        set { store.set(newValue, forKey: "shortcuts") }
    }
    /// The skin tone last chosen for an emoji, 1 to 5; none means the yellow one.
    var emojiTones: [String: Int] {
        get { store.dictionary(forKey: "emojiTones") as? [String: Int] ?? [:] }
        set { store.set(newValue, forKey: "emojiTones") }
    }
    /// Latest first.
    private(set) var recentEmoji: [String] {
        get { store.stringArray(forKey: "recentEmoji") ?? [] }
        set { store.set(newValue, forKey: "recentEmoji") }
    }
    func noteEmoji(_ emoji: String) {
        recentEmoji = Array(([emoji] + recentEmoji.filter { $0 != emoji }).prefix(32))
    }
    var language: Language {
        get { Language(rawValue: store.string(forKey: "language") ?? "") ?? .russian }
        set { store.set(newValue.rawValue, forKey: "language") }
    }

    private func clamp(_ key: String, _ range: ClosedRange<Float>) -> Float {
        min(max(store.float(forKey: key), range.lowerBound), range.upperBound)
    }

    private func load<Value: Decodable>(_ key: String) -> Value? {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    private func save<Value: Encodable>(_ value: Value, _ key: String) {
        store.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
