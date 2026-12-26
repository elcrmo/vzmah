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

    func testWithoutBottomRow() {
        for page in [KeyboardPage.letters, .numbers, .symbols] {
            let layout = Layout.make(language: .russian, page: page, showsGlobe: false, showsBottomRow: false)
            XCTAssertEqual(layout.rows.count, 3)
            for row in layout.rows {
                for (a, b) in zip(row, row.dropFirst()) { XCTAssertEqual(a.x + a.width, b.x, accuracy: 0.001) }
                if page != .letters { XCTAssertEqual(row.last!.x + row.last!.width, 1, accuracy: 0.001) }
            }
            XCTAssertEqual(layout.rows[2].contains { $0.kind == .settings }, page != .letters)
        }
    }

    func testAddressFields() {
        func bottom(_ field: FieldKind) -> [KeyKind] {
            Layout.make(language: .english, page: .letters, showsGlobe: false, field: field).rows[3].map(\.kind)
        }
        XCTAssertTrue(bottom(.email).contains(.character("@")))
        XCTAssertTrue(bottom(.url).contains(.character("/")))
        XCTAssertFalse(bottom(.text).contains(.character("@")))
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
        XCTAssertNil(GestureClassifier.swipe(dx: -28, dy: 6), "a slip while typing")
        XCTAssertEqual(GestureClassifier.swipe(dx: -28, dy: 6, threshold: 20), .left)
        XCTAssertEqual(GestureClassifier.swipe(dx: 60, dy: 10), .right)
        XCTAssertEqual(GestureClassifier.swipe(dx: -60, dy: 10), .left)
        XCTAssertEqual(GestureClassifier.swipe(dx: 5, dy: -50), .up)
        XCTAssertEqual(GestureClassifier.swipe(dx: 5, dy: 50), .down)
    }

    func testTwoFingerSwipes() {
        XCTAssertEqual(GestureClassifier.pairSwipe((3, -50), (-5, -40)), .up)
        XCTAssertEqual(GestureClassifier.pairSwipe((3, 50), (-5, 40)), .down)
        XCTAssertNil(GestureClassifier.pairSwipe((3, 40), (0, 4)), "one finger rests")
        XCTAssertNil(GestureClassifier.pairSwipe((3, 40), (0, -40)), "opposite ways")
        XCTAssertEqual(GestureClassifier.pairSwipe((50, 40), (45, 10)), .right)
        XCTAssertEqual(GestureClassifier.pairSwipe((-50, 4), (-45, 10)), .left)
        XCTAssertNil(GestureClassifier.pairSwipe((-50, 4), (45, 10)), "apart")
        XCTAssertEqual(GestureClassifier.spread(left: (-50, 4), right: (45, 10)), true)
        XCTAssertEqual(GestureClassifier.spread(left: (50, 4), right: (-45, 10)), false)
        XCTAssertNil(GestureClassifier.spread(left: (50, 4), right: (45, 10)))
        XCTAssertNil(GestureClassifier.spread(left: (-5, 40), right: (4, 50)))
    }
}
