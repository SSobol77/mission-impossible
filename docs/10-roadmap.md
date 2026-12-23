# 10 — Roadmap and Milestones

Milestones are sequential gates. Each has an **exit criterion that can be demonstrated**, not a date.
Sizes: S ≤ 0.5 day, M ≤ 2 days, L ≤ 5 days (single developer + AI assistant).

| ID | Milestone | Exit criterion (demo) | Issues |
|----|-----------|----------------------|--------|
| M0 | Foundation | Empty Godot 4.8 project builds in CI; lint, tests, Linux export artifact green | [M0](backlog/M0-foundation.md) |
| M1 | Flight prototype | Fly a fighter on a test map with touch (on the Android Studio emulator), gamepad and keyboard; band switching; camera feels good | [M1](backlog/M1-flight.md) |
| M2 | Combat core | Shoot down AI fighters and destroy AA guns; take damage, die, respawn in sandbox | [M2](backlog/M2-combat.md) |
| M3 | Missions & vertical slice | Tutorial + M01 + M02 playable start-to-results on Linux and Android | [M3](backlog/M3-missions.md) |
| M4 | Roles & ground war | Scout, fighter, bomber fully playable; ground battle with capture points; allied AI wingmen | [M4](backlog/M4-roles-ground.md) |
| M5 | Campaign & progression (Act I) | Full Act I (M00–M05) with campaign map, saves, credits, upgrades, unlocks | [M5](backlog/M5-campaign.md) |
| M6 | Mobile platforms & performance | Android AAB + iOS IPA builds in CI; budgets met on the reference emulator AVDs (physical device check before release); quality tiers | [M6](backlog/M6-mobile-perf.md) |
| M7 | Content complete | Acts II–IV (M06–M20), audio, VFX, EN/PL/RU/zh-Hans JSON localisation, accessibility | [M7](backlog/M7-content.md) |
| M8 | Release candidate | Flatpak + store builds, QA matrix passed, store listings ready | [M8](backlog/M8-release.md) |
| M9 | Peer-to-peer multiplayer | An Android phone and an iPhone finish a duel over Wi-Fi with the same result on both screens | [M9](backlog/M9-multiplayer.md) |

## Dependency graph

```
M0 → M1 → M2 → M3 → M4 → M5 → M7 → M8
            └──────────→ M6 ──────┘
```
M9 (multiplayer) builds on M2 (Dogfight) and does not depend on open M8 issues. The Wi-Fi duel (M9-01 to M9-08) ships in 1.0
(owner decision, 2026-12-23); Internet play (M9-09) is built and waits for the deployment of its service; Bluetooth (M9-10, M9-11) comes later. M9-12 is the device test.
M6 can start after M3 (vertical slice exists) and runs in parallel with M4/M5.
An Android debug build is already part of M1 to de-risk touch controls early.

## Labels

| Group | Labels |
|-------|--------|
| Type | `type:feature`, `type:tech`, `type:content`, `type:docs`, `type:test`, `type:bug` |
| Area | `area:core`, `area:flight`, `area:combat`, `area:ai`, `area:mission`, `area:campaign`, `area:ui`, `area:input`, `area:audio`, `area:art`, `area:platform`, `area:ci` |
| Priority | `prio:P0` (blocks milestone), `prio:P1` (should), `prio:P2` (nice) |
| Size | `size:S`, `size:M`, `size:L` |

## Definition of Done (every issue)

1. Acceptance criteria in the issue are met and demonstrated (screenshot/video for visual work).
2. Typed GDScript, lint clean, no new warnings.
3. Tests added for logic (unit/integration) or a documented reason why not.
4. CI green.
5. Docs updated if a contract, data format or behaviour changed.
6. Implementation run recorded in `docs/development/implementation_index.sqlite3` (`tools/impl_index.py run-finish`), `tools/impl_index.py check` passes.
