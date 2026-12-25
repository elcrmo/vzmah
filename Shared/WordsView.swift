import UIKit
import RefleksyCore

/// The word choice over the top letter row: the current word in the middle, the
/// ones a swipe up or down leads to on its sides. Touches go through to the keys.
final class WordsView: UIView {
    static let height: CGFloat = 24

    private let labels = (0 ..< 3).map { _ in UILabel() }
    private let notice = UILabel()
    private var theme = Theme.all[0]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        for label in labels + [notice] {
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.7
            label.font = .systemFont(ofSize: 14, weight: .medium)
            addSubview(label)
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width / 3
        for (index, label) in labels.enumerated() {
            label.frame = CGRect(x: CGFloat(index) * width, y: 0, width: width, height: bounds.height).insetBy(dx: 4, dy: 0)
        }
        notice.frame = bounds.insetBy(dx: 8, dy: 0)
    }

    func apply(_ theme: Theme) {
        self.theme = theme
        for (index, label) in labels.enumerated() {
            label.textColor = theme.text.withAlphaComponent(index == 1 ? 1 : 0.45)
        }
        notice.textColor = theme.text
    }

    func show(_ bar: Engine.Bar, notice message: String?) {
        notice.text = message
        for (index, label) in labels.enumerated() {
            let item = bar.selected + index - 1
            label.text = message == nil && bar.items.indices.contains(item) ? bar.items[item] : nil
        }
    }
}
