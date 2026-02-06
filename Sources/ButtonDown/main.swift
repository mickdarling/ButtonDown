import ApplicationServices
import CoreGraphics
import Darwin
import Foundation

// MARK: - Load configuration

let config: Configuration
do {
    config = try loadConfiguration()
} catch {
    fputs("Error: \(error)\n", stderr)
    exit(1)
}

// MARK: - Check Accessibility permission

let promptKey = "AXTrustedCheckOptionPrompt" as CFString
let options = [promptKey: kCFBooleanTrue!] as CFDictionary
if !AXIsProcessTrustedWithOptions(options) {
    print("[ButtonDown] Accessibility permission required.")
    print("[ButtonDown] Please grant access in System Settings → Privacy & Security → Accessibility")
    print("[ButtonDown] Then restart ButtonDown.")
    exit(1)
}

// MARK: - Startup banner

print("[ButtonDown] Starting up")
print("[ButtonDown]   Target: https://\(config.targetHost):\(config.targetPort)")
print("[ButtonDown]   UC edge: \(config.ucEdge.rawValue)")
print("[ButtonDown]   Edge threshold: \(config.edgeThreshold)px")
print("[ButtonDown]   Movement timeout: \(config.movementTimeout)s")
print("[ButtonDown]   Trust self-signed: \(config.trustSelfSignedCert)")
print("[ButtonDown]   Verbose: \(config.verbose)")

// MARK: - Wire up components

let client = BTTClient(config: config)
let detector = CursorDetector(config: config)
let eventTap = EventTap(detector: detector, client: client, verbose: config.verbose)

guard eventTap.start() else {
    fputs("Error: failed to start event tap\n", stderr)
    exit(1)
}

// MARK: - Signal handling for graceful shutdown

let sigintSource = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
let sigtermSource = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)

signal(SIGINT, SIG_IGN)
signal(SIGTERM, SIG_IGN)

sigintSource.setEventHandler {
    print("\n[ButtonDown] Shutting down (SIGINT)")
    eventTap.stop()
    exit(0)
}
sigtermSource.setEventHandler {
    print("\n[ButtonDown] Shutting down (SIGTERM)")
    eventTap.stop()
    exit(0)
}

sigintSource.resume()
sigtermSource.resume()

print("[ButtonDown] Ready — listening for side button events")

// MARK: - Run forever

CFRunLoopRun()
