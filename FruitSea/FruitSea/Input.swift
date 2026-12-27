import Foundation

/// Shared input state written by the view controller, read by the game per frame.
final class InputState {
    var stickX: Float = 0   // -1...1, screen right
    var stickY: Float = 0   // -1...1, screen down (up on stick = -1)
    var jumpQueued = false
    var attackQueued = false
    var cameraDX: Float = 0
    var cameraDY: Float = 0
}
