import CoreGraphics
import Dispatch
import os

final class CursorDetector: @unchecked Sendable {
    private let edge: ScreenEdge
    private let threshold: Double
    private let timeout: Duration
    private let verbose: Bool

    private let lock = OSAllocatedUnfairLock(initialState: State())

    private struct State {
        var cursorState: CursorState = .local
        var timer: DispatchSourceTimer?
    }

    init(config: Configuration) {
        self.edge = config.ucEdge
        self.threshold = config.edgeThreshold
        self.timeout = .milliseconds(Int(config.movementTimeout * 1000))
        self.verbose = config.verbose
    }

    var currentState: CursorState {
        lock.withLock { $0.cursorState }
    }

    func shouldConsumeEvent() -> Bool {
        lock.withLock { $0.cursorState == .remote }
    }

    func handleMouseMoved(x: Double, y: Double) {
        let atEdge = isAtEdge(x: x, y: y)

        lock.withLock { state in
            switch state.cursorState {
            case .local:
                if atEdge {
                    let now = ContinuousClock.now
                    state.cursorState = .atEdge(since: now)
                    log("STATE: local → atEdge")
                    startTimer(state: &state)
                }

            case .atEdge:
                if !atEdge {
                    state.cursorState = .local
                    log("STATE: atEdge → local")
                    cancelTimer(state: &state)
                }

            case .remote:
                if !atEdge {
                    state.cursorState = .local
                    log("STATE: remote → local")
                    cancelTimer(state: &state)
                }
            }
        }
    }

    private func isAtEdge(x: Double, y: Double) -> Bool {
        let bounds = computeScreenBounds()

        switch edge {
        case .right:
            return x >= bounds.maxX - threshold
        case .left:
            return x <= bounds.minX + threshold
        case .top:
            return y <= bounds.minY + threshold
        case .bottom:
            return y >= bounds.maxY - threshold
        }
    }

    private func computeScreenBounds() -> CGRect {
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var displayCount: UInt32 = 0
        CGGetActiveDisplayList(16, &displayIDs, &displayCount)

        var union = CGRect.zero
        for i in 0..<Int(displayCount) {
            let rect = CGDisplayBounds(displayIDs[i])
            union = union.isEmpty ? rect : union.union(rect)
        }
        return union
    }

    private func startTimer(state: inout State) {
        cancelTimer(state: &state)

        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInteractive))
        let timeoutNS = Int(timeout.components.seconds) * 1_000_000_000
            + Int(timeout.components.attoseconds / 1_000_000_000)
        timer.schedule(deadline: .now() + .nanoseconds(timeoutNS))
        timer.setEventHandler { [weak self] in
            self?.timerFired()
        }
        timer.resume()
        state.timer = timer
    }

    private func cancelTimer(state: inout State) {
        state.timer?.cancel()
        state.timer = nil
    }

    private func timerFired() {
        lock.withLock { state in
            if case .atEdge = state.cursorState {
                state.cursorState = .remote
                log("STATE: atEdge → remote (timeout elapsed)")
            }
        }
    }

    private func log(_ message: String) {
        if verbose {
            print("[ButtonDown] \(message)")
        }
    }
}
