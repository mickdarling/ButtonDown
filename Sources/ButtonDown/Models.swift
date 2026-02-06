import CoreGraphics

enum ScreenEdge: String, Codable, Sendable {
    case left, right, top, bottom
}

enum CursorState: Sendable, Equatable {
    case local
    case atEdge(since: ContinuousClock.Instant)
    case remote
}

enum SideButton: Int64, Sendable {
    case back = 3
    case forward = 4
}

enum ButtonAction: Sendable {
    case down
    case up
}

struct ButtonEvent: Sendable {
    let button: SideButton
    let action: ButtonAction

    var triggerName: String {
        let buttonName = button == .back ? "back" : "forward"
        let actionName = action == .down ? "down" : "up"
        return "sidebutton_\(buttonName)_\(actionName)"
    }
}
