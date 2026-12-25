import XCTest
@testable import RefleksyCore

final class EngineTests: XCTestCase {
    let field = FakeField()

    func testTypingAndSpaceCapitalisesSentence() {
        let e = makeEngine(field)
        e.typeWord("привет"); e.space()
        e.typeWord("как"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет как ")
    }

    func testAutocorrectsOnSpace() {
        let e = makeEngine(field)
        e.typeWord("превет"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет ")
        e.typeWord("спосибо"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет спасибо ")
    }

    func testSwipeUpRestoresTypedWordThenLearnsAndForgetsIt() {
        let e = makeEngine(field)
        e.typeWord("превет"); e.space()
        while e.bar.selected > 0 { e.previousOption() }
        XCTAssertEqual(field.textBeforeCursor, "Превет ")
        e.previousOption()
        XCTAssertNotNil(e.notice)
        XCTAssertTrue(e.personal[.russian]!.contains("превет"))
        e.typeWord("превет"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Превет превет ")
        e.previousOption()
        XCTAssertFalse(e.personal[.russian]!.contains("превет"))
    }

    func testSwipeDownWalksSuggestions() {
        let e = makeEngine(field)
        e.typeWord("превет"); e.space()
        let next = e.bar.items[e.bar.selected + 1]
        e.nextOption()
        XCTAssertEqual(field.textBeforeCursor, next + " ")
    }

    func testDoubleSpaceMakesPeriodAndSwipesCyclePunctuation() {
        let e = makeEngine(field)
        e.typeWord("привет"); e.space(); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет. ")
        XCTAssertEqual(e.shift, .on)
        e.nextOption()
        XCTAssertEqual(field.textBeforeCursor, "Привет, ")
        XCTAssertEqual(e.shift, .off)
        e.nextOption()
        XCTAssertEqual(field.textBeforeCursor, "Привет? ")
        e.deleteWord()
        XCTAssertEqual(field.textBeforeCursor, "Привет ")
    }

    func testSwipeLeftDeletesWordAndTrailingSpace() {
        let e = makeEngine(field)
        e.typeWord("привет"); e.space(); e.typeWord("мир"); e.space()
        e.deleteWord()
        XCTAssertEqual(field.textBeforeCursor, "Привет ")
        e.typeWord("ми")
        e.deleteWord()
        XCTAssertEqual(field.textBeforeCursor, "Привет ")
        e.deleteWord()
        XCTAssertEqual(field.textBeforeCursor, "")
        XCTAssertEqual(e.shift, .on)
        e.deleteWord()
        XCTAssertEqual(field.textBeforeCursor, "")
    }

    func testDeleteWordOnNewlineRemovesOnlyTheNewline() {
        let e = makeEngine(field)
        field.textBeforeCursor = "мир\n"
        e.deleteWord()
        XCTAssertEqual(field.textBeforeCursor, "мир")
    }

    func testMarksInARowHaveNoSpacesBetween() {
        for (marks, expected) in [("?)", "Норм?) "), ("...", "Норм... "), (":)", "Норм:) "), ("?!»", "Норм?!» ")] {
            let field = FakeField(), e = makeEngine(field)
            e.typeWord("норм")
            e.space()
            for mark in marks { e.type(mark) }
            XCTAssertEqual(field.textBeforeCursor, expected)
        }
        // The mark may also come from a second swipe right.
        let field = FakeField(), e = makeEngine(field)
        e.typeWord("норм")
        e.space()
        e.space()
        e.type(")")
        XCTAssertEqual(field.textBeforeCursor, "Норм.) ")
        XCTAssertEqual(e.shift, .on)
        e.type("(")
        XCTAssertEqual(field.textBeforeCursor, "Норм.) (")
    }

    func testErasingBackToAWordBringsItsChoicesBack() {
        for erase in [{ (e: Engine) in e.deleteWord() }, { e in for _ in 0 ..< 4 { e.backspace() } }] {
            let field = FakeField(), e = makeEngine(field)
            e.typeWord("превет")
            e.space()
            e.typeWord("мир")
            e.space()
            erase(e)
            XCTAssertEqual(field.textBeforeCursor, "Привет ")
            XCTAssertEqual(e.bar.items.first, "Превет", "shown before any swipe")
            e.previousOption()
            XCTAssertEqual(field.textBeforeCursor, "Превет ")
            e.nextOption()
            XCTAssertEqual(field.textBeforeCursor, "Привет ")
        }
        // Also with the space erased, and with the same word twice.
        let field = FakeField(), e = makeEngine(field)
        e.typeWord("превет")
        e.space()
        e.typeWord("привет")
        e.space()
        e.deleteWord()
        e.backspace()
        e.previousOption()
        XCTAssertEqual(field.textBeforeCursor, "Превет ")
    }

    func testPunctuationKeyAttachesToWord() {
        let e = makeEngine(field)
        e.typeWord("привет"); e.space(); e.type(","); e.typeWord("мир"); e.type("!")
        XCTAssertEqual(field.textBeforeCursor, "Привет, мир!")
    }

    func testNumbersAreNotTouched() {
        let e = makeEngine(field)
        for c in "3.14" { e.type(c) }
        e.space()
        XCTAssertEqual(field.textBeforeCursor, "3.14 ")
    }

    func testBackspaceResumesWord() {
        let e = makeEngine(field)
        e.typeWord("привет"); e.space(); e.backspace(); e.backspace(); e.typeWord("т"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет ")
    }

    func testReopensWordAfterCursorMove() {
        let e = makeEngine(field)
        field.textBeforeCursor = "это превет"
        e.contextChanged()
        e.nextOption()
        XCTAssertEqual(field.textBeforeCursor, "это привет")
    }

    func testClearedFieldResetsState() {
        let e = makeEngine(field)
        e.typeWord("прив")
        field.textBeforeCursor = ""
        e.contextChanged()
        e.typeWord("да"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Да ")
    }

    func testLateFieldReportKeepsWord() {
        let e = makeEngine(field)
        e.typeWord("прев")
        field.textBeforeCursor = "Пре"
        e.contextChanged()
        field.textBeforeCursor = "Прев"
        e.typeWord("ет"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет ")
    }

    func testCapsLockKeepsCase() {
        let e = makeEngine(field)
        e.lockShift()
        e.typeWord("превет"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "ПРИВЕТ ")
        XCTAssertEqual(e.shift, .locked)
    }

    func testEnglish() {
        let e = makeEngine(field, .english)
        e.typeWord("dont"); e.space(); e.typeWord("i"); e.space(); e.typeWord("im"); e.space(); e.typeWord("teh"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Don't I I'm the ")
    }

    func testAutocorrectOff() {
        let e = makeEngine(field)
        e.autocorrects = false; e.capitalization = .none
        e.typeWord("превет"); e.space(); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Превет  ")
    }

    func testSelectionIsReplaced() {
        let e = makeEngine(field)
        field.textBeforeCursor = "мир "
        field.selectedText = "x"
        e.type("я")
        XCTAssertEqual(field.textBeforeCursor, "мир Я".replacingOccurrences(of: "Я", with: e.shift == .off ? "Я" : "я"))
    }

    func testCursorMovesAndTypingContinuesThere() {
        let e = makeEngine(field)
        e.typeWord("привет"); e.space(); e.typeWord("мир")
        e.moveCursor(by: -4)
        XCTAssertEqual(field.textBeforeCursor, "Привет")
        e.moveCursor(by: 100)
        XCTAssertEqual(field.textBeforeCursor, "Привет мир")
        e.moveCursor(by: 1)
        XCTAssertEqual(field.textBeforeCursor, "Привет мир")
    }

    func testCursorMovesBetweenLinesKeepingColumn() {
        let e = makeEngine(field)
        field.textBeforeCursor = "первая\nвторая\nтр"
        e.moveCursorVertically(down: false)
        XCTAssertEqual(field.textBeforeCursor, "первая\nвт")
        e.moveCursorVertically(down: false)
        XCTAssertEqual(field.textBeforeCursor, "пе")
        e.moveCursorVertically(down: true)
        XCTAssertEqual(field.textBeforeCursor, "первая\nвт")
        e.moveCursorVertically(down: true)
        XCTAssertEqual(field.textBeforeCursor, "первая\nвторая\nтр")
    }

    func testBarChoice() {
        let e = makeEngine(field)
        e.typeWord("превет")
        e.choose(0)
        XCTAssertEqual(field.textBeforeCursor, "Превет ")
        e.typeWord("превет"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Превет превет ", "a word the user insisted on stays")
    }
}
