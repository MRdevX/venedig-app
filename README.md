# Venedig

Native macOS app that finds and removes junk, shown as one window of seven panes: Developer
(Xcode DerivedData, simulators, Android images, Gradle, stale Claude Code worktrees,
`node_modules` in dormant projects), Caches, Applications, Downloads & installers, Large &
old files, App leftovers, and Logs & temporary. Each pane is sized by what it holds.

Swift 6 + SwiftUI, no sandbox, Developer-ID style signing. Everything goes to the Trash by
default and is logged so it can be restored.

## Layout

```
Package.swift            SwiftPM package: VenedigCore (engine) + venedig (CLI) + tests
Sources/VenedigCore/     Model, Scan (fts walker, Scanner actor), Rules, Clean, System
Sources/venedig-cli/     Thin CLI over the engine
Tests/VenedigCoreTests/  Swift Testing, fixture trees in a temp dir
App/project.yml          xcodegen spec for the SwiftUI app
App/Venedig/             App sources (AppModel, Views)
```

## Build

```bash
swift build && swift test                 # engine + CLI + tests
make app                                  # xcodegen + xcodebuild of the app
```

Or from the command line:

```bash
xcodebuild -project App/Venedig.xcodeproj -scheme Venedig -configuration Release -derivedDataPath .build/xcode build
open .build/xcode/Build/Products/Release/Venedig.app
```

Grant the app Full Disk Access (System Settings → Privacy & Security) so it can see
everything under `~/Library`.

## CLI

```bash
swift run venedig scan            # preselected + large findings
swift run venedig scan --all      # everything
swift run venedig clean           # dry run of preselected items
swift run venedig clean --yes     # move preselected items to Trash
swift run venedig clean --rule xcode-derived-data,gradle-caches --yes --permanent
swift run venedig undo            # list what was moved, restore with --restore-all
swift run venedig rules / status
```

## Adding a rule

One file in `Sources/VenedigCore/Rules/`, conform to `CleanupRule`, register it in
`RuleCatalog.all`, add a fixture test. Use `ctx.measure(...)` for path-based findings and
`.command([...])` actions for things that must go through a tool (`simctl`, `brew`).
Implement `preflight` to refuse when the owning app is running.

## Safety model

- `PathPolicy` refuses anything outside `~`, `/private/var/folders`, `/Library/Developer`,
  `/opt/homebrew`, and never removes a top-level home folder.
- Rules that depend on a running app (Xcode, Simulator, browsers, Electron apps, JetBrains
  IDEs, Gradle daemon, Android emulator, Claude, Cursor) refuse at clean time, not scan time.
- Tool-owned junk (`simctl` runtimes, Homebrew versions, Docker images) is removed by the tool's
  own command and bypasses the Trash; the clean sheet says so before you confirm.
- Trash by default; every removal is appended to
  `~/Library/Application Support/Venedig/undo/*.jsonl`.
- Risk levels: safe (rebuildable), review (look first), destructive (uncommitted work;
  never preselected).

## Working on it

Agent and contributor guide, including the house rules this repo follows: [AGENTS.md](AGENTS.md).
Decisions: [docs/decisions](docs/decisions/README.md). Stack: [docs/stack.md](docs/stack.md).
Run `make gate` before pushing.
