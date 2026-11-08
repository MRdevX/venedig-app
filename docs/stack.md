# Stack

| Component | Version | Docs |
| --------- | ------- | ---- |
| Swift | 6.4 toolchain, language mode 6 (`Package.swift`) | https://docs.swift.org/swift-book/ |
| macOS deployment target | 26.0 (`Package.swift`, `App/project.yml`) | https://developer.apple.com/documentation/macos-release-notes |
| iOS / iPadOS deployment target | 26.0 (`Package.swift`, `App/project.yml`) | https://developer.apple.com/documentation/ios-ipados-release-notes |
| SwiftUI | macOS 27.2 and iOS 27.2 SDKs | https://developer.apple.com/documentation/swiftui |
| Liquid Glass | macOS 26 / iOS 26 APIs (`glassEffect`, `GlassEffectContainer`, `.glass` button styles) | https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views, https://developer.apple.com/design/human-interface-guidelines/materials |
| Swift Testing | bundled with Xcode 16+ | https://developer.apple.com/documentation/testing |
| swift-argument-parser | 1.5+ (`Package.resolved`) | https://swiftpackageindex.com/apple/swift-argument-parser/documentation |
| xcodegen | 2.x (Homebrew) | https://github.com/yonaskolb/XcodeGen/blob/master/Docs/ProjectSpec.md |
| Xcode | 27.2 (27B52) | https://developer.apple.com/documentation/xcode |

## Platform APIs the engine depends on

| API | Used for | Reference |
| --- | -------- | --------- |
| `fts(3)` | directory traversal; `FTS_PHYSICAL`, `FTS_NOCHDIR`, `FTS_XDEV` | `man 3 fts` |
| `st_blocks` | allocated size, matches `du` | `man 2 stat` |
| `FileManager.trashItem(at:resultingItemURL:)` | move to Trash | https://developer.apple.com/documentation/foundation/filemanager/1414306-trashitem |
| `removefile(3)` | permanent recursive delete | `man 3 removefile` |
| `sysctl` `KERN_PROC_ALL` | running-process check without AppKit | `man 3 sysctl` |
| `URLResourceKey.volumeAvailableCapacityForImportantUsageKey` | free space including purgeable | https://developer.apple.com/documentation/foundation/urlresourcekey/2887126-volumeavailablecapacityforimport |
| `xcrun simctl … -j` | simulator devices and runtimes | `xcrun simctl help` |
| `brew cleanup -n --prune=all` | size of Homebrew's own cleanup, run for real at clean time | `brew help cleanup` |
| `docker system df --format '{{json .}}'` | reclaimable images, build cache and volumes | https://docs.docker.com/reference/cli/docker/system/df/ |

## Platform APIs the remote depends on

| API | Used for | Reference |
| --- | -------- | --------- |
| `NWListener`, `NWConnection`, `NWBrowser` (`.bonjourWithTXTRecord`) | Mac listens, phone finds and connects (DR-0005) | https://developer.apple.com/documentation/network |
| `sec_protocol_options_add_pre_shared_key`, `TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256`, TLS 1.2 | encrypted link keyed by the pairing code or host key | `Security/SecProtocolOptions.h` |
| CryptoKit `HMAC<SHA256>`, `SymmetricKey` | derive the pairing key, make the host key | https://developer.apple.com/documentation/cryptokit |
| `SecItem*` generic passwords | store the host key on both sides; the Mac uses the login keychain because the unsandboxed app has no `application-identifier` for the data protection keychain | https://developer.apple.com/documentation/security/keychain-services |
| `NSLocalNetworkUsageDescription`, `NSBonjourServices` | local network prompt on iOS and macOS | https://developer.apple.com/documentation/bundleresources/information-property-list/nsbonjourservices |

## House conventions for this stack

- The engine (`VenedigCore`) imports Foundation and Darwin only; AppKit lives in `App/`.
- `VenedigModel` and `VenedigRemote` build for macOS and iOS: no AppKit, UIKit, `Process` or
  `sysctl`. The iOS app links only these two.
- Frames on the wire are a 4-byte big-endian length followed by JSON. WebSocket on top of
  TLS-PSK aborts in Network.framework (DR-0005).
- Concurrency: `Scanner` and `Cleaner` are actors; the app model is `@MainActor @Observable`.
  Blocking file-system walks run on a GCD queue and bridge back with a continuation.
- External tools run through `Shell.run([...])` with an argv array, never a shell string.
- The app is not sandboxed (DR-0001). Signing uses the Apple Development identity of team
  `BV2N3GMKLP`, set in `App/project.yml`, so Full Disk Access survives rebuilds.
- The Xcode project is generated; edit `App/project.yml`, never the `.xcodeproj`.
- The Mac app icon is drawn in code, since SF Symbols may not be used in app icons: run
  `swift scripts/render-app-icon.swift icon.png`, then `sips -z` it into the sizes listed in
  `App/Venedig/Assets.xcassets/AppIcon.appiconset/Contents.json`.
- Each pane has an SF Symbol and a system colour (`JunkCategory.symbol`, `.tint` in
  `App/Shared/Theme.swift`), drawn as a System Settings-style squircle by `CategoryIcon`.
- Liquid Glass only on the navigation and control layer (toolbar, sidebar, buttons, bars,
  sheets); content such as the seven panes uses semantic fills, never glass on glass (DR-0006).
