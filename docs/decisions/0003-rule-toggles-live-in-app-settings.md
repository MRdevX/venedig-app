---
id: 0003
title: Rule toggles live in app settings, not in the engine
issues: []
status: accepted
date: 2026-10-30
supersedes: []
superseded_by: []
related: [DR-0001]
areas: [core, app, cli]
---

# DR-0003: Rule toggles live in app settings, not in the engine

> Which rules run is a preference of the app, stored in `UserDefaults` as a set of disabled
> rule ids and passed to `Scanner.events(ruleIDs:)`. The engine and the CLI always know the
> full `RuleCatalog`; the CLI runs every rule unless `--rule` narrows it. Findings of a rule
> that is turned off mid-session stay until the next scan.

## Context

With 27 rules, some users will never want a rule to run (browser caches on a machine where
first-load speed matters, Docker on a machine without Docker). The scanner already accepts a
subset of rule ids, so the only question was where the preference lives: in the engine
(a persisted config file both the app and the CLI read) or in the app alone.

## Decision

- `AppModel.disabledRules: Set<RuleID>` is persisted under the `disabledRules` key and is the
  single source of truth for the app. `enabledRuleIDs` is what `scan()` passes to the scanner.
- The engine has no notion of a disabled rule. `RuleCatalog.all` is the complete list and the
  CLI keeps running it in full; `venedig scan --rule a,b` remains the way to narrow a run.
- Turning a rule off does not remove findings already on screen; the next scan skips the rule.
- Settings shows every rule grouped by category with its explanation, so a toggle is a
  deliberate, informed choice.

## Consequences

- **Gains:** no config file format to version; the CLI stays stateless and predictable in
  scripts; a disabled rule costs nothing at scan time.
- **Costs:** the CLI and the app can disagree about what runs on the same Mac.
- **Accepted risks:** a user who disables a rule in the app and then runs the CLI sees
  findings they did not expect. The CLI output names the rule, so the surprise is explainable.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| Shared config file under `~/Library/Application Support/Venedig` read by engine and CLI | A second persisted format to maintain and migrate, for a preference only the app's users asked for |
| Per-rule `enabled` flag on `CleanupRule` | Rules are value types in a static catalog; mutable state there leaks UI concerns into the engine |
| Hide findings of a disabled rule immediately | Surprising while a scan is running and needs the rule id on every finding path; a rescan is explicit |

## Implementation

- `App/Venedig/AppModel.swift` (`disabledRules`, `enabledRuleIDs`, `rules(in:)`, `scan()`)
- `App/Venedig/Views/SettingsView.swift` (Rules tab)
- `Sources/VenedigCore/Scan/Scanner.swift` (`events(ruleIDs:)`, unchanged)

## Revisit when

- The CLI gains a config file for another reason (project roots, exclusions); then rule
  toggles move there too and this record is superseded.
