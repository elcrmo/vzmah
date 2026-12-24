import Foundation

public enum Swipe: Equatable { case left, right, up, down }

public enum GestureClassifier {
    /// Nil means the touch was a tap. Distances are in points.
    public static func swipe(dx: Float, dy: Float, threshold: Float = 28) -> Swipe? {
        guard max(abs(dx), abs(dy)) >= threshold else { return nil }
        if abs(dx) >= abs(dy) { return dx > 0 ? .right : .left }
        return dy > 0 ? .down : .up
    }
}
