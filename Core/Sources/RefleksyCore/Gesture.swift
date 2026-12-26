import Foundation

public enum Swipe: Equatable { case left, right, up, down }

public enum GestureClassifier {
    /// About one key: a finger that slips while typing goes less far.
    public static let usualLength: Float = 36

    /// Nil means the touch was a tap. Distances are in points.
    public static func swipe(dx: Float, dy: Float, threshold: Float = usualLength) -> Swipe? {
        guard max(abs(dx), abs(dy)) >= threshold else { return nil }
        if abs(dx) >= abs(dy) { return dx > 0 ? .right : .left }
        return dy > 0 ? .down : .up
    }

    /// Two fingers going sideways apart (true) or towards each other (false). `left` began further left.
    public static func spread(left: (dx: Float, dy: Float), right: (dx: Float, dy: Float),
                              threshold: Float = usualLength) -> Bool? {
        let a = swipe(dx: left.dx, dy: left.dy, threshold: threshold)
        let b = swipe(dx: right.dx, dy: right.dy, threshold: threshold)
        if a == .left, b == .right { return true }
        if a == .right, b == .left { return false }
        return nil
    }

    /// Two fingers moving the same way together. Nil for anything else.
    public static func pairSwipe(_ first: (dx: Float, dy: Float), _ second: (dx: Float, dy: Float),
                                 threshold: Float = usualLength) -> Swipe? {
        guard let one = swipe(dx: first.dx, dy: first.dy, threshold: threshold),
              one == swipe(dx: second.dx, dy: second.dy, threshold: threshold) else { return nil }
        return one
    }
}
