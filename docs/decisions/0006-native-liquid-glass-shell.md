---
id: 0006
title: Require macOS 26 and iOS 26 and build a native Liquid Glass shell
issues: []
status: accepted
date: 2026-11-08
supersedes: []
superseded_by: []
related: [DR-0004, DR-0005]
areas: [app, mobile, tooling]
---

# DR-0006: Require macOS 26 and iOS 26 and build a native Liquid Glass shell

> The minimum is macOS 26 and iOS 26, so Liquid Glass APIs are called directly with no
> `#available` fallbacks. Both apps follow the system Light/Dark appearance; forced dark is
> gone and `Ink` holds adaptive brand colours (mint means safe, gold means needs a look).
> Glass sits only on the navigation and control layer (toolbar, sidebar, buttons, bars,
> sheets); content, including the six panes, uses semantic fills and never stacks glass on
> glass. The Mac shell uses a native unified toolbar and a `NavigationSplitView` sidebar in
> place of the custom header and pane rail. The overview keeps the byte-sized six-pane window
> from DR-0004, which stays binding.

## Context

A UI/UX audit of both apps on 2026-11-08 found the Mac window drawing its own header and
pane rail and both apps forcing `.preferredColorScheme(.dark)` (`App/Venedig/VenedigApp.swift`,
`App/VenedigMobile/VenedigMobileApp.swift`). That dark "Night Window" look was never a
decision record. On macOS 26 and iOS 26 the system draws toolbars, sidebars and controls in
Liquid Glass; a custom header looks foreign next to it and cannot pick up scroll-edge effects
or toolbar grouping.

The glass APIs the shell needs (`glassEffect`, `GlassEffectContainer`, `.glass` and
`.glassProminent` button styles, `ToolbarSpacer`, `safeAreaBar`, `scrollEdgeEffectStyle`,
`ConcentricRectangle`) were checked against the MacOSX27.2 SDK swiftinterface: each is marked
available from macOS 26 and iOS 26. The installed toolchain is Xcode 27.2 (27B52). Venedig is
a developer tool used on the builder's own machines and phones, all on 26 or later, so
raising the minimum drops no existing user.

Apple's guidance (HIG Materials; "Applying Liquid Glass to custom views") reserves glass for
the layer that floats above content and warns against glass on glass.

## Decision

- `Package.swift` declares `swift-tools-version: 6.2` and platforms `.macOS(.v26)`,
  `.iOS(.v26)`; `App/project.yml` sets deployment targets `26.0` for both. Code calls
  macOS 26 / iOS 26 APIs directly and adds no `#available` checks for them.
- Neither app sets `preferredColorScheme`; both follow the system appearance. `Ink` in
  `App/Shared/Theme.swift` defines adaptive brand colours that read in Light and Dark. Mint
  means safe to remove, gold means needs a look.
- Liquid Glass is applied only to navigation and controls: toolbar, sidebar, buttons, bars and
  sheets. Content surfaces, including the six panes, use semantic fills. Nothing with glass is
  placed on top of another glass surface.
- The Mac window uses a native unified toolbar and a `NavigationSplitView` sidebar. The custom
  header and pane rail are removed.
- The overview stays the byte-sized six-pane window of DR-0004.

## Consequences

- **Gains:** one look to maintain, drawn by the system; the app matches the OS in Light and
  Dark; toolbar, sidebar and scroll-edge behaviour come for free; no availability branches.
- **Costs:** the app no longer runs on macOS 15 or iOS 18; the brand palette must be designed
  twice (light and dark variants); the custom header and rail code is thrown away.
- **Accepted risks:** glass and adaptive colours lower contrast on some wallpapers or with
  Reduce Transparency off; if that happens, fall back to the system's solid control styles on
  the affected control rather than adding glass elsewhere.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| Keep macOS 15 / iOS 18 and gate glass behind `#available` | Two looks to build, test and keep in step, for users who do not exist. |
| Stay always dark | Ignores the user's system setting and fights the Light appearance of glass controls around it. |
| Glass everywhere, including the panes | Puts glass on glass and glass under content, which the HIG warns against, and hurts legibility of the byte sizes. |

## Implementation

- `Package.swift`, `App/project.yml`: deployment targets.
- `docs/stack.md`: versions, Liquid Glass links, glass-layer convention.
- `App/Shared/Theme.swift`, `App/Venedig/`, `App/VenedigMobile/`: appearance, toolbar and
  sidebar, in follow-up changes.

## Revisit when

- Venedig ships to people still on macOS 15 or iOS 18.
- Apple deprecates or reshapes the Liquid Glass APIs in a later SDK.
- Contrast or legibility testing shows the adaptive palette fails in one appearance.
