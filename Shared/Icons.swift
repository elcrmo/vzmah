import UIKit

/// The pictures on the keys and on the panel.
enum Icon: String {
    case shift, shiftOn, caps, backspace, enter, globe, emoji, copy, cut, paste, cursorStart, cursorEnd, hide, settings, plus

    /// The name in Apple's own set.
    fileprivate var symbol: String {
        switch self {
        case .shift: return "shift"
        case .shiftOn: return "shift.fill"
        case .caps: return "capslock.fill"
        case .backspace: return "delete.left"
        case .enter: return "return"
        case .globe: return "globe"
        case .emoji: return "face.smiling"
        case .copy: return "doc.on.doc"
        case .cut: return "scissors"
        case .paste: return "doc.on.clipboard"
        case .cursorStart: return "arrow.left.to.line"
        case .cursorEnd: return "arrow.right.to.line"
        case .hide: return "keyboard.chevron.compact.down"
        case .settings: return "gearshape"
        case .plus: return "plus"
        }
    }
}

/// Icon packs. All but Apple's come from Icons.xcassets, see scripts/build_icons.py.
enum IconSet: String, CaseIterable {
    case system, thin, filled, round, material, fluent

    var title: String {
        switch self {
        case .system: return "Системные"
        case .thin: return "Тонкие"
        case .filled: return "Залитые"
        case .round: return "Круглые"
        case .material: return "Material"
        case .fluent: return "Fluent"
        }
    }

    /// The filled shift looks the same on and off, so its brightness tells which it is.
    func opacity(_ icon: Icon) -> CGFloat { self == .filled && icon == .shift ? 0.5 : 1 }

    func image(_ icon: Icon, size: CGFloat) -> UIImage? {
        if self == .system {
            return UIImage(systemName: icon.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .medium))
        }
        let name = "\(rawValue)-\(icon.rawValue)", key = "\(name)-\(size)" as NSString
        if let ready = Self.ready.object(forKey: key) { return ready }
        guard let image = UIImage(named: name) else { return nil }
        let box = CGSize(width: size * 1.3, height: size * 1.3)
        let resized = UIGraphicsImageRenderer(size: box).image { _ in image.draw(in: CGRect(origin: .zero, size: box)) }
            .withRenderingMode(.alwaysTemplate)
        Self.ready.setObject(resized, forKey: key)
        return resized
    }

    private static let ready = NSCache<NSString, UIImage>()
}
