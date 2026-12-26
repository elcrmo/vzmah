import XCTest

/// Drives the keyboard shown in the app's try-out field with real touches.
final class GestureTests: XCTestCase {
    private let app = XCUIApplication()
    private let rowHeight: CGFloat = 54
    private static let russian = ["йцукенгшщзх", "фывапролджэ", "ячсмитьбю"]

    private var rows: CGFloat = 4

    override func setUp() {
        continueAfterFailure = true
        if name.contains("WithoutBottomRow") {
            rows = 3
            app.launchArguments += ["-showsBottomRow", "NO"]
        }
        if name.contains("Appearance") { app.launchArguments += ["-highlightsKeys", "YES"] }
        // A test that failed half way may have left a mode on for the tests after it.
        app.launchArguments += ["-resetsModes", "YES"]
        app.launch()
        XCTAssertTrue(app.textViews.firstMatch.waitForExistence(timeout: 30))
        // The keyboard slides in and loads its dictionaries. On a cold simulator that takes a while.
        let settings = app.buttons["Настройки"]
        if !settings.waitForExistence(timeout: 20) { app.textViews.firstMatch.tap() }
        XCTAssertTrue(settings.waitForExistence(timeout: 60))
        Thread.sleep(forTimeInterval: 5)
    }

    private var text: String { app.textViews.firstMatch.value as? String ?? "" }

    /// `x` is a fraction of the width, `row` counts from the top letter row.
    private func point(_ x: CGFloat, _ row: CGFloat) -> XCUICoordinate {
        let window = app.windows.firstMatch
        return window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 1))
            .withOffset(CGVector(dx: 0, dy: (row + 0.5 - rows) * rowHeight))
    }

    private func type(_ word: String) {
        for letter in word {
            for (row, letters) in Self.russian.enumerated() {
                guard let index = letters.firstIndex(of: letter) else { continue }
                let column = letters.distance(from: letters.startIndex, to: index) + (row == 2 ? 1 : 0)
                point((CGFloat(column) + 0.5) / 11, CGFloat(row)).tap()
            }
        }
    }

    private func swipe(from start: XCUICoordinate, dx: CGFloat, dy: CGFloat, press: TimeInterval = 0.02, hold: TimeInterval = 0) {
        start.press(forDuration: press, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)),
                    withVelocity: press > 0.1 ? .slow : .fast, thenHoldForDuration: hold)
    }

    private var middle: XCUICoordinate { point(0.5, 1) }
    private var shift: XCUICoordinate { point(0.04, 2) }
    private var backspace: XCUICoordinate { point(0.96, 2) }

    /// The simulator shares the Mac's /tmp; the cloud build picks the pictures up there.
    private func saveScreenshot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/refleksy-\(name).png"))
    }

    func testWithoutBottomRow() {
        type("превет")
        saveScreenshot("no-bottom-row")
        swipe(from: middle, dx: 90, dy: 0)
        XCTAssertEqual(text, "Привет ")
        swipe(from: backspace, dx: 0, dy: -70)
        swipe(from: shift, dx: 90, dy: 0)
        point(0.05, 0).tap()
        XCTAssertEqual(text, "Привет \n1")
        saveScreenshot("no-bottom-row-symbols")
        point(0.77, 2).tap()
        XCTAssertTrue(app.staticTexts["Строка с пробелом"].waitForExistence(timeout: 5))
        saveScreenshot("settings")
    }

    func testWordGestures() {
        type("превет")
        saveScreenshot("words")
        swipe(from: middle, dx: 90, dy: 0)
        XCTAssertEqual(text, "Привет ")
        swipe(from: middle, dx: 90, dy: 0)
        XCTAssertEqual(text, "Привет. ")
        swipe(from: middle, dx: 0, dy: 60)
        XCTAssertEqual(text, "Привет, ")
        swipe(from: middle, dx: -90, dy: 0)
        XCTAssertEqual(text, "Привет ")
        swipe(from: middle, dx: -90, dy: 0)
        XCTAssertEqual(text, "")
    }

    func testPreviousWordAndQuickSymbols() {
        type("превет")
        swipe(from: middle, dx: 90, dy: 0)
        type("да")
        saveScreenshot("fading-words")
        swipe(from: middle, dx: 0, dy: -70)
        XCTAssertEqual(text, "Превет да")
        saveScreenshot("previous-word")
        swipe(from: middle, dx: 90, dy: 0)
        point(0.07, 3).tap()
        point(0.05, 0).tap()
        XCTAssertEqual(text, "Превет да 1")
        swipe(from: middle, dx: 90, dy: 0)
        // Held after a swipe left, the finger deletes word after word.
        swipe(from: middle, dx: -90, dy: 0, hold: 2.5)
        XCTAssertEqual(text, "")
    }

    func testShiftAndBackspaceGestures() {
        type("да")
        swipe(from: backspace, dx: 0, dy: -70)
        XCTAssertEqual(text, "Да\n")
        swipe(from: shift, dx: 90, dy: 0)
        point(0.05, 0).tap()
        XCTAssertEqual(text, "Да\n1")
        swipe(from: shift, dx: 90, dy: 0)
        swipe(from: shift, dx: 0, dy: -70)
        point(0.05, 0).tap()
        XCTAssertEqual(text.lowercased(), "да\n1q")
        swipe(from: shift, dx: 0, dy: -70)
        swipe(from: backspace, dx: 0, dy: 50)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(app.textViews.firstMatch.value(forKey: "hasKeyboardFocus") as? Bool, false)
    }

    private func letter(_ column: CGFloat, _ row: CGFloat) -> XCUICoordinate { point((column + 0.5) / 11, row) }

    private func glide(from start: XCUICoordinate, to end: XCUICoordinate, hold: TimeInterval = 0) {
        start.press(forDuration: 0.02, thenDragTo: end, withVelocity: .default, thenHoldForDuration: hold)
    }

    func testHoldingShiftTogglesGliding() {
        let space = point(0.48, 3)
        shift.press(forDuration: 0.9)
        _ = app.staticTexts["Веди палец по буквам"].waitForExistence(timeout: 3)
        glide(from: letter(8, 1), to: letter(3, 1))
        XCTAssertEqual(text, "Да")
        glide(from: letter(5, 0), to: letter(4, 0))
        XCTAssertEqual(text, "Да не")
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { self.saveScreenshot("gliding") }
        glide(from: letter(8, 1), to: letter(3, 1), hold: 4)
        XCTAssertEqual(text, "Да не да")
        swipe(from: space, dx: -70, dy: 0)
        XCTAssertEqual(text, "Да не ")
        type("я")
        swipe(from: space, dx: 70, dy: 0)
        XCTAssertEqual(text, "Да не я ")
        shift.press(forDuration: 0.9)
        type("да")
        swipe(from: middle, dx: 90, dy: 0)
        XCTAssertEqual(text, "Да не я да ")
    }

    func testOneHand() {
        // The keys take the right 82% of the width.
        func narrow(_ column: CGFloat, _ row: CGFloat) -> XCUICoordinate { point(0.18 + 0.82 * (column + 0.5) / 11, row) }
        swipe(from: point(0.92, 3), dx: 0, dy: -70)
        XCTAssertTrue(app.buttons["Во всю ширину"].waitForExistence(timeout: 5))
        saveScreenshot("one-hand")
        narrow(8, 1).tap()
        narrow(3, 1).tap()
        swipe(from: narrow(5, 1), dx: 90, dy: 0)
        XCTAssertEqual(text, "Да ", "swipes stay as they are")
        // Far from the arrow: the whole free side counts.
        app.buttons["Во всю ширину"].coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.1)).tap()
        type("я")
        swipe(from: middle, dx: 90, dy: 0)
        XCTAssertEqual(text, "Да я ")
        saveScreenshot("full-width")
        swipe(from: point(0.07, 3), dx: 0, dy: -70)
        XCTAssertTrue(app.buttons["Во всю ширину"].waitForExistence(timeout: 5))
        saveScreenshot("left-hand")
        app.buttons["Во всю ширину"].tap()
    }

    func testHolds() {
        type("м")
        point(4.5 / 11, 0).press(forDuration: 0.7)
        XCTAssertEqual(text, "Мё")
        type("д")
        swipe(from: middle, dx: -60, dy: 0, press: 0.7)
        type("ф")
        // Capital when the drag reaches the start of the text.
        XCTAssertTrue(text.lowercased().contains("ф") && !text.lowercased().hasSuffix("ф"), text)
        let before = text.count
        swipe(from: point(0.5, 2), dx: 0, dy: -70, hold: 1.2)
        XCTAssertGreaterThan(text.count, before + 2)
    }

    func testQuickPanel() {
        type("дом")
        app.buttons["Своя кнопка"].tap()
        XCTAssertTrue(app.buttons["envelope"].waitForExistence(timeout: 5))
        saveScreenshot("button-maker")
        app.buttons["envelope"].tap()
        swipe(from: middle, dx: 90, dy: 0)
        // After a space the next words cover the buttons; the last of them brings the buttons back.
        app.buttons["Кнопки"].tap()
        app.buttons["Дом"].tap()
        XCTAssertEqual(text, "Дом Дом")
        saveScreenshot("panel")
        app.buttons["Курсор в начало"].tap()
        Thread.sleep(forTimeInterval: 1)
        app.buttons["Дом"].tap()
        XCTAssertEqual(text, "ДомДом Дом")
        // A swipe that starts on a button turns to the digits.
        let button = app.buttons["Курсор в конец"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        swipe(from: button, dx: -200, dy: 0)
        Thread.sleep(forTimeInterval: 1)
        saveScreenshot("panel-digits")
        XCTAssertTrue(app.buttons["7"].isHittable)
        app.buttons["7"].tap()
        XCTAssertEqual(text, "Дом7Дом Дом")
    }

    /// Buttons outlive the app's files, as after removing and installing it again.
    func testBackup() {
        type("сад")
        app.buttons["Своя кнопка"].tap()
        XCTAssertTrue(app.buttons["envelope"].waitForExistence(timeout: 5))
        app.buttons["envelope"].tap()
        XCTAssertTrue(app.buttons["Сад"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 3)
        app.launchArguments = ["-startsAfresh", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["Сад"].waitForExistence(timeout: 60))
    }

    func testEmojiAndShortcuts() {
        type("дом")
        backspace.press(forDuration: 0.9)
        app.buttons["Добавить: Дом"].tap()
        point(0.5 / 11, 1).tap()
        XCTAssertEqual(text, "Дом")
        swipe(from: middle, dx: 90, dy: 0)
        swipe(from: point(0.5 / 11, 1), dx: 0, dy: 60)
        XCTAssertEqual(text, "Дом Дом")
        backspace.press(forDuration: 0.9)
        XCTAssertTrue(app.staticTexts["Ф"].waitForExistence(timeout: 5))
        saveScreenshot("shortcuts")
        app.buttons["Готово"].tap()
        swipe(from: backspace, dx: -90, dy: 0)
        XCTAssertTrue(app.staticTexts["😀"].waitForExistence(timeout: 5))
        saveScreenshot("emoji")
        app.staticTexts["😀"].tap()
        XCTAssertEqual(text, "Дом Дом😀")
        app.buttons["Люди"].tap()
        XCTAssertTrue(app.staticTexts["👋"].waitForExistence(timeout: 5))
        app.staticTexts["👋"].press(forDuration: 0.8)
        XCTAssertTrue(app.buttons["Оттенок 3"].waitForExistence(timeout: 5))
        saveScreenshot("emoji-tones")
        app.buttons["Оттенок 3"].tap()
        XCTAssertEqual(text, "Дом Дом😀👋🏽")
        // The tone is remembered.
        XCTAssertTrue(app.staticTexts["👋🏽"].waitForExistence(timeout: 5))
        swipe(from: middle, dx: 0, dy: 90)
        type("я")
        XCTAssertTrue(text.lowercased().hasSuffix("👋🏽я"), text)
    }

    func testNextWordsAndSplit() {
        type("я")
        swipe(from: middle, dx: 90, dy: 0)
        let offered = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Следующее слово'")).firstMatch
        XCTAssertTrue(offered.waitForExistence(timeout: 5))
        saveScreenshot("next-words")
        offered.tap()
        XCTAssertTrue(text.hasPrefix("Я ") && text.hasSuffix(" ") && text.split(separator: " ").count == 2, text)
        swipe(from: middle, dx: -90, dy: 0)
        swipe(from: middle, dx: -90, dy: 0)
        XCTAssertEqual(text, "")
        // Split, each half keeps its letters: д on the right, а on the left.
        point(0.07, 3).press(forDuration: 0.9)
        XCTAssertTrue(app.switches["Раздельная клавиатура"].waitForExistence(timeout: 5))
        app.switches["Раздельная клавиатура"].tap()
        app.buttons["Готово"].tap()
        point(0.2 + 0.8 * 8.5 / 11, 1).tap()
        point(0.8 * 3.5 / 11, 1).tap()
        swipe(from: point(0.8 * 3.5 / 11, 1), dx: 90, dy: 0)
        XCTAssertEqual(text, "Да ")
        saveScreenshot("split")
        // The next tests on this simulator expect whole rows.
        point(0.07, 3).press(forDuration: 0.9)
        XCTAssertTrue(app.switches["Раздельная клавиатура"].waitForExistence(timeout: 5))
        app.switches["Раздельная клавиатура"].tap()
        app.buttons["Готово"].tap()
    }

    func testGlassAndPhoto() {
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900)).jpegData(withCompressionQuality: 0.9) { context in
            for index in 0 ..< 12 {
                UIColor(hue: CGFloat(index) / 12, saturation: 0.8, brightness: 0.8, alpha: 1).setFill()
                context.fill(CGRect(x: index * 100, y: 0, width: 100, height: 900))
            }
        }
        UIPasteboard.general.setData(photo, forPasteboardType: "public.jpeg")
        point(0.07, 3).press(forDuration: 0.9)
        app.buttons["Темы, шрифты и цвета"].tap()
        XCTAssertTrue(app.buttons["Стекло"].waitForExistence(timeout: 5))
        app.buttons["Стекло"].tap()
        app.switches.firstMatch.tap()
        saveScreenshot("glass-settings")
        app.buttons["+ Фото из буфера"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Paste"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(app.buttons["Удалить фото"].waitForExistence(timeout: 10))
        saveScreenshot("photo-settings")
        app.buttons["Готово"].tap()
        type("превет")
        saveScreenshot("photo")
        swipe(from: middle, dx: 90, dy: 0)
        XCTAssertEqual(text, "Привет ")
    }

    func testAppearance() {
        XCTAssertTrue(app.buttons["Настройки"].waitForExistence(timeout: 60))
        app.buttons["Настройки"].tap()
        XCTAssertTrue(app.sliders.element(boundBy: 1).waitForExistence(timeout: 5))
        app.sliders.element(boundBy: 1).adjust(toNormalizedSliderPosition: 1)
        saveScreenshot("heights")
        app.buttons["Темы, шрифты и цвета"].tap()
        XCTAssertTrue(app.buttons["Бумага"].waitForExistence(timeout: 5))
        app.buttons["Бумага"].tap()
        saveScreenshot("appearance")
        saveScreenshot("appearance-top")
        app.buttons["Залитые"].tap()
        app.buttons["Mulish"].tap()
        saveScreenshot("icons")
        app.buttons["Ночь"].tap()
        app.buttons["Готово"].tap()
        type("дом")
        swipe(from: middle, dx: 90, dy: 0)
        XCTAssertEqual(text, "Дом ")
        // The letter stays up while the finger is down, on a side key too.
        DispatchQueue.global().asyncAfter(deadline: .now() + 1.5) { self.saveScreenshot("jump") }
        point(0.5 / 11, 1).press(forDuration: 3)
        // Without the jump the key itself lights up.
        app.launchArguments += ["-jump", "0"]
        app.launch()
        XCTAssertTrue(app.buttons["Настройки"].waitForExistence(timeout: 60))
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) { self.saveScreenshot("lit-key") }
        middle.press(forDuration: 6)
    }
}
