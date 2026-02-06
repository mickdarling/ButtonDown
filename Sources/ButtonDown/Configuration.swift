import Foundation

struct Configuration: Codable, Sendable {
    var targetHost: String
    var targetPort: Int = 12345
    var sharedSecret: String = ""
    var ucEdge: ScreenEdge = .right
    var edgeThreshold: Double = 2.0
    var movementTimeout: Double = 0.15
    var trustSelfSignedCert: Bool = true
    var verbose: Bool = false

    func validate() throws {
        guard !targetHost.isEmpty else {
            throw ConfigError.missing("targetHost is required")
        }
        guard (1...65535).contains(targetPort) else {
            throw ConfigError.invalid("targetPort must be 1–65535, got \(targetPort)")
        }
        guard edgeThreshold >= 0 else {
            throw ConfigError.invalid("edgeThreshold must be non-negative")
        }
        guard movementTimeout > 0 else {
            throw ConfigError.invalid("movementTimeout must be positive")
        }
    }
}

enum ConfigError: Error, CustomStringConvertible {
    case missing(String)
    case invalid(String)
    case fileNotFound(String)
    case parseError(String)

    var description: String {
        switch self {
        case .missing(let msg): return "Missing config: \(msg)"
        case .invalid(let msg): return "Invalid config: \(msg)"
        case .fileNotFound(let msg): return "Config file not found: \(msg)"
        case .parseError(let msg): return "Config parse error: \(msg)"
        }
    }
}

func loadConfiguration() throws -> Configuration {
    let args = CommandLine.arguments

    // Check for --help
    if args.contains("--help") || args.contains("-h") {
        printUsage()
        exit(0)
    }

    // Determine config file path
    var configPath: String?
    if let idx = args.firstIndex(of: "--config"), idx + 1 < args.count {
        configPath = args[idx + 1]
    } else {
        let defaultPath = NSString("~/.config/buttondown/config.json").expandingTildeInPath
        if FileManager.default.fileExists(atPath: defaultPath) {
            configPath = defaultPath
        }
    }

    // Load base config from file or create minimal default
    var config: Configuration
    if let path = configPath {
        guard FileManager.default.fileExists(atPath: path) else {
            throw ConfigError.fileNotFound(path)
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        do {
            config = try JSONDecoder().decode(Configuration.self, from: data)
        } catch {
            throw ConfigError.parseError("\(error)")
        }
    } else {
        config = Configuration(targetHost: "")
    }

    // Override with CLI args
    config = applyCliOverrides(config, args: args)

    try config.validate()
    return config
}

private func applyCliOverrides(_ config: Configuration, args: [String]) -> Configuration {
    var config = config

    func arg(named name: String) -> String? {
        guard let idx = args.firstIndex(of: "--\(name)"), idx + 1 < args.count else {
            return nil
        }
        return args[idx + 1]
    }

    if let v = arg(named: "target-host") { config.targetHost = v }
    if let v = arg(named: "target-port"), let n = Int(v) { config.targetPort = n }
    if let v = arg(named: "shared-secret") { config.sharedSecret = v }
    if let v = arg(named: "uc-edge"), let e = ScreenEdge(rawValue: v) { config.ucEdge = e }
    if let v = arg(named: "edge-threshold"), let n = Double(v) { config.edgeThreshold = n }
    if let v = arg(named: "movement-timeout"), let n = Double(v) { config.movementTimeout = n }
    if args.contains("--trust-self-signed") { config.trustSelfSignedCert = true }
    if args.contains("--no-trust-self-signed") { config.trustSelfSignedCert = false }
    if args.contains("--verbose") || args.contains("-v") { config.verbose = true }

    return config
}

private func printUsage() {
    let usage = """
    ButtonDown — Forward mouse side buttons to BetterTouchTool over HTTPS

    USAGE:
      ButtonDown [--config <path>] [options]

    OPTIONS:
      --config <path>          Path to JSON config file
      --target-host <host>     BTT target hostname or IP (required)
      --target-port <port>     BTT web server port (default: 12345)
      --shared-secret <str>    BTT shared secret
      --uc-edge <edge>         Edge where UC transitions: left|right|top|bottom (default: right)
      --edge-threshold <px>    Pixels from edge to trigger (default: 2)
      --movement-timeout <sec> Seconds at edge before remote state (default: 0.15)
      --trust-self-signed      Trust BTT's self-signed certificate (default)
      --no-trust-self-signed   Require valid TLS certificate
      --verbose, -v            Enable verbose logging
      --help, -h               Show this help

    CONFIG FILE:
      Default location: ~/.config/buttondown/config.json
      CLI args override config file values.
    """
    print(usage)
}
