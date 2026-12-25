import Foundation
import XCTest
@testable import RefleksyCore

final class FakeField: TextTarget {
    var textBeforeCursor: String
    var textAfterCursor = ""
    var selectedText = ""
    init(_ text: String = "") { textBeforeCursor = text }
    func insert(_ text: String) { textBeforeCursor += text; selectedText = "" }
    func moveCursor(by characters: Int) {
        for _ in 0 ..< abs(characters) {
            if characters < 0, let c = textBeforeCursor.popLast() { textAfterCursor.insert(c, at: textAfterCursor.startIndex) }
            if characters > 0, !textAfterCursor.isEmpty { textBeforeCursor.append(textAfterCursor.removeFirst()) }
        }
    }
    func deleteBackward() {
        if !selectedText.isEmpty { selectedText = "" } else if !textBeforeCursor.isEmpty { textBeforeCursor.removeLast() }
    }
}

enum Fixtures {
    static let lexicons: [Language: Lexicon] = {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0 ..< 4 { root.deleteLastPathComponent() }
        return Dictionary(uniqueKeysWithValues: Language.allCases.map { language in
            let url = root.appendingPathComponent("Dictionaries/\(language.rawValue).txt")
            return (language, Lexicon(language: language, data: try! Data(contentsOf: url)))
        })
    }()
}

func makeEngine(_ field: FakeField, _ language: Language = .russian) -> Engine {
    let engine = Engine(target: field, language: language,
                        personal: [.russian: PersonalWords(), .english: PersonalWords()])
    Language.allCases.forEach { engine.install(Fixtures.lexicons[$0]!) }
    return engine
}

extension Engine {
    func typeWord(_ word: String) { word.forEach { type($0) } }
}

extension Fixtures {
    /// Random numbers that come out the same every time.
    struct Dice {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func unit() -> Float {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Float(state >> 40) / Float(1 << 24)
        }
        mutating func normal() -> Float {
            sqrt(-2 * log(max(unit(), 1e-6))) * cos(2 * .pi * unit())
        }
    }

    /// The way a finger might take: it misses every letter a little and cuts the corners.
    static func way(over word: String, _ language: Language, noise: Float, _ dice: inout Dice) -> [KeyPoint] {
        let centres = Layout.centres(for: language)
        let goals = word.compactMap { centres[$0] }.map {
            KeyPoint(x: $0.x + dice.normal() * noise, y: $0.y + dice.normal() * noise)
        }
        var way = [goals[0]]
        for (a, b) in zip(goals, goals.dropFirst()) {
            let steps = max(Int(hypot(a.x - b.x, a.y - b.y) / 0.25), 1)
            for i in 1 ... steps {
                let part = Float(i) / Float(steps)
                way.append(KeyPoint(x: a.x + (b.x - a.x) * part, y: a.y + (b.y - a.y) * part))
            }
        }
        return way.indices.map { i in
            let reach = min(2, i, way.count - 1 - i), near = way[i - reach ... i + reach]
            return KeyPoint(x: near.reduce(0) { $0 + $1.x } / Float(near.count), y: near.reduce(0) { $0 + $1.y } / Float(near.count))
        }
    }
}
