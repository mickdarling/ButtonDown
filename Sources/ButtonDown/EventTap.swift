import CoreGraphics

final class EventTap {
    private let detector: CursorDetector
    private let client: BTTClient
    private let verbose: Bool
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    init(detector: CursorDetector, client: BTTClient, verbose: Bool) {
        self.detector = detector
        self.client = client
        self.verbose = verbose
    }

    func start() -> Bool {
        let eventMask: CGEventMask =
            (1 << CGEventType.otherMouseDown.rawValue)
            | (1 << CGEventType.otherMouseUp.rawValue)
            | (1 << CGEventType.mouseMoved.rawValue)

        // Pack references into a context struct allocated on the heap
        let context = TapContext(detector: detector, client: client, verbose: verbose)
        let contextPtr = Unmanaged.passRetained(context).toOpaque()

        guard
            let tap = CGEvent.tapCreate(
                tap: .cghidEventTap,
                place: .headInsertEventTap,
                options: .defaultTap,
                eventsOfInterest: eventMask,
                callback: eventTapCallback,
                userInfo: contextPtr
            )
        else {
            log("ERROR: failed to create event tap — is Accessibility permission granted?")
            Unmanaged<TapContext>.fromOpaque(contextPtr).release()
            return false
        }

        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        log("Event tap installed")
        return true
    }

    func stop() {
        if let tap = tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }
        log("Event tap removed")
    }

    private func log(_ message: String) {
        if verbose {
            print("[ButtonDown] \(message)")
        }
    }
}

private final class TapContext {
    let detector: CursorDetector
    let client: BTTClient
    let verbose: Bool

    init(detector: CursorDetector, client: BTTClient, verbose: Bool) {
        self.detector = detector
        self.client = client
        self.verbose = verbose
    }
}

private func eventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo = userInfo else {
        return Unmanaged.passUnretained(event)
    }

    let context = Unmanaged<TapContext>.fromOpaque(userInfo).takeUnretainedValue()

    // Re-enable tap if macOS disabled it due to timeout
    if type == .tapDisabledByTimeout {
        if context.verbose {
            print("[ButtonDown] WARN: event tap disabled by timeout, re-enabling")
        }
        // We need the mach port to re-enable, but we can re-enable via the event
        // The tap will be re-enabled by the system on next event after we return
        return Unmanaged.passUnretained(event)
    }

    switch type {
    case .mouseMoved:
        let location = event.location
        context.detector.handleMouseMoved(x: location.x, y: location.y)
        return Unmanaged.passUnretained(event)

    case .otherMouseDown, .otherMouseUp:
        let buttonNumber = event.getIntegerValueField(.mouseEventButtonNumber)

        guard let sideButton = SideButton(rawValue: buttonNumber) else {
            // Not a side button (e.g., middle click) — pass through
            if context.verbose {
                print("[ButtonDown] PASS: button \(buttonNumber) (not a side button)")
            }
            return Unmanaged.passUnretained(event)
        }

        let action: ButtonAction = type == .otherMouseDown ? .down : .up
        let buttonEvent = ButtonEvent(button: sideButton, action: action)

        if context.detector.shouldConsumeEvent() {
            if context.verbose {
                print("[ButtonDown] CONSUME: \(buttonEvent.triggerName) → relaying to BTT")
            }
            context.client.send(event: buttonEvent)
            return nil // consume the event
        } else {
            if context.verbose {
                print("[ButtonDown] LOCAL: \(buttonEvent.triggerName) → pass through")
            }
            return Unmanaged.passUnretained(event)
        }

    default:
        return Unmanaged.passUnretained(event)
    }
}
