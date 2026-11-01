# Venedig, agent guide

Native macOS app that finds and removes developer junk, plus an iPhone and iPad app that controls
it over the local network (DR-0005). One SwiftPM package at the repo root holds the shared model
(`VenedigModel`), the engine (`VenedigCore`), the wire protocol (`VenedigRemote`) and the CLI
(`venedig`); the SwiftUI app in `App/` is an Xcode project generated from `App/project.yml`
with xcodegen.

## House rules

Every change follows the house rules: vertical slices, KISS/DRY/YAGNI, no comments by default,
official docs first, decision records, boy-scout cleanup in its own commit, one PR format.
Full text (shared across all our projects):

@.agents/house-rules.md

Re-sync with `make house-rules-sync` after a rules change upstream; `make gate` fails when the
vendored copy drifts from `.agents/house-rules.lock.json`.

## Project facts

| Fact | Value |
| ---- | ----- |
| Gate | `make gate` |
| Issue reference | `Fixes #123` in the PR Overview |
| Extra PR sections | none |
| Endpoint sources | none, Venedig has no HTTP API |
| Slice layout | one rule per file in `Sources/VenedigCore/Rules/`, registered in `RuleCatalog`; shared engine in `Scan/`, `Clean/`, `System/`; app screens in `App/Venedig/Views/` |
| Decision records | `docs/decisions/`, files named `NNNN-short-slug.md` |
| Stack doc | `docs/stack.md` |

## Layout

| Folder | What lives there |
| ------ | ---------------- |
| `Sources/VenedigModel` | `Finding`, `JunkCategory`, `Risk`, `CleanMode`, byte formatting; builds for macOS and iOS |
| `Sources/VenedigCore/Model` | `CleanupRule`, `Paths`, scan and clean contexts, `ScanReport` |
| `Sources/VenedigCore/Scan` | `DirectoryWalker` (fts), `Scanner` actor |
| `Sources/VenedigCore/Rules` | one `CleanupRule` per file plus `RuleCatalog` |
| `Sources/VenedigCore/Clean` | `Cleaner` actor, `PathPolicy`, undo log |
| `Sources/VenedigCore/System` | `Shell`, `ProcessList`, `VolumeInfo`, `FullDiskAccess` |
| `Sources/VenedigRemote` | phone↔Mac messages, TLS-PSK pairing, listener, browser, Keychain store |
| `Sources/venedig-cli` | ArgumentParser commands over the engine |
| `Tests/VenedigCoreTests` | Swift Testing suites; `Fixture` builds a throwaway home directory |
| `Tests/VenedigRemoteTests` | wire encoding and loopback TLS-PSK handshakes |
| `App/Venedig` | `AppModel` (`@Observable`, main actor) and SwiftUI views |

## Commands

```bash
swift build && swift test          # engine, CLI, tests
swift run venedig scan --all       # read-only scan of this Mac
swift run venedig clean            # dry run; --yes to move to Trash
make app                           # xcodegen + xcodebuild of the app
make gate                          # everything above plus the house-rules lock check
```

## Rules for rules

- A rule is one `struct` conforming to `CleanupRule` in its own file, added to `RuleCatalog.all`,
  with a fixture test in `Tests/VenedigCoreTests/RuleTests.swift`.
- Path findings go through `ctx.measure(...)`; removals that must run a tool use
  `.command([...])` and never a shell string.
- Guard against running apps in `preflight`, at clean time, not at scan time.
- `selectedByDefault` is true only for `.safe` findings or ones the rule proved unused.
  `.destructive` is never preselected.
- `PathPolicy` is the last line of defence; a rule must not need it.
- The engine imports Foundation and Darwin only. AppKit stays in `App/`.
- `VenedigModel` and `VenedigRemote` must keep building for iOS.
