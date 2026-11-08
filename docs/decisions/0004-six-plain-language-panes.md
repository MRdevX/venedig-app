---
id: 0004
title: Group findings into six plain-language panes, not by tool
issues: []
status: superseded
date: 2026-10-30
supersedes: []
superseded_by: [DR-0007]
related: [DR-0003]
areas: [core, app, cli]
---

# DR-0004: Group findings into six plain-language panes, not by tool

> `JunkCategory` names what the junk *is* for the person reading it, not which tool made
> it: Developer, Caches, Unused apps, Downloads & installers, App leftovers, Logs & temporary.
> Every tool-specific rule (Xcode, simulators, Android, Gradle, worktrees, Docker, JetBrains)
> lives under Developer. The app draws one pane per category sized by what it holds, so a
> category with nothing found collapses instead of showing an empty section. New rules pick
> the pane by what a non-developer would call the files.

## Context

The first eight categories (Xcode, Simulators, Android, Package caches, Claude worktrees,
Build artifacts, Temporary files, App leftovers) described the 27 rules that existed on
2026-10-30, all of them developer tooling. Venedig is meant to clean any Mac, and planned
rules (unused apps, old downloads, orphaned app data, mail attachments) have no tool to name
them after. A sidebar of eight tool names also meant nothing to someone who does not know
what DerivedData is, and on a Mac without Xcode most sections were empty.

The UI chosen in the design round (the "Night Window" canvas) shows the scan as one window
divided into panes whose size follows the bytes found. That needs a small, stable set of
categories with a fixed order, and it needs every category to make sense when it is empty.

## Decision

- `JunkCategory` has exactly these cases, in this order, which is also the pane order:
  `developer`, `caches`, `unusedApps`, `downloads`, `appLeftovers`, `logsAndTemp`.
- Each case carries a `title` and a one-sentence `summary` written for someone who has never
  heard of the tool involved. Rules keep their own technical `explanation`.
- Rule placement follows the reader, not the file path: anything a non-developer Mac never
  has (build output, SDKs, simulators, IDE caches, agent runtimes, container images) is
  `developer`; data an app re-downloads on demand is `caches`; files left by an app that is
  gone or has updated is `appLeftovers`; `downloads` and `logsAndTemp` are literal.
- `unusedApps` exists with no rule yet. The pane is part of the product shape; the rule
  arrives when it is built and is never preselected.
- A category is added only when a rule cannot honestly fit an existing pane. Renaming or
  splitting one is a superseding record, since it changes what the CLI prints and what the
  app shows.

## Consequences

- **Gains:** the overview reads the same on a developer's Mac and on a family laptop; one
  pane absorbs all developer tooling instead of six sections; new rules need no new UI.
- **Costs:** the Developer pane is large and mixed on this project's own machines; the
  per-rule view inside the pane carries the detail the old sidebar used to.
- **Accepted risks:** some rules sit on a boundary (JetBrains caches are both caches and
  developer tooling). The rule is "would a non-developer Mac have this", and the summary
  text explains the pane, so a misfiled rule is a one-line fix, not a redesign.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| Keep tool-named categories and add new ones as rules arrive | Meaningless to most users, mostly empty on a non-developer Mac, unbounded growth |
| Two levels (generic pane, tool subgroup) in the model | Rules already carry `name` and `explanation`; a second enum would duplicate that knowledge |
| Group by risk only (safe, review, careful) | Loses the "what is this" question the panes answer; risk stays a per-finding attribute |

## Implementation

- `Sources/VenedigCore/Model/Model.swift` (`JunkCategory`)
- `Sources/VenedigCore/Rules/*.swift` (`category` on each rule)
- `Sources/venedig-cli/main.swift` (scan output grouped by pane)
- `App/Venedig/Views/` (one pane per category)

## Revisit when

- A rule needs a pane none of the six describes honestly; then add one here by superseding.
- Users ask for the tool-level grouping back; then a sub-grouping by rule inside a pane is
  the first thing to try, not a new category.
