import Foundation

/// A point in key units: 1.0 across is one letter key wide, 1.0 down is one row high.
public struct KeyPoint: Equatable {
    public var x: Float
    public var y: Float
    public init(x: Float, y: Float) { self.x = x; self.y = y }
}

public enum Language: String, CaseIterable, Codable {
    case russian = "ru"
    case english = "en"

    public var title: String { self == .russian ? "Русский" : "English" }
    public var next: Language { self == .russian ? .english : .russian }

    /// Letter rows, top to bottom.
    public var rows: [String] {
        switch self {
        case .russian: return ["йцукенгшщзх", "фывапролджэ", "ячсмитьбю"]
        case .english: return ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
        }
    }

    /// Letters that share a key with another letter and appear on a long press.
    public var hosted: [Character: Character] {
        self == .russian ? ["ё": "е", "ъ": "ь"] : [:]
    }

    /// Every character a dictionary word may contain. The index is its code.
    public var alphabet: [Character] {
        rows.joined().map { $0 } + hosted.keys.sorted() + ["-", "'"]
    }

    public func owns(_ character: Character) -> Bool {
        rows.contains { $0.contains(character) } || hosted[character] != nil
    }
}

public enum KeyKind: Equatable {
    case character(Character)
    case shift, backspace, enter, space, globe, settings
    case page(KeyboardPage)
}

public enum KeyboardPage: Equatable { case letters, numbers, symbols }

/// What the text field is for. Address fields get their own key instead of the comma.
public enum FieldKind: Equatable { case text, email, url }

public struct Key: Equatable {
    public var kind: KeyKind
    /// Inserted on a long press.
    public var alternate: Character?
    /// Position and width as fractions of the keyboard width.
    public var x: Float
    public var width: Float
}

public struct Layout {
    public let rows: [[Key]]

    /// Letter key centres in key units, used by the corrector.
    public static func centres(for language: Language) -> [Character: KeyPoint] {
        var result: [Character: KeyPoint] = [:]
        let unit = letterWidth(language)
        for (y, row) in letterRows(language).enumerated() {
            for key in row {
                if case .character(let c) = key.kind {
                    result[c] = KeyPoint(x: (key.x + key.width / 2) / unit, y: Float(y) + 0.5)
                }
            }
        }
        for (letter, host) in language.hosted { result[letter] = result[host] }
        return result
    }

    /// Width of one letter key as a fraction of the keyboard width.
    public static func letterWidth(_ language: Language) -> Float {
        1 / Float(language.rows[0].count)
    }

    /// Without the bottom row the symbol pages carry a settings key instead.
    public static func make(language: Language, page: KeyboardPage, showsGlobe: Bool,
                            showsBottomRow: Bool = true, field: FieldKind = .text) -> Layout {
        var rows: [[Key]]
        switch page {
        case .letters: rows = letterRows(language)
        case .numbers:
            rows = characterRows(["1234567890", "-/:;()₽&@\"", ".,?!'"], left: .page(.symbols), showsSettings: !showsBottomRow)
        case .symbols:
            rows = characterRows(["[]{}#%^*+=", "_\\|~<>€$£•", ".,?!'"], left: .page(.numbers), showsSettings: !showsBottomRow)
        }
        if showsBottomRow { rows.append(bottomRow(page: page, showsGlobe: showsGlobe, field: field)) }
        return Layout(rows: rows)
    }

    private static func letterRows(_ language: Language) -> [[Key]] {
        let unit = letterWidth(language)
        var rows: [[Key]] = []
        for (index, letters) in language.rows.enumerated() {
            let total = Float(letters.count) * unit
            let margin = (1 - total) / 2
            var row: [Key] = []
            if index == 2 { row.append(Key(kind: .shift, alternate: nil, x: 0, width: margin)) }
            for (column, letter) in letters.enumerated() {
                row.append(Key(kind: .character(letter),
                               alternate: alternate(letter, row: index, column: column, language),
                               x: margin + Float(column) * unit, width: unit))
            }
            if index == 2 { row.append(Key(kind: .backspace, alternate: nil, x: 1 - margin, width: margin)) }
            rows.append(row)
        }
        return rows
    }

    private static func alternate(_ letter: Character, row: Int, column: Int, _ language: Language) -> Character? {
        if let hosted = language.hosted.first(where: { $0.value == letter }) { return hosted.key }
        let digits = Array("1234567890")
        return row == 0 && column < digits.count ? digits[column] : nil
    }

    private static func characterRows(_ rows: [String], left: KeyKind, showsSettings: Bool) -> [[Key]] {
        rows.enumerated().map { index, characters in
            let side: Float = index == 2 ? 0.15 : 0
            let settings: Float = index == 2 && showsSettings ? 0.15 : 0
            let width = (1 - 2 * side - settings) / Float(characters.count)
            var row = characters.enumerated().map { column, c in
                Key(kind: .character(c), alternate: nil, x: side + Float(column) * width, width: width)
            }
            if index == 2 {
                row.insert(Key(kind: left, alternate: nil, x: 0, width: side), at: 0)
                if showsSettings {
                    row.append(Key(kind: .settings, alternate: nil, x: 1 - side - settings, width: settings))
                }
                row.append(Key(kind: .backspace, alternate: nil, x: 1 - side, width: side))
            }
            return row
        }
    }

    private static func bottomRow(page: KeyboardPage, showsGlobe: Bool, field: FieldKind) -> [Key] {
        var parts: [(KeyKind, Float, Character?)] = [(.page(page == .letters ? .numbers : .letters), 0.14, nil)]
        if showsGlobe { parts.append((.globe, 0.11, nil)) }
        switch field {
        case .text: parts.append((.character(","), 0.1, "!"))
        case .email: parts.append((.character("@"), 0.1, "_"))
        case .url: parts.append((.character("/"), 0.1, ":"))
        }
        parts.append((.space, showsGlobe ? 0.38 : 0.49, nil))
        parts.append((.character("."), 0.1, field == .email ? "-" : "?"))
        parts.append((.enter, 0.17, nil))
        var x: Float = 0
        return parts.map { kind, width, alternate in
            defer { x += width }
            return Key(kind: kind, alternate: alternate, x: x, width: width)
        }
    }

    /// Key under a point: x is a fraction of the width, y is in rows. Points outside
    /// every key go to the nearest key of the closest row.
    public func key(x: Float, y: Float) -> Key {
        let row = rows[min(max(Int(y.rounded(.down)), 0), rows.count - 1)]
        return row.min { distance($0, x) < distance($1, x) }!
    }

    private func distance(_ key: Key, _ x: Float) -> Float {
        max(key.x - x, x - (key.x + key.width), 0)
    }
}
