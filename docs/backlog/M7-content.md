# M7 — Content Complete
milestone: M7 — Content Complete
description: Acts II–IV (M06–M20), biomes, weather and night, music and voice/radio, JSON localisation EN/PL/RU/zh-Hans, accessibility. Exit: full campaign playable, all missions validated and smoke-tested.

## [M7-01] Biome kits: Iron Valley, Ash Coast, Red Citadel
labels: type:content, area:art, prio:P0, size:L
depends: M1-07

**Acceptance criteria**
- [ ] Each biome: terrain material set, 15+ props, ≥ 1 landmark; within asset budgets.

## [M7-02] Weather and night lighting
labels: type:feature, area:mission, prio:P1, size:M
depends: M3-01

**Scope:** Wind (lateral drift force in FlightModel, affects bombs), reduced visibility (fog + radar range reduction), night preset (lighting + tracer emphasis). Controlled by `MissionDef` / triggers.

**Acceptance criteria**
- [x] Wind affects bomb impact consistently with bomb-sight preview (integration test).

## [M7-03] Act II missions M06–M10
labels: type:content, area:mission, prio:P0, size:L
depends: M5-05, M7-01

**Acceptance criteria**
- [x] 5 missions per `docs/05-campaign-missions.md` §3, validated, smoke tests, playtest notes.

## [M7-04] Act III missions M11–M15
labels: type:content, area:mission, prio:P0, size:L
depends: M7-03, M4-05

**Acceptance criteria**
- [x] 5 missions validated, smoke-tested; SAM introduction mission teaches radar dependency.

## [M7-05] Act IV missions M16–M20 incl. multi-stage finale
labels: type:content, area:mission, prio:P0, size:L
depends: M7-04

**Scope:** Finale supports mid-mission aircraft swap at a friendly airfield (land → hangar overlay → take off).

**Acceptance criteria**
- [x] Campaign end sequence and credits; finale smoke test covers all stages.

## [M7-06] Music system and soundtrack
labels: type:content, area:audio, prio:P1, size:M
depends: M3-06

**Scope:** Stem-based music with intensity parameter (combat proximity, locks, objective urgency); menu theme; act themes. Licensed or commissioned tracks recorded in `ASSETS_LICENSES.md`.

**Acceptance criteria**
- [x] No audible gaps on stem crossfade; audio buses: Master, Music, SFX, Voice with settings sliders.

## [M7-07] Radio chatter and subtitles
labels: type:content, area:audio, prio:P2, size:M
depends: M3-06

**Acceptance criteria**
- [x] Every voice line has a subtitle key; subtitles toggle works.

## [M7-08] JSON localisation and main menu language switcher (EN, PL, RU, zh-Hans)
labels: type:feature, area:ui, prio:P0, size:M
depends: M5-09

**Scope** — Replace the CSV translation source with one UTF-8 JSON file per locale. Cover all interface text, missions, prompts, Help, Credits and radio subtitles. Provide a language selector in the main menu and reuse it in Settings.

**Acceptance criteria**
- [x] Ship `i18n/en.json`, `i18n/pl.json`, `i18n/ru.json` and `i18n/zh-Hans.json`. Each file contains a locale tag, native display name and a dictionary of shared translation keys.
- [x] Show English, Polski, Русский and 简体中文 in the main menu. Support touch, keyboard and gamepad. Refresh visible UI immediately, persist the choice across restarts and use the device locale on first launch with English fallback.
- [x] Adding a valid locale file requires no code edits. Discover and package JSON in both Android and Linux exports. Verify by adding a fifth test locale.
- [x] Migrate existing PL and EN strings with no loss. Reject malformed or duplicate keys, missing or blank translations and mismatched formatting placeholders in CI. Fall back to English at runtime for missing entries.
- [x] Verify Polish diacritics, Cyrillic and Simplified Chinese with licensed fallback fonts. Check text overflow using pseudo-localisation and actual mobile and desktop layouts.

## [M7-09] Accessibility features
labels: type:feature, area:ui, prio:P0, size:M
depends: M5-09

**Scope:** Per `docs/06-controls-ux.md` §4: colour-blind palette, text scale, reduced shake/flashes, hold-to-toggle.

**Acceptance criteria**
- [x] Every item togglable and persisted; colour-blind mode verified with a simulator screenshot.

## [M7-10] Full-campaign balance pass
labels: type:test, area:campaign, prio:P1, size:M
depends: M7-05

**Acceptance criteria**
- [ ] Credits curve allows all T-tier upgrades by end of Act IV only with ≥ 70 % of stars; playtest notes recorded.

_Status (M7-10, run 98): credit curve done and tested (`EconomyCurve`, break-even 0.70); autopilot notes in
`docs/development/playtest_notes_m7.md`. Open: human playtest of M09, M13, M15, M18, M19 and M20._

## [M7-11] Real-time cinematics: intro, act intros/outros, finale; store trailer capture
labels: type:content, area:art, prio:P1, size:L
depends: M7-05, M7-06

**Scope:** VID-INTRO, VID-ACT1..4, VID-ACT-END-1..4, VID-FINALE as AnimationPlayer scenes with subtitles per `docs/assets/12-vfx-animation-video.md` §6; skippable; replay from campaign menu. VID-TRAILER captured with Movie Maker mode and encoded with ffmpeg.

**Acceptance criteria**
- [ ] Cinematics run at the active quality tier without frame drops below tier target.
- [x] All cinematic text localised (EN/PL/RU/zh-Hans); skip works with touch, gamepad, keyboard.

_Status (M7-11, run 99): 11 real-time cinematics (`content/cinematics/`, `CinematicPlayer`, `CinematicScreen`),
campaign hooks and replay list, trailer capture (`tools/capture_trailer.sh`). Open: frame times on the Android
emulator AVDs with `tools/probe_cinematics.tscn` (software rendering only shows that every cinematic finishes)._

## [M7-12] Drones in campaign missions
labels: type:content, area:gameplay, prio:P2, size:M
depends: M4-11, M7-04, M7-05

**Scope:** Place the M4-11 drones that no shipped mission uses yet: a Hornet swarm in M12 (3 Hornets at 160 s, dive on the Blue landing columns), a Static jammer that flies ahead of the east raid in M13, a Blue recon quad over the pass in M17 (reveals the convoy on the radar), and a Hornet swarm with the west raid in M18 (dives on the airfield). Each gets a radio message in all four languages. The economy curve stays in its band (`test_economy_curve`).

**Acceptance criteria**
- [x] Hornets, Static and the recon quad each appear in at least one campaign mission, announced by a localised message.
- [x] Integration test: the drone groups spawn with the right team, count and timing.
- [x] Break-even star share stays 0.69-0.701; `smoke_missions` (record + replay hash) passes for the changed missions.

_Status (M7-12, run 115, PR #210): 3 Hornets at 160 s in M12, Static jammer in M13 (40 s), Blue recon quadcopter
in M17, 6 Hornets with the M18 west raid; radio messages in 4 languages; `test_campaign_drones.gd`; smoke 4/4
(250 s, deterministic); M12/M17 role probes win; break-even 0.70._
