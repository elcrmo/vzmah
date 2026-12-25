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

    /// Two fingers moving up or down together. Nil for anything else.
    public static func pairSwipe(_ first: (dx: Float, dy: Float), _ second: (dx: Float, dy: Float),
                                 threshold: Float = usualLength) -> Swipe? {
        guard abs(first.dy) > abs(first.dx), abs(second.dy) > abs(second.dx),
              min(abs(first.dy), abs(second.dy)) >= threshold, (first.dy > 0) == (second.dy > 0) else { return nil }
        return first.dy > 0 ? .down : .up
    }
}
