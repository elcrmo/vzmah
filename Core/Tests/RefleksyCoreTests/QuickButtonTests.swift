import XCTest
@testable import RefleksyCore

final class QuickButtonTests: XCTestCase {
    func testDraftTakesTheSelectionOrTheLine() {
        let field = FakeField("Привет\n me@example.com ")
        field.textAfterCursor = "\nпока"
        XCTAssertEqual(QuickButton.draftText(in: field), "me@example.com")
        field.selectedText = "Привет"
        XCTAssertEqual(QuickButton.draftText(in: field), "Привет")
        XCTAssertEqual(QuickButton.draftText(in: FakeField("слово\n")), "")
    }

    func testMergeKeepsOrderAndAddsMissingButtons() {
        var hidden = QuickButton(.paste)
        hidden.isHidden = true
        let own = QuickButton(.text, icon: "envelope", text: "me@example.com")
        let merged = QuickButton.merged([own, hidden])
        XCTAssertEqual(Array(merged.prefix(2)), [own, hidden])
        XCTAssertEqual(merged.count, QuickButton.Action.allCases.count)
        XCTAssertEqual(QuickButton.merged(merged), merged)
    }

    func testReadyTextGoesInUnchanged() {
        let field = FakeField()
        let engine = makeEngine(field)
        engine.typeWord("пиши")
        engine.space()
        engine.insert("me@example.com")
        XCTAssertEqual(field.textBeforeCursor, "Пиши me@example.com")
        engine.space()
        XCTAssertEqual(field.textBeforeCursor, "Пиши me@example.com ")
        engine.insert("Да. ")
        XCTAssertEqual(engine.shift, .on)
    }
}
