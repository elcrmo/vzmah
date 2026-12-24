import XCTest
@testable import RefleksyCore

final class LayoutAndGestureTests: XCTestCase {
    func testRowsFillTheWidth() {
        for language in Language.allCases {
            for page in [KeyboardPage.letters, .numbers, .symbols] {
                for globe in [true, false] {
                    let layout = Layout.make(language: language, page: page, showsGlobe: globe)
                    XCTAssertEqual(layout.rows.count, 4)
                    for row in layout.rows {
                        for (a, b) in zip(row, row.dropFirst()) { XCTAssertEqual(a.x + a.width, b.x, accuracy: 0.001) }
                    }
                    let last = layout.rows[3].last!
                    XCTAssertEqual(last.x + last.width, 1, accuracy: 0.001)
                }
            }
        }
    }

    func testHitTestingAndAlternates() {
        let layout = Layout.make(language: .russian, page: .letters, showsGlobe: false)
        XCTAssertEqual(layout.key(x: 0.01, y: 0.5).kind, .character("й"))
        XCTAssertEqual(layout.key(x: 0.01, y: 2.5).kind, .shift)
        XCTAssertEqual(layout.key(x: 0.99, y: 9).kind, .enter)
        XCTAssertEqual(layout.rows[0][4].alternate, "ё")
        XCTAssertEqual(layout.rows[0][0].alternate, "1")
        XCTAssertEqual(layout.rows[2].first { $0.kind == .character("ь") }?.alternate, "ъ")
    }

    func testSwipes() {
        XCTAssertNil(GestureClassifier.swipe(dx: 10, dy: -8))
        XCTAssertEqual(GestureClassifier.swipe(dx: 60, dy: 10), .right)
        XCTAssertEqual(GestureClassifier.swipe(dx: -60, dy: 10), .left)
        XCTAssertEqual(GestureClassifier.swipe(dx: 5, dy: -50), .up)
        XCTAssertEqual(GestureClassifier.swipe(dx: 5, dy: 50), .down)
    }
}
