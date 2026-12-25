import UIKit
import RefleksyCore

protocol KeysViewDelegate: AnyObject {
    func keysView(_ view: KeysView, tapped key: Key, at point: KeyPoint?)
    func keysView(_ view: KeysView, picked alternate: Character)
    func keysView(_ view: KeysView, swiped swipe: Swipe, from key: Key)
    func keysViewLockedShift(_ view: KeysView)
    /// Shift, backspace or a page key was held.
    func keysView(_ view: KeysView, held key: Key)
    /// A finger held still and then moved: whole steps since the last call.
    func keysView(_ view: KeysView, movedCursorBy columns: Int, rows: Int)
    /// Two fingers went up or down together.
    func keysView(_ view: KeysView, swipedWithTwoFingers swipe: Swipe)
}

/// Draws the keys and turns touches into taps, swipes and holds.
final class KeysView: UIView {
    weak var delegate: KeysViewDelegate?

    var layout = Layout.make(language: .russian, page: .letters, showsGlobe: false) {
        didSet { setNeedsDisplay() }
    }
    var page = KeyboardPage.letters
    var language = Language.russian { didSet { setNeedsDisplay() } }
    var shift = ShiftState.off { didSet { if shift != oldValue { setNeedsDisplay() } } }
    var look = Look(Settings.shared) { didSet { setNeedsDisplay() } }

    private final class Track {
        let key: Key
        let start: CGPoint
        let began = Date()
        var current: CGPoint
        var showsAlternate = false
        /// The touch already did its job, so lifting the finger does nothing.
        var isSpent = false
        var timer: Timer?
        /// Set once the finger has rested long enough to move the cursor.
        var isHeld = false
        /// Where the last cursor step was counted from.
        var cursorOrigin: CGPoint?
        init(key: Key, start: CGPoint) {
            self.key = key
            self.start = start
            current = start
        }
        var travel: (dx: Float, dy: Float) { (Float(current.x - start.x), Float(current.y - start.y)) }
        var swipe: Swipe? { GestureClassifier.swipe(dx: travel.dx, dy: travel.dy) }
    }

    /// The wave of light over the middle row after a space.
    private let flash = CAGradientLayer()
    private var theme: Theme { look.theme }
    private var tracks: [UITouch: Track] = [:]
    /// Two fingers that landed almost at once: a two-finger swipe, or just fast typing.
    /// Nothing is typed until it is clear which.
    private var pair: (first: Track, second: Track)?
    private var lastShiftTap = Date.distantPast

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        contentMode = .redraw
        isOpaque = false
        backgroundColor = .clear
        flash.startPoint = CGPoint(x: 0, y: 0.5)
        flash.endPoint = CGPoint(x: 1, y: 0.5)
        flash.opacity = 0
        layer.addSublayer(flash)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Room above the letters for the word choice, in the colour of the top row.
    static let topInset: CGFloat = 12

    private var rowHeight: CGFloat { (bounds.height - Self.topInset) / CGFloat(layout.rows.count) }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Fast typing overlaps fingers: the earlier key counts as soon as the next is hit.
        settlePair()
        let resting = tracks.values.filter { !$0.isSpent && $0.swipe == nil }
        var partner = resting.count == 1 && touches.count == 1 ? resting[0] : nil
        if let track = partner, track.isHeld || Date().timeIntervalSince(track.began) > 0.15 { partner = nil }
        for track in resting where track !== partner { finish(track) }
        var added: [Track] = []
        for touch in touches {
            let point = touch.location(in: self)
            let key = layout.key(x: Float(point.x / max(bounds.width, 1)), y: Float((point.y - Self.topInset) / max(rowHeight, 1)))
            let track = Track(key: key, start: point)
            tracks[touch] = track
            added.append(track)
        }
        if let partner {
            pair = (partner, added[0])
        } else if added.count == 2, resting.isEmpty {
            pair = (added[0], added[1])
        }
        if let pair {
            pair.first.timer?.invalidate()
        } else {
            added.forEach(startHold)
        }
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let track = tracks[touch], !track.isSpent else { continue }
            let before = track.swipe
            track.current = touch.location(in: self)
            if pair != nil { continue }
            if track.isHeld {
                moveCursor(track)
                continue
            }
            if track.swipe != before, !track.showsAlternate {
                startSwipeHold(track)
            }
        }
        if let (first, second) = pair,
           let swipe = GestureClassifier.pairSwipe(first.travel, second.travel) {
            pair = nil
            first.isSpent = true
            second.isSpent = true
            setNeedsDisplay()
            delegate?.keysView(self, swipedWithTwoFingers: swipe)
        }
    }

    private func startSwipeHold(_ track: Track) {
        track.timer?.invalidate()
        if track.swipe == .left, track.key.kind != .space, track.key.kind != .backspace {
            // Keep holding after a swipe left to go on deleting.
            repeatAction(track, after: 0.5, every: 0.25) { [weak self] in
                guard let self else { return }
                self.delegate?.keysView(self, swiped: .left, from: track.key)
            }
        }
        if track.swipe == .up, case .character(let c) = track.key.kind {
            // Keep holding after a swipe up to repeat the character.
            repeatAction(track, after: 0.45, every: 0.09) { [weak self] in
                guard let self else { return }
                self.delegate?.keysView(self, picked: c)
            }
        }
        setNeedsDisplay()
    }

    /// The two fingers were fast typing after all: the first key counts now, the second goes on.
    private func settlePair() {
        guard let (first, second) = pair else { return }
        pair = nil
        finish(first)
        if second.swipe == nil { startHold(second) } else { startSwipeHold(second) }
    }

    private func moveCursor(_ track: Track) {
        let step = CGSize(width: 9, height: 24)
        if track.cursorOrigin == nil {
            guard hypot(track.current.x - track.start.x, track.current.y - track.start.y) > 12 else { return }
            track.cursorOrigin = track.current
            track.showsAlternate = false
            setNeedsDisplay()
        }
        guard var origin = track.cursorOrigin else { return }
        let columns = Int((track.current.x - origin.x) / step.width)
        let rows = Int((track.current.y - origin.y) / step.height)
        guard columns != 0 || rows != 0 else { return }
        // One direction at a time, so that a slightly slanted drag does not jump lines.
        if rows != 0 {
            origin = CGPoint(x: track.current.x, y: origin.y + CGFloat(rows) * step.height)
            delegate?.keysView(self, movedCursorBy: 0, rows: rows)
        } else {
            origin.x += CGFloat(columns) * step.width
            delegate?.keysView(self, movedCursorBy: columns, rows: 0)
        }
        track.cursorOrigin = origin
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches { tracks[touch]?.current = touch.location(in: self) }
        settlePair()
        for track in touches.compactMap({ tracks.removeValue(forKey: $0) }).sorted(by: { $0.began < $1.began }) {
            finish(track)
        }
        setNeedsDisplay()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pair = nil
        for touch in touches { tracks.removeValue(forKey: touch)?.timer?.invalidate() }
        setNeedsDisplay()
    }

    func cancelTouches() {
        pair = nil
        tracks.values.forEach { $0.timer?.invalidate() }
        tracks.removeAll()
        setNeedsDisplay()
    }

    private func finish(_ track: Track) {
        track.timer?.invalidate()
        guard !track.isSpent else { return }
        track.isSpent = true
        if track.cursorOrigin != nil { return }
        if track.showsAlternate, let alternate = track.key.alternate {
            delegate?.keysView(self, picked: alternate)
        } else if let swipe = track.swipe {
            delegate?.keysView(self, swiped: swipe, from: track.key)
        } else if track.key.kind == .shift, Date().timeIntervalSince(lastShiftTap) < 0.35 {
            lastShiftTap = .distantPast
            delegate?.keysViewLockedShift(self)
        } else {
            if track.key.kind == .shift { lastShiftTap = Date() }
            delegate?.keysView(self, tapped: track.key, at: keyPoint(track.start))
        }
    }

    private func keyPoint(_ point: CGPoint) -> KeyPoint? {
        guard page == .letters, bounds.width > 0, rowHeight > 0 else { return nil }
        return KeyPoint(x: Float(point.x / bounds.width) / Layout.letterWidth(language),
                        y: Float((point.y - Self.topInset) / rowHeight))
    }

    private func startHold(_ track: Track) {
        switch track.key.kind {
        case .shift, .backspace, .page:
            track.timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
                guard let self else { return }
                track.isSpent = true
                self.delegate?.keysView(self, held: track.key)
            }
        case .character, .space:
            track.timer = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: false) { [weak self] _ in
                track.isHeld = true
                track.showsAlternate = track.key.alternate != nil
                self?.setNeedsDisplay()
            }
        case .enter, .globe, .settings: break
        }
    }

    private func repeatAction(_ track: Track, after delay: TimeInterval, every interval: TimeInterval,
                              action: @escaping () -> Void) {
        track.timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            track.isSpent = true
            action()
            track.timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in action() }
        }
    }

    // MARK: Drawing

    /// Light runs over the middle row from left to right and fades.
    func flashMiddleRow() {
        let color = theme[.flash].cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        flash.frame = CGRect(x: 0, y: Self.topInset + rowHeight, width: bounds.width, height: rowHeight)
        flash.colors = [color, color, theme[.flash].withAlphaComponent(0).cgColor]
        flash.locations = [0, 1, 1]
        CATransaction.commit()
        let wave = CABasicAnimation(keyPath: "locations")
        wave.fromValue = [-0.6, -0.5, 0]
        wave.toValue = [0, 1, 1.5]
        wave.duration = 0.26
        wave.timingFunction = CAMediaTimingFunction(name: .easeOut)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.6, 1]
        fade.duration = 0.44
        flash.add(wave, forKey: "wave")
        flash.add(fade, forKey: "fade")
    }

    override func draw(_ rect: CGRect) {
        for (index, row) in layout.rows.enumerated() {
            let band = CGRect(x: 0, y: Self.topInset + CGFloat(index) * rowHeight, width: bounds.width, height: rowHeight)
            theme.band(index).setFill()
            UIRectFill(index == 0 ? CGRect(x: 0, y: 0, width: band.width, height: band.maxY) : band)
            for key in row {
                let frame = CGRect(x: CGFloat(key.x) * bounds.width, y: band.minY,
                                   width: CGFloat(key.width) * bounds.width, height: rowHeight)
                draw(key, in: frame)
            }
        }
    }

    private func draw(_ key: Key, in frame: CGRect) {
        let track = tracks.values.first { !$0.isSpent && $0.key == key && ($0.swipe == nil || $0.showsAlternate) }
        if track != nil || key.kind != .space {
            theme[track == nil ? .key : .pressedKey].setFill()
            UIBezierPath(roundedRect: frame.insetBy(dx: 2, dy: 3), cornerRadius: 8).fill()
        }
        switch key.kind {
        case .character(let c):
            let shown = track?.showsAlternate == true ? key.alternate ?? c : c
            let isUpper = shift != .off && page == .letters
            draw(text: isUpper ? String(shown).uppercased() : String(shown), size: look.letterFont.pointSize, in: frame)
        case .shift:
            draw(symbol: shift == .locked ? "capslock.fill" : shift == .on ? "shift.fill" : "shift", in: frame)
        case .backspace: draw(symbol: "delete.left", in: frame)
        case .enter: draw(symbol: "return", in: frame)
        case .globe: draw(symbol: "globe", in: frame)
        case .settings: draw(symbol: "gearshape", in: frame)
        case .page(let page):
            let title = page == .letters ? (language == .russian ? "АБВ" : "ABC") : page == .numbers ? "123" : "#+="
            draw(text: title, size: 15, in: frame)
        case .space:
            theme[.spaceKey].setFill()
            UIBezierPath(roundedRect: frame.insetBy(dx: 4, dy: 8), cornerRadius: 8).fill()
            draw(text: "‹ \(language.title) ›", size: 14, alpha: 0.8, in: frame)
        }
    }

    private func draw(text: String, size: CGFloat, alpha: CGFloat = 1, in frame: CGRect) {
        let string = NSAttributedString(string: text, attributes: [
            .font: look.letterFont.withSize(size),
            .foregroundColor: theme[.letters].withAlphaComponent(theme[.letters].cgColor.alpha * alpha),
        ])
        let extent = string.size()
        string.draw(at: CGPoint(x: frame.midX - extent.width / 2, y: frame.midY - extent.height / 2))
    }

    private func draw(symbol: String, in frame: CGRect) {
        let configuration = UIImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        guard let image = UIImage(systemName: symbol, withConfiguration: configuration)?
            .withTintColor(theme[.letters], renderingMode: .alwaysOriginal) else { return }
        image.draw(at: CGPoint(x: frame.midX - image.size.width / 2, y: frame.midY - image.size.height / 2))
    }
}
