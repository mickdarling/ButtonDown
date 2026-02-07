# ButtonDown

Forward mouse side buttons to BetterTouchTool over HTTPS — works around Apple Universal Control dropping side button events between Macs.

## The Problem

Apple's Universal Control forwards standard mouse events (left/right click, scroll) between Macs, but silently drops side buttons (forward/back) because UC's event protocol is trackpad-centric. If you use a mouse like the Logitech MX Master 3S with BetterTouchTool-mapped side buttons, those buttons stop working when your cursor is on the remote Mac.

## How It Works

```
Source Mac (mouse connected)          Target Mac (via Universal Control)
┌─────────────────────────┐           ┌─────────────────────────┐
│  ButtonDown utility     │           │  BetterTouchTool        │
│  ┌───────────────────┐  │  HTTPS    │  ┌───────────────────┐  │
│  │ CGEventTap        │──┼──────────►│  │ Web Server        │  │
│  │ (captures btn 4/5)│  │  GET      │  │ (named triggers)  │  │
│  └───────┬───────────┘  │           │  └───────────────────┘  │
│  ┌───────▼───────────┐  │           └─────────────────────────┘
│  │ CursorDetector    │  │
│  │ (local vs remote?)│  │
│  └───────────────────┘  │
└─────────────────────────┘
```

ButtonDown runs on the **source Mac only** (the one with the mouse connected). It:

1. Installs a low-level event tap to intercept side button events
2. Tracks cursor position to detect when it has crossed to the remote Mac via Universal Control
3. When the cursor is remote: consumes the side button event and fires an HTTPS request to BetterTouchTool's web server on the target Mac
4. When the cursor is local: passes side button events through untouched

The target Mac needs **zero additional software** — just BetterTouchTool with its built-in web server enabled.

## Requirements

- macOS 13+ (Ventura or later)
- Swift 6.0+ toolchain
- Accessibility permission (prompted on first run)
- BetterTouchTool on the target Mac with its web server enabled

## Building

```bash
swift build -c release
```

The binary will be at `.build/release/ButtonDown`.

## Setup

### Target Mac (BetterTouchTool)

1. Open BetterTouchTool → Settings → Web Server
2. Enable the web server and note the port (default: 12345)
3. Set a shared secret if desired
4. Create named triggers for the side button events:
   - `sidebutton_back_down`
   - `sidebutton_back_up`
   - `sidebutton_forward_down`
   - `sidebutton_forward_up`
5. Assign actions to each trigger (e.g., browser back/forward, Mission Control, etc.)

### Source Mac (ButtonDown)

Create a config file at `~/.config/buttondown/config.json`:

```json
{
    "targetHost": "192.168.1.100",
    "targetPort": 12345,
    "sharedSecret": "your-btt-shared-secret",
    "ucEdge": "right",
    "edgeThreshold": 2,
    "movementTimeout": 0.15,
    "trustSelfSignedCert": true,
    "verbose": false
}
```

Or pass options via CLI:

```bash
ButtonDown --target-host 192.168.1.100 --shared-secret mysecret --verbose
```

## Usage

```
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
```

## Configuration

| Field | Default | Description |
|-------|---------|-------------|
| `targetHost` | *(required)* | Hostname or IP of the target Mac running BTT |
| `targetPort` | `12345` | BTT web server port |
| `sharedSecret` | `""` | BTT shared secret for authentication |
| `ucEdge` | `"right"` | Screen edge where Universal Control transitions (`left`, `right`, `top`, `bottom`) |
| `edgeThreshold` | `2` | Pixels from edge to begin detecting transition |
| `movementTimeout` | `0.15` | Seconds cursor must stay at edge before entering remote state |
| `trustSelfSignedCert` | `true` | Trust BTT's self-signed TLS certificate |
| `verbose` | `false` | Enable detailed logging |

CLI arguments override config file values. The default config file location is `~/.config/buttondown/config.json`.

## How Cursor Detection Works

ButtonDown uses a simple state machine to determine whether the cursor is on the local or remote Mac:

1. **local** — cursor is away from the configured UC edge; side buttons pass through normally
2. **atEdge** — cursor is within `edgeThreshold` pixels of the edge; a timer starts
3. **remote** — cursor stayed at the edge for `movementTimeout` seconds; side buttons are consumed and relayed to BTT

Moving the cursor away from the edge resets the state to **local**.

## License

This project is licensed under the GNU Affero General Public License v3.0 — see [LICENSE](LICENSE) for details.
