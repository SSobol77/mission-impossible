# M7 — Content Complete
milestone: M7 — Content Complete
description: Acts II–IV (M06–M20), biomes, weather and night, music and voice/radio, localisation PL/EN, accessibility. Exit: full campaign playable, all missions validated and smoke-tested.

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
- [ ] Wind affects bomb impact consistently with bomb-sight preview (integration test).

## [M7-03] Act II missions M06–M10
labels: type:content, area:mission, prio:P0, size:L
depends: M5-05, M7-01

**Acceptance criteria**
- [ ] 5 missions per `docs/05-campaign-missions.md` §3, validated, smoke tests, playtest notes.

## [M7-04] Act III missions M11–M15
labels: type:content, area:mission, prio:P0, size:L
depends: M7-03, M4-05

**Acceptance criteria**
- [ ] 5 missions validated, smoke-tested; SAM introduction mission teaches radar dependency.

## [M7-05] Act IV missions M16–M20 incl. multi-stage finale
labels: type:content, area:mission, prio:P0, size:L
depends: M7-04

**Scope:** Finale supports mid-mission aircraft swap at a friendly airfield (land → hangar overlay → take off).

**Acceptance criteria**
- [ ] Campaign end sequence and credits; finale smoke test covers all stages.

## [M7-06] Music system and soundtrack
labels: type:content, area:audio, prio:P1, size:M
depends: M3-06

**Scope:** Stem-based music with intensity parameter (combat proximity, locks, objective urgency); menu theme; act themes. Licensed or commissioned tracks recorded in `ASSETS_LICENSES.md`.

**Acceptance criteria**
- [ ] No audible gaps on stem crossfade; audio buses: Master, Music, SFX, Voice with settings sliders.

## [M7-07] Radio chatter and subtitles
labels: type:content, area:audio, prio:P2, size:M
depends: M3-06

**Acceptance criteria**
- [ ] Every voice line has a subtitle key; subtitles toggle works.

## [M7-08] Localisation PL + EN
labels: type:feature, area:ui, prio:P0, size:M
depends: M5-09

**Scope:** All UI/mission strings through translation keys (CSV); language picker; font with full Polish diacritics; pseudo-localisation test locale for overflow checking.

**Acceptance criteria**
- [ ] Validator: no missing keys in PL or EN; no clipped text in pseudo-locale screenshots.

## [M7-09] Accessibility features
labels: type:feature, area:ui, prio:P0, size:M
depends: M5-09

**Scope:** Per `docs/06-controls-ux.md` §4: colour-blind palette, text scale, reduced shake/flashes, hold-to-toggle.

**Acceptance criteria**
- [ ] Every item togglable and persisted; colour-blind mode verified with a simulator screenshot.

## [M7-10] Full-campaign balance pass
labels: type:test, area:campaign, prio:P1, size:M
depends: M7-05

**Acceptance criteria**
- [ ] Credits curve allows all T-tier upgrades by end of Act IV only with ≥ 70 % of stars; playtest notes recorded.

## [M7-11] Real-time cinematics: intro, act intros/outros, finale; store trailer capture
labels: type:content, area:art, prio:P1, size:L
depends: M7-05, M7-06

**Scope:** VID-INTRO, VID-ACT1..4, VID-ACT-END-1..4, VID-FINALE as AnimationPlayer scenes with subtitles per `docs/assets/12-vfx-animation-video.md` §6; skippable; replay from campaign menu. VID-TRAILER captured with Movie Maker mode and encoded with ffmpeg.

**Acceptance criteria**
- [ ] Cinematics run at the active quality tier without frame drops below tier target.
- [ ] All cinematic text localised (PL/EN); skip works with touch, gamepad, keyboard.
