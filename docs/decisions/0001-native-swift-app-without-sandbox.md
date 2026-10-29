---
id: 0001
title: Build Venedig as a native Swift app without the App Sandbox
issues: []
status: accepted
date: 2026-10-30
supersedes: []
superseded_by: []
related: [DR-0002]
areas: [app, core]
---

# DR-0001: Build Venedig as a native Swift app without the App Sandbox

> Venedig is a Swift 6 + SwiftUI macOS app, distributed outside the Mac App Store, with the App
> Sandbox off and Full Disk Access requested at first launch. The scanning and cleaning engine is
> a SwiftPM library with a CLI, and the app is a thin SwiftUI layer over it. No cross-platform
> framework, no web UI.

## Context

The target Mac (460 GB, macOS 27.2) had 19 GB free on 2026-10-29. A `du` survey found the space in
developer tooling: Xcode DerivedData 144 GB, 36 Claude Code worktrees 54 GB, simulator devices and
runtimes 37 GB, Gradle and package caches 36 GB, Android images 19 GB, temp-folder clones 5 GB.
Cleaning those needs `~/Library`, `/private/var/folders`, `/Library/Developer`, `xcrun simctl`,
`git`, moving to the Trash, and checks on running processes. A shell without Full Disk Access
could not read `~/Library/Mail`, `~/Library/Messages` or `~/.Trash` during the survey.

The requirement is macOS only, fast and reliable, functionality before UI.

## Decision

- Swift 6 language mode, SwiftUI for the app, Foundation and Darwin (`fts`, `removefile`,
  `sysctl`) in the engine.
- No App Sandbox entitlement. The app detects missing Full Disk Access by probing a
  TCC-protected path and deep-links to the Privacy pane.
- The engine is `VenedigCore` (SwiftPM) with a `venedig` CLI, so every rule can be exercised and
  tested without the UI.
- Signing uses the developer's Apple Development identity so Full Disk Access survives rebuilds.

## Consequences

- **Gains:** direct access to every file-system and system API with no bridging; one language;
  scan of the whole machine in under a minute on a debug build; testable engine.
- **Costs:** Mac App Store distribution is off the table while the sandbox is off; Windows or
  Linux would be a rewrite.
- **Accepted risks:** Apple tightens TCC further and some locations stop being readable even
  with Full Disk Access. The rule reports what it could not read instead of failing the scan.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| Electron | Needs a native sidecar for `fts`, Trash, process checks; large memory footprint; non-native UI |
| Tauri (Rust + web view) | Same sidecar problem for macOS-specific APIs; Rust toolchain not installed; web UI |
| Flutter | Platform channels for every system call; no gain for a single platform |
| Sandboxed App Store app | Cannot read other apps' caches or `/private/var/folders` without a folder picker per path; most rules impossible |
| AppKit in Objective-C | More code than SwiftUI for the same screens; no benefit on macOS 15+ |

## Implementation

- `Package.swift`, `Sources/VenedigCore/`, `Sources/venedig-cli/`
- `App/project.yml` (`com.apple.security.app-sandbox: false`, `DEVELOPMENT_TEAM`)
- `Sources/VenedigCore/System/FullDiskAccess.swift`

## Revisit when

- App Store distribution becomes a goal.
- A second platform is requested.
