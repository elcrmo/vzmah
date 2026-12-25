import UIKit

/// Everything on the keyboard that has a colour of its own.
enum ColorRole: String, CaseIterable {
    case letters, chosenWord, otherWords, key, pressedKey, row1, row2, row3, bottomRow, spaceKey, flash

    var title: String {
        switch self {
        case .letters: return "Буквы и значки"
        case .chosenWord: return "Выбранное слово"
        case .otherWords: return "Соседние слова"
        case .key: return "Клавиши"
        case .pressedKey: return "Нажатая клавиша"
        case .row1: return "Верхняя полоса и панель"
        case .row2: return "Средняя полоса"
        case .row3: return "Нижняя полоса"
        case .bottomRow: return "Строка с пробелом"
        case .spaceKey: return "Клавиша пробела"
        case .flash: return "Вспышка при пробеле"
        }
    }
}

struct Theme: Codable, Equatable {
    var name: String
    var isCustom = false
    /// Red, green, blue and opacity, one byte each, by role.
    private var colors: [String: UInt32]

    /// Three letter rows and the bottom row, then the letters.
    private init(_ name: String, _ rows: [UInt32], text: UInt32) {
        self.name = name
        func ink(_ opacity: UInt32) -> UInt32 { text << 8 | opacity }
        func solid(_ color: UInt32) -> UInt32 { color << 8 | 0xFF }
        let all: [ColorRole: UInt32] = [
            .letters: ink(0xFF), .chosenWord: ink(0xFF), .otherWords: ink(0x73),
            .key: ink(0x00), .pressedKey: ink(0x38), .spaceKey: ink(0x1F), .flash: ink(0x24),
            .row1: solid(rows[0]), .row2: solid(rows[1]), .row3: solid(rows[2]), .bottomRow: solid(rows[3]),
        ]
        colors = Dictionary(uniqueKeysWithValues: all.map { ($0.key.rawValue, $0.value) })
    }

    subscript(role: ColorRole) -> UIColor {
        get {
            let value = colors[role.rawValue] ?? 0
            func part(_ shift: UInt32) -> CGFloat { CGFloat(value >> shift & 0xFF) / 255 }
            return UIColor(red: part(24), green: part(16), blue: part(8), alpha: part(0))
        }
        set {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            newValue.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
            func byte(_ part: CGFloat) -> UInt32 { UInt32((min(max(part, 0), 1) * 255).rounded()) }
            colors[role.rawValue] = byte(red) << 24 | byte(green) << 16 | byte(blue) << 8 | byte(alpha)
        }
    }

    static let builtIn = [
        Theme("Ночь", [0x1D2027, 0x242831, 0x2B303B, 0x1D2027], text: 0xF4F5F7),
        Theme("Закат", [0xB23A48, 0xC8553D, 0xD9742B, 0x8E2F3C], text: 0xFFFFFF),
        Theme("Лес", [0x1F4538, 0x2A5A48, 0x376F59, 0x1F4538], text: 0xF1F7F2),
        Theme("Океан", [0x173A66, 0x1F4C82, 0x2A609E, 0x173A66], text: 0xF2F7FF),
        Theme("Бумага", [0xF7F5F0, 0xF0EDE6, 0xE8E4DB, 0xDDD8CD], text: 0x22242A),
    ]
}

/// What lies under the coloured rows.
enum Background: String { case theme, glass, photo }

/// The theme and the fonts, ready for drawing.
struct Look: Equatable {
    struct Photo: Equatable {
        let version: Int
        let blur: Int
    }

    let theme: Theme
    let photo: Photo?
    /// How much of the rows' colour is left over glass or a photo.
    private let tint: CGFloat
    let hasGlassKeys: Bool
    let icons: IconSet
    let highlightsKeys: Bool
    /// How high a pressed letter jumps, in key heights.
    let jump: CGFloat
    let letterFont: UIFont
    let wordFont: UIFont

    static let weights: [UIFont.Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold]

    init(_ options: Settings) {
        theme = options.theme
        photo = options.background == .photo ? Photo(version: options.photoVersion, blur: Int(options.blur)) : nil
        tint = options.background == .theme ? 1 : CGFloat(options.tint) / 100
        icons = options.icons
        hasGlassKeys = options.hasGlassKeys
        highlightsKeys = options.highlightsKeys
        jump = CGFloat(options.jump) / 100
        letterFont = FontStore.font(options.font, size: CGFloat(options.letterSize), weight: Look.weights[options.letterWeight])
        wordFont = FontStore.font(options.font, size: CGFloat(options.wordSize), weight: Look.weights[options.wordWeight])
    }

    /// The colour behind a key row; the last row is the one with the space key.
    func band(_ row: Int) -> UIColor {
        let roles: [ColorRole] = [.row1, .row2, .row3, .bottomRow]
        let color = theme[roles[min(row, 3)]]
        return color.withAlphaComponent(color.cgColor.alpha * tint)
    }
}
