import Foundation
import XCTest
@testable import RefleksyCore

final class FakeField: TextTarget {
    var textBeforeCursor: String
    var hasSelection = false
    init(_ text: String = "") { textBeforeCursor = text }
    func insert(_ text: String) { textBeforeCursor += text; hasSelection = false }
    func deleteBackward() {
        if hasSelection { hasSelection = false } else if !textBeforeCursor.isEmpty { textBeforeCursor.removeLast() }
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
