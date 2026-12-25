import UIKit
import RefleksyCore

/// The word choice over the top letter row: the current word in the middle, the
/// ones a swipe up or down leads to on its sides. Touches go through to the keys.
final class WordsView: UIView {
    static let height: CGFloat = 26
    /// Room for larger words, so that they keep clear of the letters.
    static func height(wordSize: CGFloat) -> CGFloat { height + max(wordSize - 11, 0) }

    /// One word in both of its colours, so that a change of colour can be animated.
    private final class Word: UIView {
        private let chosen = UILabel()
        private let other = UILabel()

        override init(frame: CGRect) {
            super.init(frame: frame)
            for label in [chosen, other] {
                WordsView.style(label)
                label.frame = bounds
                label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                addSubview(label)
            }
        }

        required init?(coder: NSCoder) { fatalError("not used") }

        func apply(_ look: Look) {
            chosen.textColor = look.theme[.chosenWord]
            other.textColor = look.theme[.otherWords]
            for label in [chosen, other] { label.font = look.wordFont }
        }

        func show(_ text: String) {
            chosen.text = text
            other.text = text
        }

        /// How far the word is from the chosen one.
        func setOffset(_ offset: Int) {
            chosen.alpha = offset == 0 ? 1 : 0
            other.alpha = abs(offset) == 1 ? 1 : 0
        }
    }

    private var words: [Word] = []
    private let notice = UILabel()
    private var bar = Engine.Bar()
    private var look = Look(Settings.shared)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        Self.style(notice)
        addSubview(notice)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        notice.frame = bounds.insetBy(dx: 8, dy: 0)
        place()
    }

    func apply(_ look: Look) {
        self.look = look
        words.forEach { $0.apply(look) }
        notice.textColor = look.theme[.chosenWord]
        notice.font = look.wordFont.withSize(max(look.wordFont.pointSize, 13))
    }

    func show(_ bar: Engine.Bar, notice message: String?) {
        let isSameList = bar.items == self.bar.items && message == notice.text
        if isSameList && bar == self.bar { return }
        let isSameChoice = bar.selected == self.bar.selected
        self.bar = bar
        if isSameList && isSameChoice {
            UIView.animate(withDuration: 0.15, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveLinear],
                           animations: fade)
        } else if isSameList {
            // The words slide past the middle, and quick swipes carry on from where they are.
            UIView.performWithoutAnimation(tint)
            UIView.animate(withDuration: 0.3, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut],
                           animations: move)
        } else {
            UIView.transition(with: self, duration: 0.12, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                UIView.performWithoutAnimation { self.fill(message) }
            }
        }
    }

    private func fill(_ message: String?) {
        notice.text = message
        let items = message == nil ? bar.items : []
        while words.count < items.count {
            let word = Word(frame: CGRect(x: 0, y: 0, width: 100, height: Self.height))
            word.apply(look)
            addSubview(word)
            words.append(word)
        }
        while words.count > items.count { words.removeLast().removeFromSuperview() }
        for (word, item) in zip(words, items) { word.show(item) }
        place()
    }

    private func place() {
        tint()
        move()
    }

    /// The choices for the last word go out letter by letter as the next one is typed.
    private func fade() {
        let steps: [CGFloat] = [1, 0.95, 0.75, 0.45]
        for word in words { word.alpha = bar.age < steps.count ? steps[bar.age] : 0 }
    }

    private func tint() {
        fade()
        for (index, word) in words.enumerated() { word.setOffset(index - bar.selected) }
    }

    private func move() {
        let width = bounds.width / 3
        for (index, word) in words.enumerated() {
            let offset = index - bar.selected
            word.bounds = CGRect(x: 0, y: 0, width: max(width - 8, 0), height: bounds.height)
            word.center = CGPoint(x: bounds.midX + CGFloat(offset) * width, y: bounds.midY)
        }
    }

    private static func style(_ label: UILabel) {
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
    }
}
