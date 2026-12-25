import UIKit
import RefleksyCore

/// The word choice over the top letter row: the current word in the middle, the
/// ones a swipe up or down leads to on its sides. Touches go through to the keys.
final class WordsView: UIView {
    static let height: CGFloat = 24

    private var labels: [UILabel] = []
    private let notice = UILabel()
    private var bar = Engine.Bar()
    private var theme = Theme.all[0]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = true
        style(notice)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        notice.frame = bounds.insetBy(dx: 8, dy: 0)
        place()
    }

    func apply(_ theme: Theme) {
        self.theme = theme
        for label in labels + [notice] { label.textColor = theme.text }
    }

    func show(_ bar: Engine.Bar, notice message: String?) {
        let isSameList = bar.items == self.bar.items && message == notice.text
        if isSameList && bar.selected == self.bar.selected { return }
        self.bar = bar
        if isSameList {
            // The words slide past the middle, and quick swipes carry on from where they are.
            UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction], animations: place)
        } else {
            UIView.transition(with: self, duration: 0.12, options: [.transitionCrossDissolve, .allowUserInteraction]) {
                UIView.performWithoutAnimation { self.fill(message) }
            }
        }
    }

    private func fill(_ message: String?) {
        notice.text = message
        let items = message == nil ? bar.items : []
        while labels.count < items.count {
            let label = UILabel()
            style(label)
            labels.append(label)
        }
        while labels.count > items.count { labels.removeLast().removeFromSuperview() }
        for (label, item) in zip(labels, items) { label.text = item }
        place()
    }

    private func place() {
        let width = bounds.width / 3
        for (index, label) in labels.enumerated() {
            let offset = index - bar.selected
            label.bounds = CGRect(x: 0, y: 0, width: max(width - 8, 0), height: bounds.height)
            label.center = CGPoint(x: bounds.midX + CGFloat(offset) * width, y: bounds.midY)
            label.alpha = offset == 0 ? 1 : abs(offset) == 1 ? 0.45 : 0
        }
    }

    private func style(_ label: UILabel) {
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.7
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = theme.text
        addSubview(label)
    }
}
