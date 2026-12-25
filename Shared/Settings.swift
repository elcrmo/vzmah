import UIKit
import RefleksyCore

/// Preferences. They live in the keyboard's own container, so no App Group and no
/// Full Access is needed.
final class Settings {
    static let shared = Settings()
    private let store = UserDefaults.standard

    static let rowHeights: ClosedRange<Float> = 40 ... 72

    private init() {
        store.register(defaults: [
            "rowHeight": 54, "theme": Theme.all[0].name, "autocorrects": true,
            "capitalizes": true, "invertsSwipes": false, "showsBottomRow": true, "showsQuickPanel": true, "language": Language.russian.rawValue,
        ])
    }

    var rowHeight: Float {
        get { min(max(store.float(forKey: "rowHeight"), Self.rowHeights.lowerBound), Self.rowHeights.upperBound) }
        set { store.set(newValue, forKey: "rowHeight") }
    }
    var theme: Theme {
        get { Theme.all.first { $0.name == store.string(forKey: "theme") } ?? Theme.all[0] }
        set { store.set(newValue.name, forKey: "theme") }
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
    var showsBottomRow: Bool {
        get { store.bool(forKey: "showsBottomRow") }
        set { store.set(newValue, forKey: "showsBottomRow") }
    }
    var showsQuickPanel: Bool {
        get { store.bool(forKey: "showsQuickPanel") }
        set { store.set(newValue, forKey: "showsQuickPanel") }
    }
    var quickButtons: [QuickButton] {
        get {
            let saved = store.data(forKey: "quickButtons").flatMap { try? JSONDecoder().decode([QuickButton].self, from: $0) }
            return QuickButton.merged(saved ?? [])
        }
        set { store.set(try? JSONEncoder().encode(newValue), forKey: "quickButtons") }
    }
    /// Text by the key that a swipe down inserts it from.
    var shortcuts: [String: String] {
        get { store.dictionary(forKey: "shortcuts") as? [String: String] ?? [:] }
        set { store.set(newValue, forKey: "shortcuts") }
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
}

struct Theme {
    let name: String
    /// Three letter rows and the bottom row.
    let bands: [UIColor]
    let text: UIColor

    private init(_ name: String, _ bands: [UInt32], text: UInt32) {
        self.name = name
        self.bands = bands.map(Theme.color)
        self.text = Theme.color(text)
    }

    private static func color(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    static let all = [
        Theme("Ночь", [0x1D2027, 0x242831, 0x2B303B, 0x1D2027], text: 0xF4F5F7),
        Theme("Закат", [0xB23A48, 0xC8553D, 0xD9742B, 0x8E2F3C], text: 0xFFFFFF),
        Theme("Лес", [0x1F4538, 0x2A5A48, 0x376F59, 0x1F4538], text: 0xF1F7F2),
        Theme("Океан", [0x173A66, 0x1F4C82, 0x2A609E, 0x173A66], text: 0xF2F7FF),
        Theme("Бумага", [0xF7F5F0, 0xF0EDE6, 0xE8E4DB, 0xDDD8CD], text: 0x22242A),
    ]
}
