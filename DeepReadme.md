<p align="center"><img src="res/logo.svg" alt="Vinh Desk" width="96"></p>

# Vinh Desk: setup guide

Vinh Desk is a personal fork of [RustDesk](https://github.com/rustdesk/rustdesk) for controlling a Mac from a phone or another computer.

- [Which connection to use](#which-connection-to-use)
- [Prepare the Mac](#prepare-the-mac)
- [Option A: connect directly, no server](#option-a-connect-directly-no-server)
- [Option B: run your own server](#option-b-run-your-own-server)
- [Build the apps](#build-the-apps)
- [Add remote control to another Mac app](#add-remote-control-to-another-mac-app)
- [What the fork changes](#what-the-fork-changes)
- [Troubleshooting](#troubleshooting)

## Which connection to use

You don't need a server to control your own Mac. The Mac can listen on TCP port 21118, and the phone connects to its IP address.

| Situation | Use | Server needed |
|---|---|---|
| Phone and Mac on the same trusted Wi-Fi | Direct, with the Mac's local IP | None |
| Phone on mobile data or another network | Direct, over a VPN such as Tailscale | None of yours |
| You want 9-digit IDs, or can't install a VPN | Your own `hbbs` and `hbbr` | One small VPS or home server |

**IDs on the public server need an account, and Vinh Desk has no login.** RustDesk's public server [requires the connecting device to log in](https://github.com/rustdesk/rustdesk/wiki/Login-required-for-public-server), and the server enforces it, so the app can't skip it. Connecting to an IP address never contacts that server. Your own server doesn't have this rule either.

**Direct connections are not encrypted by the app.** The app shows "Direct and unencrypted connection". The password itself is not sent in plain text, but the screen and your keystrokes are. On a VPN, the VPN encrypts them. **Never forward port 21118 from your router to the internet.**

## Prepare the Mac

1. Put `VinhDesk.app` in `/Applications` and open it.
2. In **System Settings > Privacy & Security**, allow Vinh Desk under:
   - **Screen & System Audio Recording**, to see the screen
   - **Accessibility**, to control the mouse and keyboard
   - **Input Monitoring**, if the app asks for it
3. In Vinh Desk, open **Settings > Security**, unlock it, and set a long permanent password.
4. Optional: turn on 2FA on the same page.
5. To reach the Mac after a restart, install the service when the app offers it.
6. Stop the Mac sleeping while you're away: **System Settings > Energy** (desktop), or **Battery > Options** (laptop, on power). A sleeping Mac can't accept a connection.

With FileVault on, someone must unlock the disk at the Mac after a restart. No remote desktop app runs before that.

## Option A: connect directly, no server

### 1. Turn on direct access on the Mac

In **Settings > Security**, tick **Enable direct IP access**. Leave the port empty to use 21118.

If the app is installed in `/Applications` and running, you can do the same from Terminal:

```sh
sudo /Applications/VinhDesk.app/Contents/MacOS/VinhDesk --option direct-server Y
```

Check that it is listening:

```sh
lsof -nP -iTCP:21118 -sTCP:LISTEN
```

If macOS asks whether to accept incoming connections, choose **Allow**.

### 2. Get the Mac's address

- **Same Wi-Fi:** run `ipconfig getifaddr en0`. Reserve that address in your router so it doesn't change.
- **Anywhere:** use Tailscale. In Vinh Desk, open **Settings > Network > Tailscale** on the Mac, or **Settings > Tailscale** on the phone. It installs, opens or turns on Tailscale, and shows this device's address. Sign in to the same account on both. The address starts with `100.` and stays the same.

Tailscale uses its own coordination service. To avoid that as well, run WireGuard on your router, or host [Headscale](https://github.com/juanfont/headscale).

### 3. Connect from the phone

1. Install a client on the phone:
   - **iPhone or iPad:** the RustDesk app from the App Store. It speaks the same protocol, so you don't need to build and sign your own.
   - **Android:** a Vinh Desk APK you built, or the official RustDesk APK.
2. If you use a VPN, turn it on.
3. Type the Mac's IP address where the app asks for an ID, such as `100.101.102.103`. For a custom port, add it: `100.101.102.103:21999`.
4. Enter the permanent password.

### 4. Optional: stop contacting the public server

Direct access works on its own, but by default the app also registers with RustDesk's public server, which is only useful for ID connections. To stop that, set **Settings > Network > ID/Relay server > ID server** to `127.0.0.1`. The app then shows that it isn't ready or connected. That status is about ID connections only.

Don't use **Stop service** for this. It turns off direct access too.

### 5. Limit who can connect

On a VPN, use **Settings > Security > Use IP whitelisting** to allow only your phone's VPN address.

## Option B: run your own server

The server has two programs. `hbbs` tracks IDs and introduces devices to each other. `hbbr` relays traffic when they can't connect directly. The code is at [rustdesk/rustdesk-server](https://github.com/rustdesk/rustdesk-server).

### Ports

| Port | Protocol | Program | Purpose |
|---|---|---|---|
| 21115 | TCP | hbbs | NAT type test |
| 21116 | TCP **and** UDP | hbbs | ID registration, hole punching |
| 21117 | TCP | hbbr | Relay |
| 21118, 21119 | TCP | both | Web clients only; leave closed if unused |

### 1. Start it

On a Linux server with Docker, save this as `docker-compose.yml`:

```yaml
services:
  hbbs:
    image: rustdesk/rustdesk-server:latest
    command: hbbs
    volumes:
      - ./data:/root
    network_mode: host
    depends_on:
      - hbbr
    restart: unless-stopped

  hbbr:
    image: rustdesk/rustdesk-server:latest
    command: hbbr
    volumes:
      - ./data:/root
    network_mode: host
    restart: unless-stopped
```

Then open the ports and start it:

```sh
sudo ufw allow 21115:21117/tcp
sudo ufw allow 21116/udp
docker compose up -d
docker compose logs hbbs
```

Open the same ports in your cloud provider's firewall. If the server is at home, forward them on the router.

Use Linux for this. `network_mode: host` behaves differently in Docker Desktop on a Mac, and direct (P2P) connections depend on it. Also, don't run the server on the Mac you want to control: `hbbs` and the app's direct access both use port 21118.

### 2. Copy the public key

```sh
cat data/id_ed25519.pub
```

Back up the `data` folder. If the key is lost, every device needs the new one. Never share `id_ed25519`, the private key.

### 3. Point each device at it

On the Mac and on the phone, open **ID/Relay server** in the network settings and set:

- **ID server:** your server's domain or IP
- **Relay server:** leave empty
- **Key:** the contents of `id_ed25519.pub`

The app should say it is ready. Connect using the Mac's ID. ID connections are end-to-end encrypted when the key is set correctly.

## Build the apps

GitHub Actions is the easiest way, because the build needs exact tool versions. Enable Actions on the fork once, then push a tag that starts with `vinhdesk-`:

```sh
git tag vinhdesk-1.5.5
git push origin vinhdesk-1.5.5
```

**Vinh Desk Release** (`.github/workflows/vinhdesk-release.yml`) then builds the Mac, Windows and Android apps and attaches them to a public pre-release with the same name as the tag. Without signing secrets, the Mac and Windows apps come out unsigned, and each Android build is signed with a throwaway key, so uninstall the old one before installing a newer one.

To build on an Apple Silicon Mac, match the versions in that workflow:

| Tool | Version |
|---|---|
| Rust | 1.81 |
| Flutter | 3.44.9 on Apple Silicon, 3.24.5 on Intel |
| flutter_rust_bridge_codegen | 1.80.1 |
| vcpkg | commit `9e593bb18ea69cc5095e012465dcd675a822ed0d` |
| NASM | 2.16.x, not 3.x |
| Also | Xcode, CocoaPods, pkg-config |

```sh
git clone --recurse-submodules https://github.com/vinhhapm/rustdesk vinh-desk
cd vinh-desk
rustup override set 1.81

# Native libraries, listed in vcpkg.json
export VCPKG_ROOT=$HOME/vcpkg
$VCPKG_ROOT/vcpkg install --x-install-root="$VCPKG_ROOT/installed"

# Apple Silicon only: adapt the sources to Flutter 3.44 (needs `brew install gnu-sed`)
flutter config --no-enable-swift-package-manager
PATH="$(brew --prefix gnu-sed)/libexec/gnubin:$PATH" \
  bash .github/patches/apply_flutter_3.44_source_patches.sh

(cd flutter && flutter pub get --enforce-lockfile)

# Bridge code. The output is gitignored; AGENTS.md says to leave this step to CI
# because it only works with the exact pinned version.
cargo install flutter_rust_bridge_codegen --version 1.80.1 --features uuid --locked
flutter_rust_bridge_codegen --rust-input ./src/flutter_ffi.rs \
  --dart-output ./flutter/lib/generated_bridge.dart \
  --c-output ./flutter/macos/Runner/bridge_generated.h

python3 build.py --flutter --hwcodec --unix-file-copy-paste --screencapturekit
```

On Apple Silicon the workflow's "Build rustdesk" step also raises the minimum macOS version to 12.3 with a few `sed` commands. Run those before `build.py`.

The app is written to `flutter/build/macos/Build/Products/Release/VinhDesk.app`. Keep the name `VinhDesk.app`, because the service looks for that exact path in `/Applications`.

**Signing.** macOS ties permissions to the app's signature. With an ad-hoc signature, it can ask for Screen Recording and Accessibility again after every rebuild. Signing with the same certificate each time avoids this:

```sh
bash .github/scripts/sign-macos-app.sh \
  flutter/build/macos/Build/Products/Release/VinhDesk.app \
  "Apple Development: Your Name (TEAMID)" \
  flutter/macos/Runner/Release.entitlements
```

**Phone apps.** For Android, create a signing key, then follow the Android job in the workflow. For iOS, set your own team in Xcode; `flutter/ios/exportOptions.plist` still has the upstream team and profile.

## Add remote control to another Mac app

| Approach | Effort | Licence effect on your app |
|---|---|---|
| 1. Run Vinh Desk beside your app | Hours | Usually none, if the two stay separate programs |
| 2. Build on this repo's Rust code | Weeks | Your app must be AGPL-3.0 when you distribute it |
| 3. Write a small native host | Days for a basic version | None |

This is a summary, not legal advice.

**Choose 1** if you only need the Mac to be reachable. **Choose 3** if remote control is a feature of your own app. Choose 2 only if you need RustDesk compatibility inside an AGPL app.

### 1. Run Vinh Desk beside your app

Install `VinhDesk.app` in `/Applications` and drive it from your app:

```swift
// Open a session to another computer.
NSWorkspace.shared.open(URL(string: "vinhdesk://123456789")!)
```

```sh
VD=/Applications/VinhDesk.app/Contents/MacOS/VinhDesk
$VD --get-id
sudo $VD --option direct-server Y       # set an option
sudo $VD --option direct-server         # read it back
sudo $VD --password 'a-long-password'   # set the permanent password
```

The commands with `sudo` need the app installed and running. A password on the command line is visible to other processes on the Mac while the command runs.

### 2. Build on this repo's Rust code

The crate builds as `cdylib`, `staticlib` and `rlib` under the name `librustdesk`. It is written as an application, with global state and its own IPC and config files, so there is no stable library API. Where to look:

| Part | Code |
|---|---|
| Start the host | `start_server` in `src/server.rs` |
| Direct listener | `direct_server` in `src/rendezvous_mediator.rs` |
| Login, permissions, session loop | `src/server/connection.rs` |
| Screen capture | `libs/scrap` (`src/quartz` on macOS) |
| Encoding and quality | `src/server/video_service.rs`, `src/server/video_qos.rs` |
| Mouse and keyboard | `src/server/input_service.rs`, `libs/enigo` |
| Wire format | `libs/base/protos/message.proto` |
| macOS permissions and service | `src/platform/macos.rs`, `src/platform/privileges_scripts` |

A session goes: TCP connect, `Hash` (salt and challenge), `LoginRequest`, `LoginResponse`, then `VideoFrame` one way and `MouseEvent` or `KeyEvent` the other.

`libs/scrap` and `libs/enigo` are the easiest parts to reuse alone. Both declare the MIT licence in their `Cargo.toml`, but they sit in an AGPL repo and `scrap` depends on `hbb_common`, so check the terms of everything you pull in before using them in a closed-source app.

### 3. Write a small native host

macOS provides everything needed: ScreenCaptureKit captures, VideoToolbox encodes, Network.framework transports, and `CGEvent` injects input. This host needs macOS 13. It has been type-checked but not run against a viewer, so treat it as a starting point.

<details>
<summary><code>RemoteHost.swift</code></summary>

```swift
import AppKit
import CryptoKit
import Network
import ScreenCaptureKit
import VideoToolbox

/// Streams the main display as H.264 and accepts mouse input, over TLS with a pre-shared key.
/// Every message is a 4-byte big-endian length, a 1-byte type, then the body.
final class RemoteHost: NSObject, SCStreamOutput {
    private enum Kind: UInt8 { case video = 1, mouse = 2 }

    private let queue = DispatchQueue(label: "remote-host")
    private var listener: NWListener?
    private var viewer: NWConnection?
    private var stream: SCStream?
    private var encoder: VTCompressionSession?
    private var displayBounds = CGRect.zero
    private var wantsKeyframe = true
    private var pendingSends = 0

    func start(port: UInt16, secret: SymmetricKey) async throws {
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess(),
              AXIsProcessTrusted() else {
            throw CocoaError(.userCancelled)  // Send the user to Privacy & Security.
        }
        try await startCapture()
        try listen(port: port, secret: secret)
    }

    private func listen(port: UInt16, secret: SymmetricKey) throws {
        let tls = NWProtocolTLS.Options()
        let key = secret.withUnsafeBytes { DispatchData(bytes: $0) }
        let name = Data("viewer".utf8).withUnsafeBytes { DispatchData(bytes: $0) }
        sec_protocol_options_add_pre_shared_key(
            tls.securityProtocolOptions, key as __DispatchData, name as __DispatchData)
        sec_protocol_options_append_tls_ciphersuite(
            tls.securityProtocolOptions,
            tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!)
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true

        let listener = try NWListener(using: NWParameters(tls: tls, tcp: tcp),
                                      on: NWEndpoint.Port(rawValue: port)!)
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.stateUpdateHandler = { [weak self, weak connection] state in
                // `.ready` means the peer proved it holds the secret.
                guard case .ready = state, let self, let connection else { return }
                self.viewer?.cancel()
                self.viewer = connection
                self.wantsKeyframe = true
                self.pendingSends = 0
                self.receive(on: connection)
            }
            connection.start(queue: self.queue)
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    private func startCapture() async throws {
        let content = try await SCShareableContent.current
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() })
        else { throw CocoaError(.featureUnsupported) }
        displayBounds = CGDisplayBounds(display.displayID)

        let config = SCStreamConfiguration()
        config.width = display.width
        config.height = display.height
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange

        var session: VTCompressionSession?
        VTCompressionSessionCreate(
            allocator: nil, width: Int32(config.width), height: Int32(config.height),
            codecType: kCMVideoCodecType_H264, encoderSpecification: nil,
            imageBufferAttributes: nil, compressedDataAllocator: nil,
            outputCallback: nil, refcon: nil, compressionSessionOut: &session)
        guard let session else { throw CocoaError(.featureUnsupported) }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime,
                             value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering,
                             value: kCFBooleanFalse)
        encoder = session

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        try await stream.startCapture()
        self.stream = stream
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer,
                of type: SCStreamOutputType) {
        // Dropping frames while the network is behind keeps latency bounded.
        guard viewer != nil, pendingSends < 3, let encoder,
              let pixels = sample.imageBuffer else { return }
        let options = [kVTEncodeFrameOptionKey_ForceKeyFrame: wantsKeyframe] as CFDictionary
        wantsKeyframe = false
        VTCompressionSessionEncodeFrame(
            encoder, imageBuffer: pixels, presentationTimeStamp: sample.presentationTimeStamp,
            duration: .invalid, frameProperties: options, infoFlagsOut: nil
        ) { [weak self] status, _, encoded in
            guard status == noErr, let encoded, let data = Self.annexB(encoded) else { return }
            self?.queue.async { self?.send(.video, data) }
        }
    }

    /// Start-code framing, with SPS/PPS before each keyframe so a viewer can join there.
    private static func annexB(_ sample: CMSampleBuffer) -> Data? {
        guard let block = sample.dataBuffer, let avcc = try? block.dataBytes() else { return nil }
        let startCode = Data([0, 0, 0, 1])
        var out = Data()
        let notSync = sample.sampleAttachments.first?[.notSync] as? Bool ?? false
        if !notSync, let format = sample.formatDescription {
            for set in format.parameterSets { out += startCode + set }
        }
        var i = avcc.startIndex
        while i + 4 <= avcc.endIndex {
            let length = avcc[i..<i + 4].reduce(0) { $0 << 8 | Int($1) }
            guard i + 4 + length <= avcc.endIndex else { return nil }
            out += startCode + avcc[i + 4..<i + 4 + length]
            i += 4 + length
        }
        return out
    }

    private func send(_ kind: Kind, _ body: Data) {
        guard let viewer else { return }
        var packet = withUnsafeBytes(of: UInt32(body.count + 1).bigEndian) { Data($0) }
        packet.append(kind.rawValue)
        packet.append(body)
        pendingSends += 1
        viewer.send(content: packet, completion: .contentProcessed { [weak self] _ in
            self?.pendingSends -= 1
        })
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] head, _, _, _ in
            guard let self, let head, head.count == 4 else { return connection.cancel() }
            let length = head.reduce(0) { $0 << 8 | Int($1) }
            guard (1...4096).contains(length) else { return connection.cancel() }
            connection.receive(minimumIncompleteLength: length, maximumLength: length) { body, _, _, _ in
                guard let body, body.count == length else { return connection.cancel() }
                if body.first == Kind.mouse.rawValue { self.mouse(Array(body.dropFirst())) }
                self.receive(on: connection)
            }
        }
    }

    /// Body: action (0 move, 1 down, 2 up), then x and y as UInt16 fractions of the display.
    private func mouse(_ b: [UInt8]) {
        guard b.count == 5 else { return }
        let x = CGFloat(UInt16(b[1]) << 8 | UInt16(b[2])) / 65535
        let y = CGFloat(UInt16(b[3]) << 8 | UInt16(b[4])) / 65535
        let point = CGPoint(x: displayBounds.minX + x * displayBounds.width,
                            y: displayBounds.minY + y * displayBounds.height)
        let type: CGEventType = b[0] == 1 ? .leftMouseDown : b[0] == 2 ? .leftMouseUp : .mouseMoved
        CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point,
                mouseButton: .left)?.post(tap: .cghidEventTap)
    }
}
```

</details>

Start it with a random secret that the viewer also has:

```swift
let secret = SymmetricKey(size: .bits256)   // Keep it in the Keychain; show it once as a QR code.
let host = RemoteHost()
try await host.start(port: 21200, secret: secret)
```

What your app needs:

- **Permissions.** The user must allow Screen Recording and Accessibility by hand. No entitlement or Info.plist key can grant them.
- **An early sandbox test.** Vinh Desk itself runs without the App Sandbox. If you want to ship on the Mac App Store, test capture and input with the sandbox on before building further.
- **A visible indicator** and an off switch while someone is connected.
- **A viewer.** On iOS, use `NWConnection` with the same key, `VTDecompressionSession` or `AVSampleBufferDisplayLayer` to show the video, and send touches as mouse messages.

Still missing from the example: keyboard, scroll and drag, multiple displays, clipboard, audio, adaptive bitrate, and reconnecting. For use across the internet without a VPN, use WebRTC, which handles NAT traversal and congestion.

## What the fork changes

| Item | Value |
|---|---|
| Displayed name | Vinh Desk |
| Internal name | `VinhDesk`, without a space because it is used in paths and service names |
| Bundle and application ID | `com.vinhhapm.vinhdesk` |
| Link scheme | `vinhdesk://` |
| macOS settings folder | `~/Library/Preferences/com.carriez.VinhDesk/` |

- It can be installed next to the official RustDesk, but only one of them can use port 21118.
- Update checks are off, so an official RustDesk release can't replace it. To update, merge from upstream and rebuild.
- Account login is off, along with the address book, device groups and session notes that depend on it. Recent, favourite and discovered devices still work. To bring it back, remove `disable-account` from `apply_brand`.
- The app has no links to RustDesk's website, never checks it for updates, and has no default API server. Its public ID server (`RENDEZVOUS_SERVERS` in `libs/hbb_common/src/config.rs`) is still the default for connections by ID. Set your own ID server, or `127.0.0.1` to use direct connections only.
- The Tailscale page is in `flutter/lib/common/widgets/tailscale.dart`. On iPhone it can only open Tailscale, because iOS doesn't let one app turn on another's VPN.
- The name is set in `apply_brand` in `src/common.rs`. The About content is in `flutter/lib/common/widgets/about.dart`.
- To change the logo, edit `res/gen_brand.py` and run `python3 res/gen_brand.py`. It needs Pillow.
- Linux packaging still uses `rustdesk` file names. On Linux, the app looks for a `vinhdesk` service that the packages don't install, so finish that rename before shipping a Linux build.

RustDesk is licensed under AGPL-3.0. If you give someone a build, you must also offer them its source code and keep the copyright notices, so the About page has a line for both.

## Troubleshooting

| Problem | Fix |
|---|---|
| Direct connection times out | Run the `lsof` check above. Then check the macOS firewall, the VPN on both devices, and that the Mac is awake. Guest Wi-Fi often blocks devices from reaching each other. |
| Nothing listens on 21118 | Direct access is off, the service is stopped, or another program such as RustDesk or `hbbs` has the port. |
| Black screen, or only the wallpaper | Allow Screen Recording, then quit and reopen the app. |
| You can see but not click | Allow Accessibility. If it is already on, remove the entry and add it again; this happens after rebuilding with a different signature. |
| Connecting by ID says you must log in | That is RustDesk's public server. Enter the Mac's IP address instead, or use your own server. |
| Key mismatch | The key on the device doesn't match `id_ed25519.pub` on the server. |
| ID works at home but not outside | Port 21116/UDP or 21117/TCP is closed on the server's firewall. |
