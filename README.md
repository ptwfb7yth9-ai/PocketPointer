# PocketPointer

**Turn your iPhone or iPad into a low-latency wireless and USB-C trackpad, virtual Mac keyboard, and media controller over local Wi-Fi or direct USB — with zero cloud services, no internet required, and zero third-party dependencies.**

Built natively with Swift 6, SwiftUI, UIKit multi-touch, Network.framework (WebSocket + Bonjour), CryptoKit, Security (Keychain), and CoreGraphics/Quartz (`CGEvent`).

---

## Screenshots

<table>
  <tr>
    <td align="center" valign="middle" width="35%">
      <img src="docs/images/iphone-trackpad-usb.png" alt="PocketPointer iPhone trackpad interface connected via USB with expanded Media and Mac Controls" width="220">
    </td>
    <td align="center" valign="middle" width="65%">
      <img src="docs/images/ipad-trackpad-wifi.png" alt="PocketPointer iPad landscape trackpad interface connected over local Wi-Fi" width="540">
    </td>
  </tr>
  <tr>
    <td align="center">
      <strong>iPhone (USB-C)</strong><br>
      <sub>Main trackpad view with low-latency USB connection and expanded Media &amp; Mac Controls.</sub>
    </td>
    <td align="center">
      <strong>iPad (Wi-Fi)</strong><br>
      <sub>Full-screen landscape trackpad interface connected over local Wi-Fi.</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="docs/images/macos-companion.png" alt="PocketPointer Mac menu bar companion popover showing server and Accessibility status" width="341"><br>
  <strong>macOS Menu Bar Companion</strong><br>
  <sub>Lightweight menu bar app showing connection status, Accessibility permission, and server controls.</sub>
</p>

---

## Architecture

PocketPointer is a single Xcode project (`PocketPointer.xcodeproj`, generated cleanly from `project.yml`) containing two independent native application targets (universal iPhone & iPad client + macOS menu bar companion) plus shared protocol/crypto code and automated test suites:

```
PocketPointer/
├── LICENSE                          # PolyForm Noncommercial License 1.0.0
├── project.yml                      # XcodeGen project specification
├── PocketPointer.xcodeproj          # Ready-to-open Xcode project
├── Config/
│   └── Signing.xcconfig             # Shared default signing config (includes optional LocalSigning.xcconfig)
├── LocalSigning.xcconfig.example    # Template for local Team ID & bundle identifiers
├── Shared/
│   ├── Models/
│   │   ├── KeyCode.swift            # macOS Carbon HIToolbox virtual key codes & ModifierFlags
│   │   └── InputModels.swift        # Mouse, scroll, media, system actions, connection & pairing models
│   ├── Protocol/
│   │   ├── ProtocolConstants.swift  # Protocol v1 constants, Bonjour service type, limits
│   │   ├── WireMessage.swift        # Versioned Codable WebSocket envelope & payloads
│   │   ├── MessageValidator.swift   # Strict frame size, version, delta, and key-code validation
│   │   └── LengthPrefixedFrameCodec.swift # Framing codec for direct USB-C loopback streams
│   └── Utilities/
│       ├── PairingCrypto.swift      # Curve25519 ECDH + HKDF + HMAC-SHA256 pairing & auth
│       ├── CredentialStore.swift    # Apple Keychain storage + in-memory store for tests
│       └── WebSocketTransport.swift # NWParameters (TCP_NODELAY + WebSocket) & Bonjour TXT helpers
├── iOS/
│   ├── App/                         # iOS/iPadOS entry point, Info.plist (Local Network + Bonjour), Assets
│   ├── Gestures/
│   │   ├── EdgeScrollEngine.swift       # Pure single-finger vertical scroll strip state machine
│   │   ├── TrackpadGestureEngine.swift  # Pure multi-touch state machine & acceleration curves
│   │   └── TrackpadSurfaceView.swift    # UIKit multi-touch UITouch surface with subtle ripples
│   ├── Networking/
│   │   ├── MacDiscoveryBrowser.swift    # NWBrowser (_pocketpointer._tcp)
│   │   ├── PocketPointerClient.swift    # WebSocket & USB-C client, pairing, heartbeat/RTT
│   │   ├── USBLocalServer.swift         # Loopback-only (127.0.0.1) listener for direct USB-C tunnel
│   │   ├── MouseDeltaCoalescer.swift    # High-frequency delta coalescing for 120Hz ProMotion
│   │   └── ReconnectionPolicy.swift     # Exponential backoff & connection state transitions
│   ├── Settings/
│   │   └── AppSettings.swift            # Local UserDefaults persistence
│   ├── Utilities/
│   │   └── HapticsManager.swift         # UIKit haptic feedback generators
│   ├── ViewModels/
│   │   ├── PocketPointerViewModel.swift
│   │   └── KeyboardController.swift     # Momentary/locked modifiers & shortcut dispatch
│   └── Views/
│       ├── MainTrackpadView.swift       # Adaptive Portrait & Landscape layouts for iPhone & iPad
│       ├── Connection/                  # Status header, Bonjour Mac picker, 6-digit pairing sheet
│       ├── Trackpad/                    # Holdable Left/Middle/Right buttons, one-finger scroll bar & keyboard toggle
│       ├── Keyboard/                    # Adaptive virtual Mac keyboard (KeyboardLayoutDefinition + VirtualKeyboardView) & Text Entry mode
│       ├── Controls/                    # Collapsible Media, Brightness & macOS workspace strip
│       └── Settings/                    # Dedicated Trackpad, Gestures, Keyboard, Connection & Theme settings
├── macOS/
│   ├── App/                         # Menu-bar-only app (LSUIElement = true) & entitlements
│   ├── Input/
│   │   ├── InputControlling.swift       # Protocol + SimulatedInputController for automated tests
│   │   ├── MacQuartzInputController.swift # Quartz CGEvent mouse, scroll, keyboard, Unicode & HID media
│   │   └── InputCommandRouter.swift     # Permission-checked command dispatcher + stuck-key release
│   ├── Networking/
│   │   ├── ActiveControllerCoordinator.swift # Single-active-controller arbitration & explicit takeover
│   │   ├── ClientSessionHandler.swift   # Per-client auth/pairing state machine & rate limiting
│   │   ├── PocketPointerServer.swift    # NWListener WebSocket server + Bonjour advertiser + watchdog
│   │   └── USBMuxBridge.swift           # Automatic macOS usbmuxd bridge for direct USB-C connections
│   ├── Permissions/
│   │   └── AccessibilityPermissionManager.swift # AXIsProcessTrusted detection & System Settings launcher
│   └── MenuBar/                     # MenuBarExtra popover, Settings window, and Pairing Code window
└── Tests/
    ├── Shared/                      # Protocol serialization, validation & Curve25519/HMAC crypto tests
    ├── macOS/                       # Input controller, stuck-key release, session auth & live WebSocket tests
    └── iOS/                         # Gesture engine, keyboard modifiers, settings & coalescer tests
```

---

## Key Features

### Trackpad & Gestures (iOS & iPadOS)
- **One-finger drag**: Smooth relative cursor motion with delta coalescing and configurable acceleration (`Linear`, `Natural`, `Precision`).
- **One-finger tap**: Left click (configurable tap-to-click).
- **Two-finger tap**: Right click.
- **Two-finger drag**: Smooth continuous vertical & horizontal scrolling (Natural or Classic direction) with accidental-click prevention when lifting fingers unevenly.
- **One-finger vertical scroll bar**: Optional toggleable edge scroll strip (quick-toggle button in the bottom bar + Left/Right placement and dedicated sensitivity slider in Settings) for effortless one-handed scrolling that follows your finger speed, respects Natural/Classic scrolling, and automatically hides while the virtual keyboard is open.
- **Two-finger pinch**: Configurable zoom in/out (`⌘+` / `⌘-`).
- **Two-finger double tap**: Configurable smart action (default: Reset Zoom `⌘0`).
- **Three-finger swipes**: Up (`Mission Control`), Down (`App Exposé`), Left/Right (`Navigate Back/Forward` or `Switch Spaces`) — all remappable in Settings.
- **Physical mouse buttons**: Left, Right, and optional Middle click buttons supporting press-and-hold while dragging with another finger.

### Virtual Keyboard & Text Entry
- **Custom Virtual Keyboard**: Direct macOS virtual key events (`keyDown`/`keyUp`) with an adaptive layout (including a full-width keyboard on iPad), supporting **QWERTY (US)**, **Italiano (IT)** (including `è`/`é`, `ò`/`ç`, `à`/`°`, `ù`/`§`, `ì`/`^`, Italian shifted numbers, and `@`, `#`, `[`, `]`, `{`, `}`, `<`, `>`), **AZERTY (FR)**, and **QWERTZ (DE)** layouts, number row, symbol layer, F1–F12 strip, navigation keys, arrow cluster, key repeat for Delete/Arrows, and quick shortcut pills (`⌘Space`, `⌘Tab`, `⌘C`, `⌘V`, `⌃C`, `⌥⌘Esc`, etc.).
- **Modifier keys (`⌃`, `⌥`, `⌘`, `⇧`)**: Tap once for momentary one-shot activation; double-tap or long-press to lock persistently across multiple keypresses (or switch to Always Toggle Lock in Settings).
- **Text Entry Mode**: Clearly separated panel for typing, swiping, or dictating full sentences and Unicode/emoji, sent as committed Unicode text directly to the Mac and immediately cleared without storage.

### Collapsible Media & Mac Control Strip
- Volume Up / Down / Mute, Previous / Play-Pause / Next Track, Brightness Up / Down, Mission Control, App Switcher (`⌘Tab`), Show Desktop (`F11`), and Spotlight (`⌘Space`).

### Security & Privacy
- **100% local Wi-Fi + automatic USB-C tunnel**: Discovers your Mac over Bonjour (`_pocketpointer._tcp`) with optional manual IP:Port fallback, **and** automatically tunnels directly over a USB-C cable via macOS `usbmuxd` (`127.0.0.1:47891` loopback-only on iOS/iPadOS) whenever plugged in — working even with poor Wi-Fi or Airplane Mode. Unplugging the USB cable seamlessly fails back over to Wi-Fi.
- **Single active controller arbitration**: When multiple paired devices (e.g., an iPhone and an iPad) are nearby, only one controls the Mac at a time; switching requires an explicit user Take Control action so background auto-reconnects never steal control.
- **No unauthenticated input**: Every input message is strictly rejected until pairing or HMAC challenge-response authentication succeeds.
- **Curve25519 ECDH + 6-digit Pairing Code**: Ephemeral ECDH key agreement binds the 6-digit pairing code shown on the Mac screen to a 32-byte shared secret stored in the **iOS/iPadOS and macOS Keychain** (`Security.framework`). Subsequent reconnects authenticate via nonce-based **HMAC-SHA256**.
- **Stuck-key protection**: Disconnecting, timing out, stopping the server, or quitting immediately releases all tracked keys, modifiers, and mouse buttons on macOS.
- **Zero analytics, zero telemetry, zero cloud services**.

---

## Requirements

- **Mac**: Apple Silicon or Intel Mac running macOS 15.0 or newer (built and verified with Xcode 27.2 / macOS 27.2 SDK).
- **iPhone or iPad**: iPhone or iPad running iOS 18.0 / iPadOS 18.0 or newer (supports Portrait and Landscape layouts on both form factors).
- **Network / Connection**: Both devices connected to the same local Wi-Fi network, or connected directly via a USB-C cable.
- **Apple Account**: A **free Apple Account (Personal Team)** is sufficient — **no paid Apple Developer Program membership is required**.

---

## Installation & Signing Guide (Free Personal Team — No App Store Required)

### 1. Configure Local Signing (`LocalSigning.xcconfig`)
Personal signing credentials and bundle identifiers are kept out of Git using a gitignored `LocalSigning.xcconfig` file (automatically included by `Config/Signing.xcconfig`):

1. Copy the template file in the repository root **before** opening Xcode:
   ```bash
   cp LocalSigning.xcconfig.example LocalSigning.xcconfig
   ```
2. Open `LocalSigning.xcconfig` and fill in your **Apple Developer Team ID** (a free Personal Team works) and globally unique bundle identifiers (for example `com.<yourname>.pocketpointer.ios` and `com.<yourname>.pocketpointer.mac`).
3. **Xcode-only alternative (without creating `LocalSigning.xcconfig`)**: You can skip steps 1–2 and configure signing directly in Xcode under **Signing & Capabilities** for both **PocketPointeriOS** and **PocketPointerMac** — check **Automatically manage signing**, select your **Personal Team** under **Team**, **and change both placeholder Bundle Identifiers (`com.example.pocketpointer.ios` and `com.example.pocketpointer.mac`) to globally unique identifiers** (Apple's provisioning server will reject the default `com.example.*` identifiers on physical iOS/iPadOS devices).

### 2. Open the Project in Xcode
1. Open `PocketPointer.xcodeproj` in Xcode.
   - *(Optional)* If you modify `project.yml`, regenerate the project with `xcodegen generate`.
2. In Xcode, open **Xcode → Settings → Accounts** (`⌘,`) and sign in with your free Apple Account if you haven't already.
3. Under **Signing & Capabilities** for both **PocketPointeriOS** and **PocketPointerMac**, confirm your Team and unique Bundle Identifier are resolved and that **App Sandbox** is **not** added to `PocketPointerMac` (required for `CGEvent` system input synthesis).

### 3. Install & Run PocketPointer Mac
1. In Xcode's scheme selector, choose **PocketPointerMac** and destination **My Mac**.
2. Press **Run** (`⌘R`).
3. PocketPointer Mac launches directly into the macOS menu bar (look for the cursor icon in the top-right menu bar).
4. *(Optional permanent install)* To keep PocketPointer Mac installed without running Xcode:
   - Choose **Product → Archive** or build **Release**, right-click `PocketPointerMac.app` in Products, and copy it to `/Applications/PocketPointer Mac.app`.
   - Once in `/Applications`, you can also enable **Launch at Login** in PocketPointer Mac → Settings.

### 4. Enable macOS Accessibility Permission
macOS blocks synthetic mouse and keyboard events until you explicitly authorize PocketPointer Mac:
1. Click the **PocketPointer** icon in the macOS menu bar.
2. Click **Open System Settings** (or open **System Settings → Privacy & Security → Accessibility** manually).
3. Click the lock or authenticate with Touch ID if prompted.
4. Enable the toggle next to **PocketPointer Mac** (if it isn't listed yet, click **+** and select `PocketPointerMac.app`).
5. **Important for Xcode builds**: Whenever you rebuild `PocketPointerMac` in Xcode, its code signature changes slightly. If macOS stops forwarding cursor/keyboard events after a rebuild, toggle **PocketPointer Mac** **off and back on** in Privacy & Security → Accessibility (or remove with `−` and re-add).

### 5. Install & Run PocketPointer on Your iPhone or iPad
1. Connect your iPhone or iPad to your Mac via USB (or pair it for wireless debugging in **Window → Devices and Simulators**).
2. On your iPhone or iPad, enable **Developer Mode** if prompted (**Settings → Privacy & Security → Developer Mode**).
3. In Xcode, select scheme **PocketPointeriOS** and choose your physical iPhone or iPad as the run destination.
4. Press **Run** (`⌘R`).
5. The first time you install an app signed with a free Personal Team, iOS/iPadOS will show *"Untrusted Developer"*:
   - On your device, go to **Settings → General → VPN & Device Management**.
   - Tap your Apple Account under **Developer App** and tap **Trust**.
6. Launch **PocketPointer** on your iPhone or iPad and allow **Local Network** access when prompted so Bonjour can discover your Mac.

### 6. First-Time Pairing
1. Ensure both devices are on the same Wi-Fi network (or connected via USB-C) and **PocketPointer Mac** is running in your menu bar.
2. On your iPhone or iPad, tap **Choose Mac** (or the header bar) and select your Mac from **Available Macs**.
3. Your Mac will display a **6-digit pairing code** in a pairing window and menu bar popover.
4. Enter that 6-digit code on your iPhone or iPad to complete encrypted Curve25519 pairing.
5. Future sessions will reconnect and authenticate automatically via Keychain-stored credentials!

---

## Running Automated Tests

All shared protocol, cryptography, macOS input controller, server session, live localhost WebSocket integration, iOS/iPadOS trackpad gesture engine, virtual keyboard modifier, and settings tests can be run from Xcode (`⌘U`) or the command line:

```bash
# macOS unit + live WebSocket integration tests
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project PocketPointer.xcodeproj \
  -scheme PocketPointerMac \
  -configuration Debug \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  test

# iOS Simulator unit tests
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild \
  -project PocketPointer.xcodeproj \
  -scheme PocketPointeriOS \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' \
  CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO \
  test
```

---

## Known Limitations & Platform Constraints

1. **Free Personal Team 7-Day Provisioning Limit**: Apps sideloaded onto an iPhone or iPad using a free Apple Account expire after 7 days. Simply reconnect your device to Xcode and press `⌘R` to renew for another 7 days (paired credentials in Keychain persist across reinstalls).
2. **macOS App Sandbox Must Remain Disabled**: Apple's macOS App Sandbox blocks `CGEvent.post(tap: .cghidEventTap)` from injecting global cursor and keyboard events into other applications. PocketPointer Mac is therefore configured without App Sandbox for direct personal installation rather than Mac App Store distribution.
3. **Brightness Controls on External Displays**: Volume and media playback keys work system-wide on macOS via standard HID `NX_KEYTYPE_*` system-defined events. Brightness Up/Down events control built-in MacBook Pro displays natively; third-party external monitors connected via HDMI/DisplayPort typically ignore macOS HID brightness events unless controlled via hardware DDC/CI.
4. **System Shortcut Mappings**: Mission Control (`⌃↑`), App Exposé (`⌃↓`), Spaces (`⌃←`/`⌃→`), Show Desktop (`F11`), and Spotlight (`⌘Space`) rely on macOS's default Keyboard Shortcuts in **System Settings → Keyboard → Keyboard Shortcuts**. If you customized or disabled those shortcuts in macOS, update them in macOS settings or remap the gesture in PocketPointer Settings.
5. **macOS Login Window / Secure Input Fields**: For security, macOS prevents Accessibility-based synthetic events from interacting with the FileVault login screen and certain password/Secure Input dialogs (e.g., `sudo` prompts or macOS authentication sheets).
6. **iOS / iPadOS Background Suspension**: iOS and iPadOS suspend local WebSocket connections shortly after locking the screen or switching away from the app. PocketPointer releases any held buttons/modifiers when backgrounded and automatically reconnects when returned to the foreground.
7. **Guest / Corporate Wi-Fi Isolation**: Some public or enterprise Wi-Fi routers block mDNS/Bonjour multicast or client-to-client traffic (AP isolation). In those environments, either plug in your iPhone or iPad via **USB-C** (automatic direct tunnel via `usbmuxd`, zero Wi-Fi required) or use the **Manual Local Connection** (Mac IP + Port shown in the Mac menu bar) inside the Connect sheet.
8. **USB Tunnel (`usbmuxd`) Note**: Direct USB-C connectivity uses macOS's local `/var/run/usbmuxd` daemon (the same local Unix socket Xcode uses) bridging to a loopback-only (`127.0.0.1:47891`) listener on iOS/iPadOS. Because `usbmuxd` is an undocumented macOS system socket, it is suited for personal/direct installs outside the Mac App Store; the Wi-Fi Bonjour/WebSocket path uses 100% public Apple APIs and operates completely independently.

---

## License

PocketPointer is a **source-available** project (not an OSI-approved open-source project) distributed under the **[PolyForm Noncommercial License 1.0.0](LICENSE)** (<https://polyformproject.org/licenses/noncommercial/1.0.0>).

- **Permitted uses:** Personal study, experimentation, hobby projects and other noncommercial purposes are permitted. Use by educational institutions, public research organisations and the other organisations listed in the licence is also permitted under its terms.
- **Commercial use**: Commercial use is not permitted under this license and requires separate permission from the copyright holder.
- **Commercial licensing enquiries:** Commercial licensing enquiries are welcome — please contact the repository owner privately through GitHub.
- **Required Notice**:

  Required Notice: Copyright (c) 2026 Leonardo Garzelli

- **Third-party components & platform assets**: PocketPointer relies on Apple system frameworks, SF Symbols, and Apple developer tools rather than external third-party packages. All Apple frameworks, symbols, trademarks, and any third-party materials or assets remain the property of their respective owners and are governed by their own applicable licenses and terms.
