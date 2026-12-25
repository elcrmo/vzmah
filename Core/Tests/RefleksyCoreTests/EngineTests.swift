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

    func testMoreSwipesRightRepeatTheMark() {
        let e = makeEngine(field)
        e.typeWord("привет")
        for expected in ["Привет ", "Привет. ", "Привет.. ", "Привет... "] {
            e.space()
            XCTAssertEqual(field.textBeforeCursor, expected)
        }
        XCTAssertEqual(e.shift, .on)
        for (mark, expected) in [("?", "Да?? "), ("!", "Да!! "), (",", "Да,, "), (":", "Да:: ")] {
            let field = FakeField(), e = makeEngine(field)
            e.typeWord("да"); e.space(); e.type(Character(mark)); e.space()
            XCTAssertEqual(field.textBeforeCursor, expected)
            e.deleteWord()
            XCTAssertEqual(field.textBeforeCursor, "Да\(mark) ")
        }
        // A mark chosen with a swipe repeats as well, the dash too.
        let field = FakeField(), chosen = makeEngine(field)
        chosen.typeWord("да"); chosen.space(); chosen.space(); chosen.previousOption()
        XCTAssertEqual(field.textBeforeCursor, "Да — ")
        chosen.space()
        XCTAssertEqual(field.textBeforeCursor, "Да —— ")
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

    func testSwipeLeftDeletesMarksOneByOne() {
        let e = makeEngine(field)
        e.typeWord("норм"); e.space()
        for mark in "?!)" { e.type(mark) }
        for expected in ["Норм?! ", "Норм? ", "Норм ", ""] {
            e.deleteWord()
            XCTAssertEqual(field.textBeforeCursor, expected)
        }
        for (text, expected) in [("да?!", "да?"), ("да — ", "да "), ("(", ""), ("да\n...", "да\n..")] {
            let field = FakeField(text), e = makeEngine(field)
            e.deleteWord()
            XCTAssertEqual(field.textBeforeCursor, expected)
        }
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

    func testSwipesRevisePreviousWordWhileTheNextIsTyped() {
        let e = makeEngine(field)
        e.typeWord("превет"); e.space()
        let choices = e.bar.items
        e.typeWord("ми")
        XCTAssertEqual(e.bar, .init(items: choices, selected: e.bar.selected, age: 2))
        e.previousOption()
        XCTAssertEqual(field.textBeforeCursor, "Превет ми")
        XCTAssertEqual(e.bar.age, 0)
        e.nextOption()
        XCTAssertEqual(field.textBeforeCursor, "Привет ми")
        e.typeWord("р"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Привет мир ")
        e.previousOption()
        XCTAssertTrue(field.textBeforeCursor.hasPrefix("Привет мир"), "after the space it is the new word's turn")
    }

    func testSwipesRevisePreviousMarkWhileTheNextIsTyped() {
        for mark in [{ (e: Engine) in e.type(",") }, { e in e.space(); e.nextOption() }] {
            let field = FakeField(), e = makeEngine(field)
            e.typeWord("привет"); e.space(); mark(e)
            e.typeWord("как")
            XCTAssertEqual(field.textBeforeCursor, "Привет, как")
            e.nextOption()
            XCTAssertEqual(field.textBeforeCursor, "Привет? Как")
            e.previousOption()
            XCTAssertEqual(field.textBeforeCursor, "Привет, как")
            e.space()
            XCTAssertEqual(field.textBeforeCursor, "Привет, как ")
        }
        // The mark typed right after the word, with the space by hand.
        let field = FakeField(), e = makeEngine(field)
        e.typeWord("привет"); e.type(","); e.space(); e.typeWord("м")
        e.nextOption()
        XCTAssertEqual(field.textBeforeCursor, "Привет? М")
    }

    func testFirstWordHasNothingBeforeItToRevise() {
        let e = makeEngine(field)
        e.typeWord("превет")
        XCTAssertEqual(e.bar.items, [])
        e.previousOption()
        XCTAssertEqual(field.textBeforeCursor, "Превет ")
    }

    func testNamesGetCapitals() {
        for (typed, written) in [("маша", "Маша"), ("москве", "Москве"), ("сша", "США"), ("нью-йорк", "Нью-Йорк"),
                                 ("роза", "роза"), ("украинский", "украинский"), ("англиия", "Англии")] {
            let field = FakeField("да "), e = makeEngine(field)
            e.typeWord(typed); e.space()
            XCTAssertEqual(field.textBeforeCursor, "да \(written) ")
        }
        let e = makeEngine(field, .english)
        e.typeWord("so"); e.space(); e.typeWord("john"); e.space(); e.typeWord("will"); e.space(); e.typeWord("monday"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "So John will Monday ")
    }

    func testNameCanStayInLowerCase() {
        let e = makeEngine(field)
        field.textBeforeCursor = "да "
        e.contextChanged()
        e.typeWord("маша"); e.space(); e.previousOption()
        XCTAssertEqual(field.textBeforeCursor, "да маша ")
        e.typeWord("маша"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "да маша маша ")
        // A word that is also a name offers the capital.
        e.typeWord("роза"); e.space(); e.nextOption()
        XCTAssertEqual(field.textBeforeCursor, "да маша маша Роза ")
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

    func testChosenSpellingIsNotCorrectedAgain() {
        let e = makeEngine(field)
        e.typeWord("превет"); e.space(); e.previousOption()
        XCTAssertEqual(field.textBeforeCursor, "Превет ")
        e.typeWord("превет"); e.space()
        XCTAssertEqual(field.textBeforeCursor, "Превет превет ", "a word the user insisted on stays")
    }
}
