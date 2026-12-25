import XCTest
@testable import RefleksyCore

final class GlideTests: XCTestCase {
    private func way(_ word: String, _ language: Language = .russian) -> [KeyPoint] {
        var dice = Fixtures.Dice(seed: 1)
        return Fixtures.way(over: word, language, noise: 0, &dice)
    }

    func testFindsMostWords() {
        for language in Language.allCases {
            let lexicon = Fixtures.lexicons[language]!, decoder = GlideDecoder(lexicon: lexicon)
            var dice = Fixtures.Dice(seed: 7)
            var count = 0, first = 0, offered = 0
            for length in 3 ... 12 {
                for _ in 0 ..< 20 {
                    let word = lexicon.decode(length: length, index: Int(dice.unit() * 500))
                    let way = Fixtures.way(over: word, language, noise: 0.25, &dice)
                    guard GlideDecoder.length(way) > 1 else { continue }
                    let found = decoder.words(along: way)
                    count += 1
                    if found.first == word { first += 1 }
                    if found.contains(word) { offered += 1 }
                }
            }
            XCTAssertGreaterThan(first * 100, count * 80, "\(language): \(first) of \(count)")
            XCTAssertGreaterThan(offered * 100, count * 95, "\(language): \(offered) of \(count)")
        }
    }

    func testAShortSlipIsNoWord() {
        let decoder = GlideDecoder(lexicon: Fixtures.lexicons[.russian]!)
        XCTAssertEqual(decoder.words(along: [KeyPoint(x: 3, y: 1.5), KeyPoint(x: 3.3, y: 1.6)]), [])
        XCTAssertEqual(decoder.words(along: []), [])
    }

    func testSpacesComeByThemselves() {
        let field = FakeField(), engine = makeEngine(field)
        engine.glide(along: way("привет"))
        XCTAssertEqual(field.textBeforeCursor, "Привет")
        engine.glide(along: way("сегодня"))
        XCTAssertEqual(field.textBeforeCursor, "Привет сегодня")
        engine.type(".")
        engine.glide(along: way("хорошо"))
        XCTAssertEqual(field.textBeforeCursor, "Привет сегодня. Хорошо")
        engine.typeWord("я")
        XCTAssertEqual(field.textBeforeCursor, "Привет сегодня. Хорошо я")
        engine.glide(along: way("думаю"))
        XCTAssertEqual(field.textBeforeCursor, "Привет сегодня. Хорошо я думаю")
    }

    func testSpaceAndMarksAfterADrawnWord() {
        let field = FakeField(), engine = makeEngine(field)
        engine.glide(along: way("привет"))
        engine.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет ")
        engine.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет. ")
        engine.glide(along: way("привет"))
        XCTAssertEqual(field.textBeforeCursor, "Привет. Привет")
        engine.type("(")
        XCTAssertEqual(field.textBeforeCursor, "Привет. Привет (")
        engine.glide(along: way("привет"))
        XCTAssertEqual(field.textBeforeCursor, "Привет. Привет (привет")
    }

    func testDrawnWordsAreRevisedAndErased() {
        let field = FakeField("да "), engine = makeEngine(field)
        engine.glide(along: way("привет"))
        let options = engine.bar.items
        XCTAssertGreaterThan(options.count, 1)
        engine.nextOption()
        XCTAssertEqual(field.textBeforeCursor, "да " + options[1])
        engine.previousOption()
        engine.previousOption()
        XCTAssertEqual(field.textBeforeCursor, "да привет")
        XCTAssertNil(engine.notice)
        engine.backspace()
        XCTAssertEqual(field.textBeforeCursor, "да ")
        engine.glide(along: way("привет"))
        engine.typeWord("я")
        engine.nextOption()
        XCTAssertEqual(field.textBeforeCursor, "да \(options[1]) я", "the word before the letters")
    }

    func testCapitals() {
        let field = FakeField("да "), engine = makeEngine(field)
        engine.toggleShift()
        engine.glide(along: way("привет"))
        XCTAssertEqual(field.textBeforeCursor, "да Привет")
        engine.lockShift()
        engine.glide(along: way("привет"))
        XCTAssertEqual(field.textBeforeCursor, "да Привет ПРИВЕТ")
    }

    func testEnglish() {
        let field = FakeField(), engine = makeEngine(field, .english)
        for word in ["hello", "the", "world"] { engine.glide(along: way(word, .english)) }
        XCTAssertEqual(field.textBeforeCursor, "Hello the world")
    }
}
