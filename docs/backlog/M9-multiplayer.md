# M9 — Peer-to-Peer Multiplayer
milestone: M9 — Peer-to-Peer Multiplayer
description: 1v1 duel between two devices without a game server: Wi-Fi/LAN first, then Internet, then Bluetooth. Exit: an Android phone and an iPhone finish a duel over Wi-Fi with the same result on both screens.

## [M9-01] Multiplayer design and ADR-012
labels: type:docs, area:core, prio:P0, size:S
depends: —

**Scope:** `docs/12-multiplayer.md`: mode, authority model, links, protocol, failure modes, permissions, verification. ADR-012 in `docs/02-tech-stack.md`.

**Acceptance criteria**
- [x] Design document and ADR-012 merged; M9 issues created from this backlog.

## [M9-02] Packet codec, transport interface and loopback transport
labels: type:tech, area:core, prio:P0, size:M
depends: M9-01

**Scope:** `src/net/`: `NetTransport`, `LoopbackTransport` with seeded delay, jitter, loss, duplication and reordering, and the binary codec for all packet types (docs/12 §4). Architecture rule for `src/net/`.

**Acceptance criteria**
- [x] Round-trip tests for every packet type; truncated and random input never crashes or allocates beyond the fixed limits.
- [x] `tools/check_architecture.py` fails when a gameplay module uses `src/net/`.

## [M9-03] ENet LAN transport, host discovery and address code
labels: type:feature, area:core, prio:P0, size:M
depends: M9-02

**Scope:** `EnetTransport`, unicast /24 discovery without broadcast or multicast, address code as fallback (docs/12 §2.1).

**Acceptance criteria**
- [x] Two processes on one machine find each other and exchange packets on both channels.
- [x] Discovery sends only to private IPv4 addresses, at most 254 probes per sweep, and stops when the screen closes.
- [x] Address code round trip covers all private ranges and rejects typing errors.

## [M9-04] Host-authoritative duel session with guest prediction
labels: type:feature, area:mission, prio:P0, size:L
depends: M9-02

**Scope:** `NetInputSource` with jitter buffer, snapshots, reliable events, prediction and reconciliation, damage on the host only (docs/12 §3).

**Acceptance criteria**
- [x] Loopback test, 120 s: equal score, HP and life number on both sides at 0, 80 and 150 ms delay with 0 and 5 % loss.
- [x] At 80 ms and 5 % loss the guest's own aircraft never snaps (correction below 3 m).
- [x] Single-player Dogfight and mission replay hashes unchanged.

## [M9-05] Duel rules and match flow
labels: type:feature, area:mission, prio:P0, size:M
depends: M9-04

**Scope:** `DuelDef` in `content/multiplayer/duel.tres` (score limit, time limit, spawns, aircraft), score, draw, match end, rematch with swapped host side.

**Acceptance criteria**
- [x] Match ends at the score limit or the time limit with the same result on both sides; draw handled.
- [x] Campaign saves, credits and upgrades are untouched by a duel (test).

## [M9-06] Multiplayer screens: host, join, lobby, duel HUD
labels: type:feature, area:ui, prio:P0, size:M
depends: M9-03, M9-05

**Scope:** Behind the main-menu Multiplayer entry: Host, Join (found games, address code), lobby with ready state, duel score and latency on the HUD, result and rematch, and all error states of docs/12 §5.

**Acceptance criteria**
- [x] Complete flow works with touch, gamepad and keyboard; texts in all four languages; layout audit passes.
- [x] Every failure in docs/12 §5 leads to a screen with a next step, never to a frozen match.

## [M9-07] Network permissions, privacy documents and store answers
labels: type:tech, area:platform, prio:P0, size:M
depends: M9-03

**Scope:** Android `INTERNET`, iOS `NSLocalNetworkUsageDescription`, Flatpak `--share=network`; privacy policy, terms, store texts, data-safety and age-rating answers; `tests/tools/test_store_privacy.py` enforces the new facts (docs/12 §6).

**Acceptance criteria**
- [x] The release requests exactly the listed permissions; network classes are allowed only in `src/net/`.
- [x] No socket is open outside the multiplayer screens (test).
- [x] No store document still claims that the game has no network access.

## [M9-08] Two-process duel probe in CI
labels: type:test, area:ci, prio:P1, size:S
depends: M9-05, M9-03

**Scope:** Two headless games on 127.0.0.1 play an autopilot duel over ENet and compare their result reports.

**Acceptance criteria**
- [x] CI fails on a differing result, a script error, a timeout or a payload above the budget.

## [M9-09] Internet play: room codes, signalling service, WebRTC
labels: type:feature, area:core, prio:P1, size:L
depends: M9-06, M9-07

**Scope:** `WebRtcTransport` with the pinned `webrtc-native` extension, signalling service (docs/12 §2.2), room-code screens, IP address notice. Owner decision needed first: hosting and running cost of the service. On the multiplayer home page the player selects the connection; the last choice is stored (docs/12 §2.4).

**Acceptance criteria**
- [ ] Two devices on different networks finish a duel by room code; traffic is encrypted.
- [x] The service stores nothing after a room closes and enforces its size and rate limits (tests).
- [ ] Connection success measured over Wi-Fi and mobile networks; TURN decision recorded in ADR-012.

## [M9-10] Bluetooth latency spike (Android and iOS)
labels: type:tech, area:platform, prio:P2, size:M
depends: M9-04

**Scope:** Minimal BLE L2CAP plugins for Android and iOS that exchange duel-sized packets. Go or no-go by the gate in docs/12 §2.3. Needs two physical phones.

**Acceptance criteria**
- [ ] Round-trip and gap measurements for Android–Android, Android–iOS and iOS–iOS; decision recorded in ADR-012.

## [M9-11] Bluetooth play
labels: type:feature, area:platform, prio:P2, size:L
depends: M9-10, M9-06, M9-07

**Scope:** Production plugins, `BluetoothTransport`, pairing screens, entry in the connection selector (docs/12 §2.4), permissions. Only if M9-10 passes its gate; otherwise closed as not planned.

**Acceptance criteria**
- [ ] A duel over Bluetooth finishes on every phone pair of M9-10 with both radios' permissions granted, and denial is handled.

## [M9-12] Multiplayer device matrix
labels: type:test, area:platform, prio:P0, size:M
depends: M9-06, M9-07, M9-08

**Acceptance criteria**
- [ ] Device rows of docs/12 §7 executed on physical devices; results in `docs/qa/`; zero open P0/P1 bugs.

## [M9-13] The host chooses side and map
labels: type:feature, area:gameplay, prio:P1, size:M
depends: M8-33

**Scope:** Owner request: a player chooses to fly for Red or Blue at the start; in a network duel the host decides. The maps of
the Dogfight are also available in the duel.

**Acceptance criteria**
- [x] The host chooses Blue or Red and the map before opening the game; both are remembered.
- [x] The guest sees the host's choice in the lobby and gets the other side; a rematch keeps the sides.
- [x] Duels run on Border Fields, Green Plateau and Death Valley; hills carry aircraft and stop rounds and missiles on both devices.
- [x] Devices with different protocol versions refuse the connection with the existing message.
- [x] The Dogfight setup offers the same choice of side.

## [M9-14] Pictures of the maps when a duel is set up
labels: type:feature, area:ui, prio:P1, size:S
depends: M9-13

**Scope:** Owner request: map names alone are not enough for the choice. Every map button shows a picture of the map.

**Acceptance criteria**
- [x] The page "New duel" shows a picture and the name on every map button; the chosen one is marked.
- [x] The pictures show the landscape of the map (`tools/gen_map_pictures.tscn`); the Dogfight setup uses the same ones.
- [x] No overlap or cut text on the screen shapes and languages of the layout probe.
