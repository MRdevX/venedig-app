# Stack

| Component | Version | Docs |
| --------- | ------- | ---- |
| Swift | 6.4 toolchain, language mode 6 (`Package.swift`) | https://docs.swift.org/swift-book/ |
| macOS deployment target | 15.0 | https://developer.apple.com/documentation/macos-release-notes |
| SwiftUI | macOS 15 SDK | https://developer.apple.com/documentation/swiftui |
| Swift Testing | bundled with Xcode 16+ | https://developer.apple.com/documentation/testing |
| swift-argument-parser | 1.5+ (`Package.resolved`) | https://swiftpackageindex.com/apple/swift-argument-parser/documentation |
| xcodegen | 2.x (Homebrew) | https://github.com/yonaskolb/XcodeGen/blob/master/Docs/ProjectSpec.md |
| Xcode | 27.1 | https://developer.apple.com/documentation/xcode |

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

## House conventions for this stack

- The engine (`VenedigCore`) imports Foundation and Darwin only; AppKit lives in `App/`.
- Concurrency: `Scanner` and `Cleaner` are actors; the app model is `@MainActor @Observable`.
  Blocking file-system walks run on a GCD queue and bridge back with a continuation.
- External tools run through `Shell.run([...])` with an argv array, never a shell string.
- The app is not sandboxed (DR-0001). Signing uses the Apple Development identity of team
  `BV2N3GMKLP`, set in `App/project.yml`, so Full Disk Access survives rebuilds.
- The Xcode project is generated; edit `App/project.yml`, never the `.xcodeproj`.
