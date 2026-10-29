---
id: 0002
title: Removals go to the Trash by default and are logged for undo
issues: []
status: accepted
date: 2026-10-30
supersedes: []
superseded_by: []
related: [DR-0001]
areas: [core, app]
---

# DR-0002: Removals go to the Trash by default and are logged for undo

> Every path the cleaner removes is moved to the Trash with `FileManager.trashItem` unless the
> user picks permanent deletion. Each removal is appended to a JSON-lines undo log under
> `~/Library/Application Support/Venedig/undo/`, and the app and CLI can restore an entry while it
> is still in the Trash. Findings that go through a tool (`simctl`) cannot be trashed and say so.

## Context

Rules classify junk with heuristics (a worktree is "merged", a project is "untouched for 30
days", a runtime "has no device"). A heuristic will be wrong sometimes. Space freed is the
product's whole value, so the default must still feel like real cleanup.

On APFS, moving a folder to `~/.Trash` on the same volume is a rename: trashing 1.1 GB of
Electron updater leftovers took well under a second in the first real run on 2026-10-30, and
`undo --restore-all` put all four folders back.

## Decision

- Default mode is Trash. Permanent deletion (`removefile(3)`) is an explicit per-clean choice.
- The cleaner logs `(original, trashed, bytes, rule)` per removal. Permanent deletions are logged
  with no trash path.
- The result screen reports bytes now in the Trash separately from bytes freed, and offers
  Show Trash and Empty Trash.
- Findings whose action is a command are executed as-is; the UI tells the user they bypass the
  Trash.

## Consequences

- **Gains:** a wrong heuristic costs a restore, not data; the first clean is low-stakes; the CLI
  and app share one log.
- **Costs:** free space does not grow until the Trash is emptied, which has to be explained in
  the UI; the log needs occasional pruning.
- **Accepted risks:** the user empties the Trash from Finder and the log points at gone files.
  Entries show as "gone" and cannot be restored.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| Permanent deletion by default | No recovery from a misclassified worktree or archive |
| Own quarantine folder instead of the Trash | Reinvents the Trash, hides space in a place the user does not know |
| No undo log, rely on Finder's Put Back | Put Back works per item in Finder only; the app could not list or restore what it did |

## Implementation

- `Sources/VenedigCore/Clean/Cleaner.swift` (`Cleaner`, `UndoLog`, `Undo`)
- `Sources/venedig-cli/main.swift` (`clean --permanent`, `undo --restore-all`)
- `App/Venedig/Views/Sheets.swift` (`CleanSheet`, `UndoView`)

## Revisit when

- Users report free space not changing after a clean more often than they report wrong removals.
- A rule needs to remove something the Trash cannot hold (another volume, system-owned path).
