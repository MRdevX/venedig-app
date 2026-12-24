# Venedig, agent guide

Native macOS app that finds and removes developer junk, plus an iPhone and iPad app that controls
it over the local network (DR-0005). One SwiftPM package at the repo root holds the shared model
(`VenedigModel`), the engine (`VenedigCore`), the wire protocol (`VenedigRemote`) and the CLI
(`venedig`); both SwiftUI apps in `App/` live in one Xcode project generated from
`App/project.yml` with xcodegen.

## House rules

Every change follows the house rules: vertical slices, KISS/DRY/YAGNI, no comments by default,
official docs first, decision records, boy-scout cleanup in its own commit, one PR format.
Full text (shared across all our projects):

@.agents/house-rules.md

The rules, hooks, loop, capo's skills (`.agents/skills`, linked from `.claude/skills` and
`.cursor/skills`) and agents (`.claude/agents`, `.cursor/agents`) are vendored from
`github.com/MRdevX/capo`, so Cursor, Codex and cloud agents get them too; the capo plugin is off in
`.claude/settings.json` so nothing loads twice. Never edit a file listed in
`.agents/house-rules.lock.json`: change capo, run `make house-rules-sync`, and commit the result.
`make gate` fails when a copy drifts from the lock. The weekly `capo-sync.yml` workflow opens that
PR on its own.

## Project facts

| Fact | Value |
| ---- | ----- |
| Gate | `make gate` (by hand before pushing; there is no CI) |
| Issue reference | `Fixes #123` in the PR Overview |
| Extra PR sections | none |
| Endpoint sources | none, Venedig has no HTTP API |
| Slice layout | one rule per file in `Sources/VenedigCore/Rules/`, registered in `RuleCatalog`; shared engine in `Scan/`, `Clean/`, `System/`; Mac screens in `App/Venedig/Views/`, Mac remote host in `App/Venedig/Remote/`, iOS screens in `App/VenedigMobile/Views/`, views both apps draw in `App/Shared/` |
| Decision records | `docs/decisions/`, files named `NNNN-short-slug.md` |
| Stack doc | `docs/stack.md` |
| Devices | iOS `iPhone 17` simulator |
| Cleanup | none |
| Ticket loop | none |
| Tracker | `github` issues |
| Error tracker | none |
| Logs | none |
| Worktrees | `git worktree`, Claude's under `.claude/worktrees/` |
| Security | the only network entry point is `RemoteListener`, which accepts phones paired over TLS-PSK (`RemoteKey`); pairing keys live in the Keychain (`KeyStore`). Removals pass `PathPolicy` and go to the Trash by default (DR-0002) |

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
| `App/Venedig/Remote` | `RemoteHost` (serves paired phones from `AppModel`) and its settings tab |
| `App/VenedigMobile` | iOS app: `RemoteModel` mirrors the Mac, screens for iPhone and iPad |
| `App/Shared` | `Theme` and `PaneLayout`, compiled into both apps |

## Commands

```bash
swift build && swift test          # engine, CLI, tests
swift run venedig scan --all       # read-only scan of this Mac
swift run venedig clean            # dry run; --yes to move to Trash
make app                           # xcodegen + xcodebuild of the Mac and iOS apps
make install                       # Release build of the Mac app into /Applications, relaunched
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
- `VenedigModel` and `VenedigRemote` must keep building for iOS; `make gate` builds the iOS app.
