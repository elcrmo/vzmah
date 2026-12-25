import XCTest
@testable import RefleksyCore

struct Random: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func gaussian() -> Float {
        let u = Double.random(in: 1e-9 ..< 1, using: &self), v = Double.random(in: 0 ..< 1, using: &self)
        return Float((-2 * log(u)).squareRoot() * cos(2 * .pi * v))
    }
}

final class CorrectorTests: XCTestCase {
    /// Types common words with scattered fingers and returns (letters right, words right).
    func simulate(_ language: Language, scatter: Float, words count: Int = 400) -> (raw: Double, corrected: Double, ms: Double) {
        let lexicon = Fixtures.lexicons[language]!
        let corrector = Corrector(lexicon: lexicon)
        let layout = Layout.make(language: language, page: .letters, showsGlobe: false)
        let centres = Layout.centres(for: language)
        let unit = Layout.letterWidth(language)
        var random = Random(state: 7)
        var raw = 0, right = 0, tried = 0
        var pool: [(String, Float)] = []
        for length in 3 ... 9 {
            for i in 0 ..< 300 { pool.append((lexicon.decode(length: length, index: i), lexicon.groups[length].logProbability[i])) }
        }
        pool = pool.filter { !$0.0.contains("'") && !$0.0.contains("ё") && !$0.0.contains("ъ") && !$0.0.contains("-") }
        let start = Date()
        while tried < count {
            let word = pool.randomElement(using: &random)!.0
            var taps: [Tap] = []
            for c in word {
                let p = KeyPoint(x: centres[c]!.x + random.gaussian() * scatter, y: centres[c]!.y + random.gaussian() * scatter)
                if case .character(let hit) = layout.key(x: p.x * unit, y: min(p.y, 2.99)).kind { taps.append(Tap(hit, at: p)) }
            }
            guard !taps.isEmpty else { continue }
            tried += 1
            let typed = String(taps.map(\.character))
            if typed == word { raw += 1 }
            if (corrector.correct(taps).replacement ?? typed) == word { right += 1 }
        }
        return (Double(raw) / Double(tried), Double(right) / Double(tried), -start.timeIntervalSinceNow * 1000 / Double(tried))
    }

    func testBlindTyping() {
        for language in Language.allCases {
            for scatter: Float in [0.25, 0.35, 0.45] {
                let r = simulate(language, scatter: scatter)
                print("SIM", language.rawValue, scatter, "raw", r.raw, "corrected", r.corrected, "ms", r.ms)
                if scatter == 0.35 { XCTAssertGreaterThan(r.corrected, 0.8) }
            }
        }
    }

    func testCommonWordsAreLeftAlone() {
        for language in Language.allCases {
            let lexicon = Fixtures.lexicons[language]!
            let corrector = Corrector(lexicon: lexicon)
            for length in 2 ... 10 {
                for i in 0 ..< 100 {
                    let word = lexicon.decode(length: length, index: i)
                    if let changed = corrector.correct(word.map { Tap($0) }).replacement {
                        XCTFail("\(word) became \(changed)")
                    }
                }
            }
        }
    }

    func testTypicalTypos() {
        let cases: [(Language, String, String)] = [
            (.russian, "севодня", "сегодня"), (.russian, "пожалуста", "пожалуйста"),
            (.russian, "харошо", "хорошо"), (.russian, "сдесь", "здесь"),
            (.russian, "обьяснить", "объяснить"), (.russian, "чтл", "что"),
            (.russian, "првиет", "привет"), (.russian, "спсибо", "спасибо"),
            (.english, "recieve", "receive"), (.english, "becuase", "because"),
            (.english, "tomorow", "tomorrow"), (.english, "wierd", "weird"),
        ]
        for (language, typed, expected) in cases {
            let result = Corrector(lexicon: Fixtures.lexicons[language]!).correct(typed.map { Tap($0) })
            XCTAssertEqual(result.replacement, expected, "\(typed): \(result.candidates)")
        }
    }

    func testUnknownNonsenseIsKept() {
        let corrector = Corrector(lexicon: Fixtures.lexicons[.russian]!)
        for word in ["кубернетис", "щщщщщщ", "вжжжух"] {
            XCTAssertNil(corrector.correct(word.map { Tap($0) }).replacement, word)
        }
    }

    func testNewerWordsAreKnown() {
        let corrector = Corrector(lexicon: Fixtures.lexicons[.russian]!)
        for word in ["репозиторий", "репозиториев", "нейросетями", "скриншоты", "деплой", "мессенджере"] {
            XCTAssertTrue(corrector.lexicon.contains(word), word)
            XCTAssertNil(corrector.correct(word.map { Tap($0) }).replacement, word)
        }
        XCTAssertEqual(corrector.correct("репозитоий".map { Tap($0) }).replacement, "репозиторий")
    }

    func testPersonalWordWins() {
        let corrector = Corrector(lexicon: Fixtures.lexicons[.russian]!)
        XCTAssertEqual(corrector.correct("флекси".map { Tap($0) }, personal: ["флекси": 3]).replacement, nil)
        XCTAssertEqual(corrector.correct("флексм".map { Tap($0) }, personal: ["флекси": 3]).replacement, "флекси")
    }

    func testPersonalWordsPersist() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        PersonalWords(url: url).learn("Флекси")
        XCTAssertTrue(PersonalWords(url: url).contains("флекси"))
    }
}
