---
id: 0005
title: iPhone and iPad control the Mac over the local network
issues: []
status: accepted
date: 2026-11-01
supersedes: []
superseded_by: []
related: [DR-0001, DR-0002, DR-0004]
areas: [core, app, mobile]
---

# DR-0005: iPhone and iPad control the Mac over the local network

> The iPhone and iPad app is a remote for Venedig on a Mac, not a cleaner of its own device. It
> finds Macs over Bonjour (`_venedig._tcp`), pairs once with a 6-digit code shown on the Mac,
> and talks over TLS with pre-shared keys (ECDHE-PSK, TLS 1.2) using length-prefixed JSON frames.
> The Mac's `AppModel` is the only source of truth: the phone sends commands and mirrors the
> state it is sent. The Mac only listens while "Allow control from iPhone and iPad" is on, and
> that setting is off by default. Value types both sides need live in `VenedigModel`, the wire
> in `VenedigRemote`. `VenedigCore` stays macOS-only.

## Context

Running Venedig on iPhone and iPad was requested on 2026-11-01. iOS sandboxes every app, so on
the device itself an app cannot read other apps' caches, run `xcrun`, `brew`, `docker` or `git`,
list processes with `sysctl`, or use the Trash. None of the 27 rules can run there, and
`VenedigCore` does not compile for iOS (`Shell` uses `Process`). The disk that fills up is the
Mac's (DR-0001: 144 GB of DerivedData on a 460 GB disk), so the useful thing a phone can do is
show that space and start the clean.

Personal and TestFlight distribution is the target. App Store review is not a constraint yet.

Measured while building the transport: a Bonjour endpoint resolves to several addresses, and
when one fails its TLS handshake (`unknown PSK identity`) the others can stall without the
connection ever failing, so connections give up when the handshake is not done within 8 seconds.
Also measured: Network.framework's TLS-PSK handshake reaches `ready` on
loopback, but adding `NWProtocolWebSocket` on top of it fails with `ECONNABORTED` before the
upgrade, so frames are a 4-byte big-endian length followed by JSON. One `NWListener` set up with
both the pairing key and the long-term key accepts a client holding either one
(`Tests/VenedigRemoteTests`).

## Decision

- **Roles.** The Mac app runs `RemoteHost`. It applies phone commands through the same
  `AppModel` methods its own buttons use, so remote cleaning follows DR-0002 (Trash by default,
  undo log) and the six panes of DR-0004 unchanged. The phone keeps no state of its own beyond
  what the Mac last sent.
- **Discovery.** Only on the same network, through Bonjour. The TXT record carries a stable Mac
  ID, the protocol version, whether pairing is open, and the first 8 bytes of the SHA-256 of the
  host key. That fingerprint tells a phone the Mac has forgotten it without a failed handshake.
  No relay, no account, no cloud.
- **Pairing.** The Mac shows a random 6-digit code. Both sides derive a PSK from it with
  HMAC-SHA256 under the identity `venedig-pair`. Once paired, the Mac sends a random 256-bit host
  key, which the phone stores in its Keychain under the Mac's ID. TLS does not report which
  pre-shared key a connection used, so the phone says so in its `hello` (`pairing: true`). That
  is safe because only a holder of either key gets that far. Every later connection uses the
  host key under the identity `venedig-host`. The code key is accepted only while the pairing
  sheet is open. "Forget paired devices" rotates the host key, so every phone has to pair again.
- **Cipher.** `TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256`, pinned to TLS 1.2, which is the
  highest version Network.framework offers PSK suites on. ECDHE means a captured pairing
  handshake cannot be tested offline against the million possible codes.
- **Boundary.** The Mac checks every command: unknown finding IDs are dropped, a selection of
  more than one finding never selects a `.destructive` one, and `clean` is refused unless the
  Mac could clean right now in the mode the phone showed. A `hello` with a different protocol
  version is answered with `refused` and the connection closes.
- **Panes.** The Mac sends one `PaneSummary` per category, and both apps draw their panes from
  it. Pane state is worked out in one place.
- **Scope of the phone.** Scan, choose, clean, Done, and empty the Trash. Undo history, Reveal in
  Finder, rule toggles, excluded paths and project roots stay on the Mac.

## Consequences

- **Gains:** the engine and rules are untouched; no server to run or pay for; the phone shows
  exactly what the Mac window shows; a clean started from the phone is as recoverable as one
  started on the Mac.
- **Costs:** the Mac app has to be open and awake on the same network; the phone cannot do
  anything on its own; two app targets and a shared UI folder to keep in step.
- **Accepted risks:** a 6-digit code can be guessed online. The Mac closes the pairing window
  after three failed handshakes and shows a new code. Network.framework may drop PSK suites; if
  that happens, the transport moves to the `NetworkConnection` API's TLS 1.3 PSK support.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| On-device cleaner only | None of the 27 rules can run inside the iOS sandbox; the space to free is on the Mac |
| CloudKit relay (works away from home) | Needs iCloud on both sides, slow round-trips for live scan progress, and the Mac still has to be awake; same Wi-Fi covers the use |
| WebSocket over TLS-PSK | Fails with `ECONNABORTED` in Network.framework on 2026-11-01; length-prefixed frames need no extra layer |
| Self-signed certificates with pinning | More moving parts (keys, certificates, trust evaluation) for the same result as PSK on a two-party link |
| Phone keeps its own selection | Two selections to reconcile at clean time; mirroring the Mac's keeps one truth |

## Implementation

- `Sources/VenedigModel/Model.swift`
- `Sources/VenedigRemote/` (`RemoteMessage`, `RemoteKey`, `RemoteConnection`, `RemoteListener`,
  `RemoteBrowser`, `KeyStore`)
- `Tests/VenedigRemoteTests/RemoteTests.swift`
- `App/Venedig/Remote/` (Mac host and pairing), `App/VenedigMobile/` (iOS app),
  `App/Shared/` (views both apps draw)

## Revisit when

- Remote control away from home is requested; then CloudKit or a relay supersedes the
  discovery section.
- On-device cleaning on iPhone (Photos, picked folders) is built; its findings need a place
  that DR-0004's six panes do not give them.
- Distribution moves to the App Store.
