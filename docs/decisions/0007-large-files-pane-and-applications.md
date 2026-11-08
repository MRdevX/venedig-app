---
id: 0007
title: Add a Large & old files pane and rename Unused apps to Applications
issues: []
status: accepted
date: 2026-11-08
supersedes: [DR-0004]
superseded_by: []
related: [DR-0005]
areas: [core, app, cli, remote]
---

# DR-0007: Add a Large & old files pane and rename Unused apps to Applications

> `JunkCategory` has seven panes, in this order: Developer, Caches, Applications, Downloads &
> installers, Large & old files, App leftovers, Logs & temporary. `largeFiles` holds big
> personal files nobody has opened in months, which are not junk an app made and so fit no
> other pane. `unusedApps` becomes `applications`, because the pane will list every
> third-party app with the stale ones first, not only unused ones. Everything DR-0004 says
> about placing rules by what a non-developer would call the files still holds. The case is
> encoded on the wire, so `RemoteProtocol.version` goes up with this change.

## Context

The plan to clean more than developer junk (orphaned app data, logs, crash reports, iOS
backups, old downloads, large files, app uninstall) needed a home for each new rule. All but
two fit the six panes of DR-0004:

- Files of 500 MB or more in Desktop, Documents and Movies that have not changed in 90 days
  are the user's own documents and videos. Calling them caches, downloads or leftovers would
  be false, and DR-0004 says to add a pane when a rule cannot honestly fit one.
- The uninstall work (DR-0008, next) lists every installed app with its data, and the stale
  ones are only the first rows. "Unused apps" would mislabel the rest.

`JunkCategory` is part of `Finding`, which the Mac sends to paired phones (DR-0005). An old
phone decoding `largeFiles` or `applications` would fail, so the protocol version must change
with the enum.

## Decision

- `JunkCategory` cases, in pane order: `developer`, `caches`, `applications`, `downloads`,
  `largeFiles`, `appLeftovers`, `logsAndTemp`.
- `largeFiles` ("Large & old files") holds only personal files picked by size and age. Its
  findings are `.review` and never preselected.
- `applications` ("Applications") holds installed apps. Its findings are never preselected.
- `RemoteProtocol.version` is bumped whenever a `JunkCategory` case is added, removed or
  renamed; the Mac refuses a phone on a different version.
- The rest of DR-0004 carries over unchanged: titles and summaries are written for someone
  who has never heard of the tool, rules pick a pane by what a non-developer would call the
  files, and a pane is added or renamed only by a superseding record.

## Consequences

- **Gains:** every planned rule has an honest pane; the Applications pane can show all apps
  without a misleading title.
- **Costs:** seven panes instead of six makes the overview busier; a phone and a Mac must be
  updated together.
- **Accepted risks:** settings or history keyed by the old `unusedApps` raw value read as
  unknown. No rule ever used it, so nothing real is stored under it.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| Put large files under Downloads & installers | Most of them never came from Downloads; the pane summary would lie |
| Put large files under Developer or Caches | They are personal documents, not rebuildable data |
| Keep `unusedApps` and only list stale apps | Uninstalling a recently used app is a real need and would have no pane |
| Decode unknown categories leniently on the phone instead of bumping the version | Hides the mismatch; the phone would draw a pane it has no text for |

## Implementation

- `Sources/VenedigModel/Model.swift` (`JunkCategory`)
- `Sources/VenedigRemote/RemoteMessage.swift` (`RemoteProtocol.version`)
- `Sources/VenedigCore/Rules/LargeOldFilesRule.swift` (first `largeFiles` rule)
- `App/Shared/Theme.swift` (symbol and tint per pane)

## Revisit when

- An eighth kind of file has no honest pane; then supersede this record.
- Users find seven panes too many on a small window; then merge by superseding, starting with
  the two smallest by typical bytes.
