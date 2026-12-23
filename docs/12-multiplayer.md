# 12 — Peer-to-peer multiplayer

Status: the Wi-Fi / hotspot duel (M9-01 to M9-08) is implemented and ships in 1.0; it still needs the test on
physical devices (M9-12). Internet play (§2.2) and Bluetooth (§2.3) are design only. Decision record: ADR-012 in
[02-tech-stack.md](02-tech-stack.md). Work items: [backlog/M9-multiplayer.md](backlog/M9-multiplayer.md).

## 1. Scope

**Mode: Duel.** One human flies Blue, the other Red, on the test-flight arena used by Dogfight.
Tier 1 fighters (`DuelDef.validate()` demands equal role and tier), no AI fighters, no AA guns. First to 5 kills wins; after 5 minutes the higher score
wins, equal scores are a draw. A crash without a killer gives no point. Respawn after the normal delay.
These numbers are balance data (`content/multiplayer/duel.tres`), not code.

**Not in scope:** more than two players, co-op campaign, spectators, join in progress, chat, player names,
accounts, matchmaking, rankings. Duel never reads or writes campaign saves, credits or upgrades.

Why Duel first: it needs two replicated aircraft and no replicated AI, ground battle, triggers or mission
state. Co-op missions would need all of these and are a separate decision after M9.

## 2. Links

| Link | Discovery | Transport | Needs | Order |
|------|-----------|-----------|-------|-------|
| Wi-Fi / LAN, including a phone hotspot | Unicast probe of the local /24, or the address code | ENet over UDP (in the engine) | No server, no plugin | 1 |
| Internet | 6-character room code | WebRTC data channels (`webrtc-native`, GDExtension) | Signalling service, STUN; TURN for some networks | 2 |
| Bluetooth | BLE advertising of the game service | BLE L2CAP channel | One native plugin for Android, one for iOS | 3 |

A phone hotspot is a LAN: two players without a router can already play on link 1. Bluetooth therefore adds
convenience, not a new situation, and comes last because it has the highest cost and risk.

### 2.1 LAN

- Game port: UDP 47620. The host binds it, or the next free port up to 47623.
- **Discovery uses unicast, not broadcast.** iOS requires the managed entitlement
  `com.apple.developer.networking.multicast` to send or receive broadcast and multicast; unicast needs only the
  Local Network permission ([TN3179][tn3179]). The guest sends one 24-byte probe to each address of its own /24
  (at most 254 per sweep, spread over 1 s, repeated every 3 s while the Join screen is open). A host answers a
  valid probe with protocol version, build id, content hash, game port, state and call sign. The reply is as long
  as the probe, so a host cannot be used to amplify traffic, and it repeats the guest's random nonce. Only private
  IPv4 ranges are swept. With several local networks each sweep covers the next one.
- Discovery has its own port, UDP 47619, because ENet owns the game socket. If another program holds that port, the
  host is still reachable by address code.
- Mobile-data, VPN and container interfaces are skipped by name (`LanAddress.FOREIGN_INTERFACES`), because carriers
  use private addresses too. This is a heuristic: names on real phones must be checked in the device test.
- **Address code** for networks where the sweep fails (subnet larger than /24, several interfaces): the host shows
  its private IPv4 address and port as a code `XXX-XXXX` (Crockford base 32: 27 bits address and port, 8 bits CRC),
  and the guest types it in. Every single wrong character is rejected.
- Client isolation on guest or hotel Wi-Fi blocks all peer traffic. The game cannot work around it; the Join
  screen says so and suggests a phone hotspot.

### 2.2 Internet

- WebRTC gives ICE hole punching, DTLS encryption, and unreliable and reliable channels. `webrtc-native` 1.2.2
  ships binaries for Linux x86_64, Android arm64/x86_64, iOS arm64 and the x86_64 simulator (archive inspected
  2026-12-23). It adds about 3.4 MB on Android arm64 and 4.3 MB on Linux before compression.
- Two peers cannot find each other without a third party. A small **signalling service** pairs two peers by room
  code and relays SDP and ICE messages, then drops out; game traffic never passes through it. Contract: a room lives
  10 minutes at most, in memory only; two members; message size and rate limits; no logs of addresses or SDP.
- Symmetric NAT and some mobile carriers defeat hole punching. Those pairs need a **TURN** relay, which carries all
  traffic and costs money. The share of failing pairs is unknown for our players: measure it in M9-09 before
  deciding on TURN. Until then the game reports "direct connection not possible" and suggests LAN or a hotspot.
- With a direct connection each player learns the other's IP address. The Internet screen must say this before
  the first connection.
- Hosting, domain and running cost of the service are an owner decision, required before M9-09 ships.

### 2.3 Bluetooth

- Android and iOS have no common high-level Bluetooth game API, and iOS apps cannot use Bluetooth Classic with
  arbitrary devices. The common denominator is Bluetooth LE: the host advertises a service UUID and publishes an
  L2CAP channel (Android API 29+, iOS 11+); the guest scans and connects.
- L2CAP is a reliable ordered stream. A lost radio packet delays everything after it, so the session must tolerate
  bursts; the sender drops stale snapshots instead of queueing them.
- Measured latency on real phone pairs decides whether this ships (gate in M9-10): p95 round trip ≤ 120 ms and no
  gap above 500 ms in a 5-minute duel. If it fails, the link is dropped and the hotspot path stays.
- Linux is excluded. Emulators and simulators cannot test it; two physical phones are required.

### 2.4 Choosing the connection

- The choice belongs on the multiplayer home page, not in the general settings: it is only needed there, and the
  campaign never uses it. Wi-Fi is selected. Bluetooth is shown as an inactive button until M9-11 (owner
  decision, 2026-12-23); if the latency gate of M9-10 fails, the button is removed.
- The issue that ships the second link (M9-09 or M9-11) activates its button and stores the last choice in
  `Settings`. The choice only selects a `NetTransport`.
- Store risk: App Review can object to visible features that do not work yet. The review notes (§8) must name the button;
  removing it is one entry in `MultiplayerScreen._link_row()`.
- **Android Wi-Fi Direct** (`WifiP2pManager`) is not used: iOS has no counterpart, so it cannot connect the two
  platforms, and it adds a Java plugin and the nearby-devices permission. A phone hotspot covers the case without a
  router on both platforms with the code we have.
- **Bluetooth Classic (RFCOMM)** is not used for the reason in §2.3.

## 3. Authority model

**Host-authoritative simulation with guest prediction.** The host runs the real duel. The guest sends its
`ControlIntent` stream and receives snapshots and events.

| Option | Assessment |
|--------|------------|
| **Host-authoritative, guest predicts (chosen)** | One truth for HP, kills and score. Survives packet loss. Different CPU types are harmless. The host has a small latency advantage. |
| Deterministic lockstep | Lowest traffic, and the repository has recorded replays with hashes. Rejected: those hashes are a regression check "on one engine build and platform" ([09-testing-qa.md](09-testing-qa.md) §2). `FlightModel` uses `sin`, `cos`, `atan2` and `exp`, whose last bits can differ between math libraries (glibc, Android, Apple) and CPUs. One differing bit splits the match, and every late packet stalls both players. |
| Rollback | Best feel at high latency. Rejected for now: all pools, launchers and RNG streams would need cheap save and restore. |

Determinism is still used: a recorded pair of intent streams replays a duel in tests on one platform.

### 3.1 Tick flow

- Both sides simulate at 60 Hz. The guest sends one input packet per tick; each repeats the last 8 ticks, so seven
  lost packets in a row lose no input. (30 Hz was measured first: two losses in a row emptied the buffer a few times
  per match and moved the own aircraft by more than 3 m.)
- The match starts to move on the host when 4 guest ticks are buffered, so host tick 1 already uses guest tick 1.
- The host reads guest input through `NetInputSource` (an `InputSource`), a jitter buffer that consumes one guest tick
  per host tick. When the next tick is missing, the last steering is repeated, nothing is consumed and the buffer
  becomes one tick deeper; after 15 missing ticks input is neutral. A buffer that stays deeper than needed for 3 s
  drops one tick, and more than 12 spare ticks are cut to 6 at once. Button presses in dropped ticks are kept.
- The host sends a snapshot at 20 Hz: host tick, last guest tick applied, and per aircraft position, heading, speed,
  band, target band, transition, HP, ammunition, flares, life number, steering and gun activity. A new life number is
  a respawn. Deaths with the new score, missile launches, flares and match end are reliable events.
- The guest steps its own aircraft immediately. On a snapshot it restores the acknowledged state and replays its
  unacknowledged intents through `FlightModel`. Errors below 3 m are blended over 100 ms; larger ones snap.
- The remote aircraft continues from its last known state and steering up to the guest's present, so the guest aims at
  what the host will evaluate. It is corrected in the same way, but snaps only from 30 m: the opponent's next
  move cannot be predicted (up to 25 m measured at 167 ms round trip).
- Shots on the guest are drawn locally but remove no HP: only the host applies damage. Missiles and flares appear on
  the guest when the host's event arrives.

### 3.2 Invariants

1. Only the host changes HP, score, lives and match state. The guest applies them from snapshots and events.
2. `apply(snapshot)` is idempotent, and a snapshot older than the newest one applied is ignored.
3. An event has a sequence number and is applied exactly once, in order.
4. No packet can cause an allocation or loop larger than its fixed limit.
5. Gameplay modules do not know which transport is used, and `src/net/` never reads input devices.
6. Without an open multiplayer screen the game opens no socket.

### 3.3 Budgets

| Quantity | Budget |
|----------|--------|
| Payload | ≤ 200 bytes per packet, ≤ 5 KB/s in each direction |
| Playable round trip | ≤ 150 ms; the HUD shows a warning above it |
| CPU for encode, decode and replay | ≤ 0.5 ms per frame at 150 ms round trip (MEDIUM tier) |
| Loss tolerance | 5 % random loss without a visible snap of the own aircraft |

## 4. Protocol and interfaces

```gdscript
class_name NetTransport extends RefCounted
signal connected
signal disconnected(reason: StringName)
signal packet_received(channel: Channel, bytes: PackedByteArray)
func poll() -> void                                       # once per physics tick
func send(channel: Channel, bytes: PackedByteArray) -> Error  # UNRELIABLE or RELIABLE
func close(reason: StringName) -> void
func is_link_up() -> bool
func round_trip_ms() -> float
```

Implementations: `LoopbackTransport` (tests: seeded delay, jitter, loss, duplication, reordering),
`EnetTransport`, `WebRtcTransport`, `BluetoothTransport`.

New module `src/net/` holds transports, codec, discovery and session. It may use `core/`, `data/`, `input/`,
`flight/`, `combat/` and `mission/`; none of them may use `src/net/`. The UI talks to the session through
signals and command methods. `tools/check_architecture.py` gets this rule in M9-02.

Packets are fixed-layout little-endian binary written with `StreamPeerBuffer`: magic, protocol version, type,
session token, body (`NetCodec`, `NetMessage`). Input and snapshots are ordered by tick, events by sequence number.
Steering is sent as 8-bit steps, so the guest simulates the quantised intent (`NetMessage.InputFrame.quantize`), not
the raw one. `var_to_bytes` with objects, RPC and `MultiplayerSynchronizer` are not used: a hostile peer must
never reach object decoding, and the layout must stay testable byte by byte.

**Screens** (`src/ui/multiplayer/`, M9-06): `MultiplayerScreen` shows one page at a time (home, hosting, join, code,
connecting, lobby, result, error) and owns the `DuelGame`; `DuelLink` opens and closes the sockets, so none is open
on the home and error pages; `DuelHud` reuses the mission HUD components. The menu over a running match only takes
the controls away.

**Identity** (`DuelIdentity`): build id = hash of the game version; content hash = hash of every value that
`duel.tres` reaches, taken from the loaded resources because an export changes the file format. Engine resources
(models, map scene, sounds) count by path only. The call sign is a random index into a fixed list.

**Handshake:** `HELLO` (protocol version, build id, content hash) → `WELCOME` (match seed, session token) → `READY`
from both → `START` (side of the guest). After the match end both sides send `READY` again for a rematch; the sides
swap and every `START` moves to the next token, so late packets of the previous match are ignored. A version or content hash mismatch ends with a clear message, never a partial match.

## 5. Failure modes

| Failure | Detection | Handling |
|---------|-----------|----------|
| Peer silent | No packet for 1 s | "Connection problem" banner; the simulation continues |
| Peer lost | No packet for 5 s, or disconnect | Match ends without a winner; back to the lobby |
| App in background | `NOTIFICATION_APPLICATION_PAUSED` | Send `BYE`, end the match. A duel cannot pause |
| Permission denied | Send errors, or an empty sweep on iOS | Screen explains the setting and offers the address code |
| Malformed or oversized packet | Length, range and finite-number checks in the codec | Drop and count; disconnect after 20 in 10 s |
| Third party sends packets | Unknown address or session token | Ignore |
| Manipulated guest | Host clamps every intent (`sanitize()`) | Guest can only send legal input |
| Manipulated host | Not detectable in a peer-to-peer game | Accepted: friendly matches, no rankings or rewards |
| Version mismatch | Handshake | Message naming the older side when the protocol versions differ; otherwise both are asked to update |
| No local network, or no free port | `DuelLink` before opening | Error page with the next step |

Every row ends on the error page of `MultiplayerScreen` with "host again" or "search again" and a way back; the
text per reason is `MultiplayerScreen.ERROR_KEYS`, and a test checks that each one exists.

LAN traffic is not encrypted. It contains control inputs and aircraft state only. Internet traffic uses DTLS.

## 6. Permissions and store answers

The LAN column is in place since M9-07: `tests/tools/test_store_privacy.py` pins the Android permission list, keeps
network classes in `src/net/` and allows only `src/ui/multiplayer/` to open a link. The iOS prompt is English in
the export preset and translated in `packaging/ios/<language>.lproj/`, which `addons/ios_info_strings` adds to the app.
The other two columns are plans.

| Item | LAN | Internet | Bluetooth |
|------|-----|----------|-----------|
| Android manifest | `INTERNET` | `INTERNET` | `BLUETOOTH_SCAN` (never for location), `BLUETOOTH_CONNECT`, `BLUETOOTH_ADVERTISE` |
| Android runtime prompt | None at target SDK 36. From 37: `ACCESS_LOCAL_NETWORK` ([Android docs][android-lan]) | None | Nearby devices |
| iOS `Info.plist` | `NSLocalNetworkUsageDescription`, translated | — | `NSBluetoothAlwaysUsageDescription`, translated |
| Linux Flatpak | `--share=network` | Same | Excluded |
| Data leaving the device | To the other player only | Also to the signalling and STUN servers | To the other player only |

- Google Play defines collecting as transmitting data off the device, and exempts transfers based on a specific
  user action where the user expects them ([Data safety][play-safety]). Our reading: a LAN duel sends no user data
  type from the form, so the answer can stay "no data collected". Signalling handles IP addresses, so the
  Internet link needs a new assessment. Both readings must be confirmed when the forms are filled in.
- The privacy policy, terms and store texts say that the campaign is offline and that network use starts only when
  the player opens Multiplayer (docs/store/).
- IARC and App Store questionnaires ask whether users interact. Answer yes for multiplayer; there is no chat and no
  user content, because call signs come from a fixed list.
- ADR-011 is unchanged in substance: no crash or usage reporting, even though the `INTERNET` permission exists.

## 7. Verification

| Level | Evidence |
|-------|----------|
| Unit | Codec round trip, truncation at every byte, random bytes (seeded), sequence wrap, jitter buffer |
| Integration | Two sessions in one process over `LoopbackTransport`: equal score and HP after 120 s at 0, 80 and 150 ms delay, with 0 and 5 % loss |
| Process | `tools/duel_probe.py` (CI): two headless games on 127.0.0.1 play a duel and a rematch with AI pilots over ENet; winner, score, sides, packet size, bytes per second and script errors are checked |
| Device | Two physical devices per platform pair (Android–Android, Android–iOS, iOS–iOS, Linux–Android): LAN, hotspot, permission denied, app in background |

The iOS simulator does not implement the local network permission, so that row needs a physical iPhone.

## 8. Risks

| Risk | Mitigation |
|------|------------|
| Android 17 permission becomes mandatory when the target SDK rises to 37 | Stay on 36 while Play accepts it; M9-07 isolates the check behind one function |
| Store reviewers cannot test a two-player mode | Review notes with steps for two devices and a video |
| Host advantage at high latency | Shown round trip; hosts alternate on rematch; revisit rollback only with playtest evidence |
| Bluetooth effort without benefit | Measured gate before UI work (M9-10) |

[tn3179]: https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy
[android-lan]: https://developer.android.com/privacy-and-security/local-network-permission
[play-safety]: https://support.google.com/googleplay/android-developer/answer/10787469
