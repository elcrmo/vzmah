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
    /// A finger came down on a key.
    func keysView(_ view: KeysView, touched key: Key)
    /// Two fingers went sideways apart (true) or together (false).
    func keysView(_ view: KeysView, spreadApart: Bool)
    /// A finger went over the letters without a break.
    func keysView(_ view: KeysView, glidedAlong way: [KeyPoint])
    /// Two fingers went the same way together.
    func keysView(_ view: KeysView, swipedWithTwoFingers swipe: Swipe)
}

/// Draws the keys and turns touches into taps, swipes and holds.
final class KeysView: UIView {
    weak var delegate: KeysViewDelegate?

    var layout = Layout.make(language: .russian, page: .letters, showsGlobe: false) {
        didSet {
            setNeedsDisplay()
            setNeedsLayout()
        }
    }
    var page = KeyboardPage.letters
    var language = Language.russian {
        didSet {
            guard language != oldValue else { return }
            setNeedsDisplay()
            announceLanguage()
        }
    }
    /// Whether a finger moving over the letters draws a word instead of making a swipe.
    var glides = false {
        didSet {
            guard glides != oldValue else { return }
            cancelTouches()
            announceLanguage()
        }
    }
    /// The keys in two halves with a gap between them, for two thumbs.
    var isSplit = false {
        didSet {
            guard isSplit != oldValue else { return }
            cancelTouches()
            setNeedsDisplay()
            setNeedsLayout()
        }
    }
    private static let splitGap: CGFloat = 0.2
    var shift = ShiftState.off {
        didSet {
            guard shift != oldValue else { return }
            jumps.forEach(paint)
            setNeedsDisplay()
        }
    }
    var look = Look(Settings.shared) {
        didSet {
            setNeedsDisplay()
            setNeedsLayout()
        }
    }

    private final class Track {
        var key: Key
        let start: CGPoint
        let began = Date()
        var current: CGPoint
        var showsAlternate = false
        /// The touch already did its job, so lifting the finger does nothing.
        var isSpent = false
        /// A page key turns the page as soon as it is touched. A hold or a swipe still counts.
        var hasTurnedPage: Bool { turnedFrom != nil }
        var turnedFrom: KeyboardPage?
        var timer: Timer?
        /// Set once the finger has rested long enough to move the cursor.
        var isHeld = false
        /// Where the last cursor step was counted from.
        var cursorOrigin: CGPoint?
        private let swipeLength: Float
        /// Everywhere the finger has been.
        var way: [CGPoint]
        /// The finger may draw a word, so it never makes a swipe.
        let canGlide: Bool
        var isGliding = false
        init(key: Key, start: CGPoint, swipeLength: Float, canGlide: Bool) {
            self.canGlide = canGlide
            way = [start]
            self.key = key
            self.swipeLength = swipeLength
            self.start = start
            current = start
        }
        var travel: (dx: Float, dy: Float) { (Float(current.x - start.x), Float(current.y - start.y)) }
        var swipe: Swipe? { canGlide ? nil : GestureClassifier.swipe(dx: travel.dx, dy: travel.dy, threshold: swipeLength) }
    }

    /// A letter off its place: up while the finger is down, then on its way back.
    private final class Jump {
        let key: Key
        let layer = CALayer()
        /// Light around the letter, if pressed keys are to light up.
        var glow: CAGradientLayer?
        var showsAlternate = false
        var isLanding = false
        init(key: Key) { self.key = key }
    }

    private var jumps: [Jump] = []
    /// The wave of light over the middle row after a space.
    private let flash = CAGradientLayer()
    /// The line that follows a finger drawing a word.
    private let trail = CAShapeLayer()
    /// The name on the space key: bright after a change, then faint.
    private let languageLabel = UILabel()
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
        flash.opacity = 0
        layer.addSublayer(flash)
        trail.fillColor = nil
        trail.lineWidth = 5
        trail.lineCap = .round
        trail.lineJoin = .round
        trail.zPosition = 1
        layer.addSublayer(trail)
        languageLabel.textAlignment = .center
        addSubview(languageLabel)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let space = layout.rows.joined().first { $0.kind == .space }
        languageLabel.isHidden = space == nil
        guard let space, let place = frame(of: space) else { return }
        // While words are drawn, the space key takes the swipes of the letters.
        languageLabel.text = glides ? "∿ \(language.title.lowercased()) ∿" : "◁ \(language.title.lowercased()) ▷"
        languageLabel.font = look.letterFont.withSize(11)
        languageLabel.textColor = theme[.letters]
        // Not `frame`: a fade may be running.
        languageLabel.bounds = CGRect(origin: .zero, size: place.size)
        languageLabel.center = CGPoint(x: place.midX, y: place.midY)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil else { return }
        announceLanguage()
        receiveTouchesAtOnce()
    }

    /// iOS holds back touches near the sides of the screen in case they become a system
    /// gesture, so the outer keys would react only once the finger is gone.
    func receiveTouchesAtOnce() {
        window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    private func announceLanguage() {
        setNeedsLayout()
        languageLabel.layer.removeAllAnimations()
        languageLabel.alpha = 1
        UIView.animate(withDuration: 0.3, delay: 1.7, options: [.allowUserInteraction, .curveEaseInOut]) {
            self.languageLabel.alpha = 0.18
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// How far a finger has to go before it is a swipe.
    var swipeLength = GestureClassifier.usualLength

    /// Room above the letters for the word choice, in the colour of the top row.
    var topInset: CGFloat = 5 { didSet {
            guard topInset != oldValue else { return }
            setNeedsDisplay()
            setNeedsLayout()
        } }

    /// Keeps the words as close to the top letters as Fleksy does, whatever the key height.
    static func topInset(rowHeight: CGFloat, wordSize: CGFloat) -> CGFloat {
        max(5, 32 - rowHeight / 2) + max(wordSize - 11, 0)
    }

    private var rowHeight: CGFloat { (bounds.height - topInset) / CGFloat(layout.rows.count) }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Fast typing overlaps fingers: the earlier key counts as soon as the next is hit.
        settlePair()
        let resting = tracks.values.filter { !$0.isSpent && $0.swipe == nil }
        var partner = resting.count == 1 && touches.count == 1 ? resting[0] : nil
        if let track = partner, track.isHeld || track.isGliding || track.hasTurnedPage || Date().timeIntervalSince(track.began) > 0.15 { partner = nil }
        for track in resting where track !== partner { finish(track) }
        var added: [Track] = []
        for touch in touches {
            let point = touch.location(in: self)
            let key = self.key(at: point)
            let track = Track(key: key, start: point, swipeLength: swipeLength, canGlide: canGlide(from: key))
            tracks[touch] = track
            delegate?.keysView(self, touched: key)
            jump(key)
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
        if added.count == 1, pair == nil, case .page = added[0].key.kind {
            added[0].turnedFrom = page
            delegate?.keysView(self, tapped: added[0].key, at: nil)
        }
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let track = tracks[touch], !track.isSpent else { continue }
            let before = track.swipe
            track.current = touch.location(in: self)
            if track.canGlide {
                track.way += (event?.coalescedTouches(for: touch) ?? [touch]).map { $0.location(in: self) }
            }
            if let (first, second) = pair {
                // One finger far ahead of a resting one is not the two together.
                let other = track === first ? second : first
                if hypot(track.travel.dx, track.travel.dy) >= swipeLength, hypot(other.travel.dx, other.travel.dy) < 10 { settlePair() }
                continue
            }
            if track.canGlide {
                follow(track)
                continue
            }
            if track.isHeld {
                moveCursor(track)
                continue
            }
            if track.swipe != before, !track.showsAlternate {
                land(track.key)
                startSwipeHold(track)
            }
        }
        if let (first, second) = pair {
            let (left, right) = first.start.x <= second.start.x ? (first, second) : (second, first)
            if let apart = GestureClassifier.spread(left: left.travel, right: right.travel, threshold: swipeLength) {
                endPair()
                delegate?.keysView(self, spreadApart: apart)
            } else if let swipe = GestureClassifier.pairSwipe(first.travel, second.travel, threshold: swipeLength) {
                endPair()
                delegate?.keysView(self, swipedWithTwoFingers: swipe)
            }
        }
    }

    private func endPair() {
        guard let (first, second) = pair else { return }
        pair = nil
        first.isSpent = true
        second.isSpent = true
        land(first.key)
        land(second.key)
        setNeedsDisplay()
    }

    // MARK: Words drawn over the letters

    private func canGlide(from key: Key) -> Bool {
        guard glides, page == .letters, case .character(let c) = key.kind else { return false }
        return language.owns(c)
    }

    private func hasLeftKey(_ track: Track) -> Bool {
        let letter = bounds.width * CGFloat(Layout.letterWidth(language))
        return hypot(CGFloat(track.travel.dx), CGFloat(track.travel.dy)) > letter * 0.6
    }

    private func follow(_ track: Track) {
        if !track.isGliding {
            guard hasLeftKey(track) else { return }
            track.isGliding = true
            track.isHeld = false
            track.showsAlternate = false
            track.timer?.invalidate()
            land(track.key)
            setNeedsDisplay()
        }
        let path = UIBezierPath()
        path.move(to: track.way[0])
        track.way.dropFirst().forEach { path.addLine(to: $0) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trail.removeAllAnimations()
        trail.opacity = 1
        trail.strokeColor = theme[.letters].withAlphaComponent(0.55).cgColor
        trail.path = path.cgPath
        CATransaction.commit()
    }

    private func fadeTrail() {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = 0.25
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trail.opacity = 0
        CATransaction.commit()
        trail.add(fade, forKey: "fade")
    }

    /// False if the finger hardly left its key: that is a tap.
    private func finishGlide(_ track: Track) -> Bool {
        if track.isGliding { fadeTrail() }
        let way = track.way.compactMap(keyPoint)
        guard GlideDecoder.length(way) >= GlideDecoder.shortestWay else { return false }
        delegate?.keysView(self, glidedAlong: way)
        return true
    }

    private func startSwipeHold(_ track: Track) {
        track.timer?.invalidate()
        if track.swipe == .left, track.key.kind != .space || glides, track.key.kind != .backspace {
            track.isSpent = true
            deleteWords(track)
        } else if let swipe = track.swipe, !canRepeat(track) {
            // No need to wait for the finger to leave.
            finish(track, as: swipe)
        }
        if !track.isSpent, track.swipe == .up, case .character(let c) = track.key.kind {
            // Keep holding after a swipe up to repeat the character.
            repeatAction(track, after: 0.45, every: 0.09) { [weak self] in
                guard let self else { return }
                self.delegate?.keysView(self, picked: c)
            }
        }
        setNeedsDisplay()
    }

    /// A swipe up may become a held one, so it counts once the finger is gone.
    private func canRepeat(_ track: Track) -> Bool {
        if track.swipe == .up, case .character = track.key.kind { return true }
        return false
    }

    /// A swipe right goes from the letters to the symbols or back, and the touch may have done that.
    private func hasArrived(_ track: Track) -> Bool {
        guard let start = track.turnedFrom else { return false }
        return start == .letters || page == .letters
    }

    private func finish(_ track: Track, as swipe: Swipe) {
        track.isSpent = true
        if swipe == .right, hasArrived(track) { return }
        delegate?.keysView(self, swiped: swipe, from: track.key)
    }

    /// A swipe left deletes at once; while the finger stays, more words follow, ever faster.
    private func deleteWords(_ track: Track, pauses: ArraySlice<TimeInterval> = [0.4, 0.25, 0.13, 0.1]) {
        delegate?.keysView(self, swiped: .left, from: track.key)
        track.timer = Timer.scheduledTimer(withTimeInterval: pauses.first ?? 0.1, repeats: false) { [weak self] _ in
            self?.deleteWords(track, pauses: pauses.dropFirst())
        }
    }

    /// The two fingers were fast typing after all: the first key counts now, the second goes on.
    private func settlePair() {
        guard let (first, second) = pair else { return }
        pair = nil
        finish(first)
        if second.canGlide { follow(second) }
        if second.isGliding { return }
        if second.swipe == nil { startHold(second) } else { startSwipeHold(second) }
    }

    private func moveCursor(_ track: Track) {
        let step = CGSize(width: 9, height: 24)
        if track.cursorOrigin == nil {
            guard hypot(track.current.x - track.start.x, track.current.y - track.start.y) > 12 else { return }
            track.cursorOrigin = track.current
            track.showsAlternate = false
            land(track.key)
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
        for touch in touches {
            tracks[touch]?.current = touch.location(in: self)
            tracks[touch]?.way.append(touch.location(in: self))
        }
        settlePair()
        for track in touches.compactMap({ tracks.removeValue(forKey: $0) }).sorted(by: { $0.began < $1.began }) {
            finish(track)
        }
        setNeedsDisplay()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        pair = nil
        for track in touches.compactMap({ tracks.removeValue(forKey: $0) }) {
            track.timer?.invalidate()
            land(track.key)
            if track.isGliding { fadeTrail() }
        }
        setNeedsDisplay()
    }

    func cancelTouches() {
        pair = nil
        if tracks.values.contains(where: \.isGliding) { fadeTrail() }
        tracks.values.forEach { $0.timer?.invalidate() }
        tracks.removeAll()
        jumps.forEach { $0.layer.removeFromSuperlayer() }
        jumps.removeAll()
        setNeedsDisplay()
    }

    /// The keys changed under fingers that are already down: they press what is there now.
    func carryTouchesOver() {
        jumps.forEach { $0.layer.removeFromSuperlayer() }
        jumps.removeAll()
        for track in tracks.values where !track.isSpent && !track.hasTurnedPage {
            track.key = key(at: track.start)
            jump(track.key)
        }
        setNeedsDisplay()
    }

    private func key(at point: CGPoint) -> Key {
        layout.key(x: Float(layoutX(point.x)), y: Float((point.y - topInset) / max(rowHeight, 1)))
    }

    /// Finds the fonts for the symbols early: the first look takes long enough to hold up a touch.
    func prepareSymbols() {
        let font = look.letterFont
        let symbols = [KeyboardPage.numbers, .symbols]
            .flatMap { Layout.make(language: language, page: $0, showsGlobe: false).rows.joined() }
            .compactMap { key -> Character? in if case .character(let c) = key.kind { return c } else { return nil } }
        DispatchQueue.global(qos: .utility).async {
            _ = NSAttributedString(string: String(symbols), attributes: [.font: font]).size()
        }
    }

    private func finish(_ track: Track) {
        track.timer?.invalidate()
        land(track.key)
        guard !track.isSpent else { return }
        track.isSpent = true
        if track.cursorOrigin != nil { return }
        if track.hasTurnedPage, track.swipe == nil { return }
        // A quick one may end before it was ever seen to move.
        if track.isGliding || track.canGlide && hasLeftKey(track), finishGlide(track) { return }
        if track.showsAlternate, let alternate = track.key.alternate {
            delegate?.keysView(self, picked: alternate)
        } else if let swipe = track.swipe {
            finish(track, as: swipe)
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
        return KeyPoint(x: Float(layoutX(point.x)) / Layout.letterWidth(language),
                        y: Float((point.y - topInset) / rowHeight))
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
                // A finger already on its way is a slow swipe, not a rest.
                guard hypot(track.travel.dx, track.travel.dy) < 12 else { return }
                track.isHeld = true
                track.showsAlternate = track.key.alternate != nil
                guard let self else { return }
                if track.showsAlternate, let jump = self.jumps.first(where: { $0.key == track.key }) {
                    jump.showsAlternate = true
                    self.paint(jump)
                }
                self.setNeedsDisplay()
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

    // MARK: Jumping letters

    private func frame(of key: Key) -> CGRect? {
        guard let row = layout.rows.firstIndex(where: { $0.contains(key) }) else { return nil }
        let span = span(of: key)
        return CGRect(x: span.x, y: topInset + CGFloat(row) * rowHeight, width: span.width, height: rowHeight)
    }

    /// Where a key stands across the view, in points. Split, each key keeps to its half and the
    /// space key stretches over the gap.
    private func span(of key: Key) -> (x: CGFloat, width: CGFloat) {
        let width = bounds.width, start = CGFloat(key.x), end = CGFloat(key.x + key.width)
        guard isSplit else { return (start * width, (end - start) * width) }
        let gap = Self.splitGap
        func left(_ x: CGFloat) -> CGFloat { x * (1 - gap) * width }
        func right(_ x: CGFloat) -> CGFloat { (x * (1 - gap) + gap) * width }
        if key.kind == .space { return (left(start), right(end) - left(start)) }
        let isRight = (start + end) / 2 >= 0.4999
        let from = isRight ? right(start) : left(start), to = isRight ? right(end) : left(end)
        return (from, to - from)
    }

    /// A point across the view as a fraction of the layout's width.
    private func layoutX(_ x: CGFloat) -> CGFloat {
        let fraction = x / max(bounds.width, 1)
        guard isSplit else { return fraction }
        let gap = Self.splitGap
        if fraction <= (1 - gap) / 2 { return fraction / (1 - gap) }
        if fraction >= (1 + gap) / 2 { return (fraction - gap) / (1 - gap) }
        return 0.5
    }

    private func jump(_ key: Key) {
        guard look.jump > 0, key.kind != .space, var place = frame(of: key) else { return }
        jumps.first { $0.key == key }.map(remove)
        // The top letters have less room above them.
        place.origin.y -= min(look.jump * rowHeight, max(place.midY - look.letterFont.pointSize * 0.6, 0))
        let jump = Jump(key: key)
        jumps.append(jump)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        jump.layer.frame = place
        paint(jump)
        if look.highlightsKeys { addGlow(to: jump) }
        layer.addSublayer(jump.layer)
        CATransaction.commit()
    }

    private func addGlow(to jump: Jump) {
        let color = theme[.pressedKey], glow = CAGradientLayer()
        glow.type = .radial
        glow.startPoint = CGPoint(x: 0.5, y: 0.5)
        glow.endPoint = CGPoint(x: 1, y: 1)
        // The edge fades out, so the middle has to be stronger than a whole lit key.
        let strong = color.withAlphaComponent(min(color.cgColor.alpha * 2.2, 1))
        glow.colors = [strong, color, color.withAlphaComponent(0)].map(\.cgColor)
        glow.locations = [0, 0.45, 1]
        let size = rowHeight, bounds = jump.layer.bounds
        glow.frame = CGRect(x: bounds.midX - size / 2, y: bounds.midY - size / 2, width: size, height: size)
        jump.layer.addSublayer(glow)
        jump.glow = glow
    }

    private func land(_ key: Key) {
        guard let jump = jumps.first(where: { $0.key == key }), !jump.isLanding, let place = frame(of: key) else { return }
        jump.isLanding = true
        let fall = CABasicAnimation(keyPath: "position.y")
        fall.fromValue = jump.layer.position.y
        fall.toValue = place.midY
        fall.duration = 0.3
        fall.timingFunction = CAMediaTimingFunction(name: .easeOut)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.jumps.contains(where: { $0 === jump }) else { return }
            self.remove(jump)
            self.setNeedsDisplay()
        }
        jump.layer.position.y = place.midY
        jump.layer.add(fall, forKey: "fall")
        if let glow = jump.glow {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            fade.duration = fall.duration
            glow.opacity = 0
            glow.add(fade, forKey: "fade")
        }
        CATransaction.commit()
    }

    private func remove(_ jump: Jump) {
        jump.layer.removeFromSuperlayer()
        jumps.removeAll { $0 === jump }
    }

    private func paint(_ jump: Jump) {
        let size = jump.layer.bounds.size
        guard size.width > 0, size.height > 0 else { return }
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            drawLabel(jump.key, showsAlternate: jump.showsAlternate, in: CGRect(origin: .zero, size: size))
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        jump.layer.contentsScale = image.scale
        jump.layer.contents = image.cgImage
        CATransaction.commit()
    }

    // MARK: Drawing

    /// Light runs over the middle row the way the finger went, and fades.
    func flashMiddleRow(_ direction: Swipe = .right) {
        let color = theme[.flash].cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        flash.frame = CGRect(x: 0, y: topInset + rowHeight, width: bounds.width, height: rowHeight)
        switch direction {
        case .right: (flash.startPoint, flash.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5))
        case .left: (flash.startPoint, flash.endPoint) = (CGPoint(x: 1, y: 0.5), CGPoint(x: 0, y: 0.5))
        case .down: (flash.startPoint, flash.endPoint) = (CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 1))
        case .up: (flash.startPoint, flash.endPoint) = (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
        }
        flash.colors = [color, color, theme[.flash].withAlphaComponent(0).cgColor]
        flash.locations = [0, 1, 1]
        CATransaction.commit()
        let wave = CABasicAnimation(keyPath: "locations")
        wave.fromValue = [-0.6, -0.5, 0]
        wave.toValue = [0, 1, 1.5]
        wave.duration = 0.18
        wave.timingFunction = CAMediaTimingFunction(name: .easeOut)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [1, 1, 0]
        fade.keyTimes = [0, 0.5, 1]
        fade.duration = 0.34
        flash.add(wave, forKey: "wave")
        flash.add(fade, forKey: "fade")
        // On screen now, before the text changes: that takes a moment.
        CATransaction.flush()
    }

    override func draw(_ rect: CGRect) {
        for (index, row) in layout.rows.enumerated() {
            let band = CGRect(x: 0, y: topInset + CGFloat(index) * rowHeight, width: bounds.width, height: rowHeight)
            look.band(index).setFill()
            UIRectFill(index == 0 ? CGRect(x: 0, y: 0, width: band.width, height: band.maxY) : band)
            for key in row {
                let span = span(of: key)
                draw(key, in: CGRect(x: span.x, y: band.minY, width: span.width, height: rowHeight))
            }
        }
    }

    private func draw(_ key: Key, in frame: CGRect) {
        let track = tracks.values.first { !$0.isSpent && !$0.isGliding && $0.key == key && ($0.swipe == nil || $0.showsAlternate) }
        // A jumping letter carries its light along; otherwise the key itself lights up.
        let isLit = track != nil && look.highlightsKeys && (look.jump == 0 || key.kind == .space)
        if key.kind != .space || isLit {
            theme[isLit ? .pressedKey : .key].setFill()
            UIBezierPath(roundedRect: frame.insetBy(dx: 2, dy: 3), cornerRadius: 8).fill()
            if look.hasGlassKeys, key.kind != .space { drawGlass(in: frame.insetBy(dx: 2.5, dy: 3.5)) }
        }
        if key.kind == .space {
            let place = frame.insetBy(dx: 4, dy: 8)
            theme[.spaceKey].setFill()
            UIBezierPath(roundedRect: place, cornerRadius: 8).fill()
            if look.hasGlassKeys { drawGlass(in: place) }
        }
        if !jumps.contains(where: { $0.key == key }) {
            drawLabel(key, showsAlternate: track?.showsAlternate == true, in: frame)
        }
    }

    /// A pane that catches light along its top edge.
    private func drawGlass(in frame: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), let gradient = Self.glass else { return }
        let path = UIBezierPath(roundedRect: frame, cornerRadius: 8)
        context.saveGState()
        path.addClip()
        context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: frame.minY), end: CGPoint(x: 0, y: frame.maxY), options: [])
        context.restoreGState()
        UIColor(white: 1, alpha: 0.22).setStroke()
        path.lineWidth = 0.7
        path.stroke()
    }

    private static let glass = CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [UIColor(white: 1, alpha: 0.22).cgColor, UIColor(white: 1, alpha: 0.06).cgColor] as CFArray,
        locations: [0, 1])

    /// The letter or symbol of a key, without its background.
    private func drawLabel(_ key: Key, showsAlternate: Bool, in frame: CGRect) {
        switch key.kind {
        case .character(let c):
            let shown = showsAlternate ? key.alternate ?? c : c
            let isUpper = shift != .off && page == .letters
            draw(text: isUpper ? String(shown).uppercased() : String(shown), size: look.letterFont.pointSize, in: frame)
        case .shift:
            draw(shift == .locked ? .caps : shift == .on ? .shiftOn : .shift, in: frame)
        case .backspace: draw(.backspace, in: frame)
        case .enter: draw(.enter, in: frame)
        case .globe: draw(.globe, in: frame)
        case .settings: draw(.settings, in: frame)
        case .page(let page):
            let title = page == .letters ? (language == .russian ? "АБВ" : "ABC") : page == .numbers ? "123" : "#+="
            draw(text: title, size: 15, in: frame)
        case .space: break // languageLabel
        }
    }

    private func draw(text: String, size: CGFloat, in frame: CGRect) {
        let string = NSAttributedString(string: text, attributes: [
            .font: look.letterFont.withSize(size),
            .foregroundColor: theme[.letters],
        ])
        let extent = string.size()
        string.draw(at: CGPoint(x: frame.midX - extent.width / 2, y: frame.midY - extent.height / 2))
    }

    private func draw(_ icon: Icon, in frame: CGRect) {
        let color = theme[.letters]
        let tint = color.withAlphaComponent(color.cgColor.alpha * look.icons.opacity(icon))
        guard let image = look.icons.image(icon, size: 18)?.withTintColor(tint, renderingMode: .alwaysOriginal) else { return }
        image.draw(at: CGPoint(x: frame.midX - image.size.width / 2, y: frame.midY - image.size.height / 2))
    }
}
