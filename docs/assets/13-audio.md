# 13 — Audio

## 1. Technical format

| Type | Format | Notes |
|------|--------|-------|
| Short SFX (< 2 s) | WAV 48 kHz 16-bit mono | Imported uncompressed or IMA-ADPCM on LOW tier builds |
| Loops (engines, ambience) | OGG Vorbis q5, mono/stereo, seamless loop points | `loop = true` in import |
| Music stems | OGG Vorbis q5, 48 kHz stereo, same length & BPM per track | Synced stems |
| Voice | OGG Vorbis q4 mono, 48 kHz | `vo_<lang>_<speaker>_<line>_<nn>` |

Positional audio: `AudioStreamPlayer3D` for world sounds, max 24 simultaneous voices with priority
(player > threats > explosions > ambience), distance attenuation inverse-square capped at 1,200 m.

## 2. SFX catalogue

| ID | Sound | Variations | Notes |
|----|-------|------------|-------|
| SFX-ENG-PROP-S / M / L | Propeller engine loops (scout, fighter, bomber) | 1 loop each | Pitch = 0.8–1.3 by throttle |
| SFX-ENG-JET-S / M / L | Jet engine loops (T2/T3) | 1 loop each | Separate whine layer |
| SFX-ENG-DRONE-QUAD / PROP | Drone buzz | 1 each | High pitch, short range |
| SFX-WIND-SPEED | Air rush layered by speed | 1 loop | |
| SFX-GUN-LIGHT / TWIN / TURRET | Gun bursts (start, loop, tail) | 3 start + loop + 2 tails | Loop-based to avoid voice spam at 14 rps |
| SFX-AA-FLAK | Flak cannon shot + distant burst | 4 + 4 | |
| SFX-TANK-SHOT | Tank cannon | 3 | |
| SFX-MSL-LAUNCH / FLY | Missile launch + flyby whoosh | 3 + 2 | Doppler on flyby |
| SFX-SAM-LAUNCH | SAM launch roar | 2 | |
| SFX-BOMB-RELEASE / WHISTLE | Release clunk, falling whistle | 2 + 2 | |
| SFX-FLARE | Flare pop | 3 | |
| SFX-HIT-METAL / HIT-PLAYER | Hit on others / on player (closer, dry) | 6 / 6 | |
| SFX-EXP-AIR-S / M / L | Air explosions | 4 / 4 / 3 | Distant variants via low-pass filter |
| SFX-EXP-GND-S / M / L | Ground explosions | 4 / 4 / 3 | L includes secondary cook-offs |
| SFX-EXP-WATER | Water explosion | 2 | |
| SFX-DEBRIS | Debris rattle, metal creak | 4 | |
| SFX-LOCK-TONE / LOCK-WARN / MSL-WARN | Own lock progress, being locked, missile incoming | 1 each | Must be distinct in rhythm and pitch (accessibility) |
| SFX-CAMERA-SHUTTER / RECON-DONE | Recon camera progress + complete | 1 + 1 | |
| SFX-BAND-UP / BAND-DOWN | Altitude change whoosh | 1 + 1 | |
| SFX-STALL-WARN / BOUNDS-WARN | Warnings | 1 + 1 | |
| SFX-UI-* | Tap, back, confirm, error, purchase, star earned (×3 pitches), unlock fanfare | ~12 | Short, < 300 ms except fanfare |
| AMB-* | Wind, birds (Act I), industry hum (Act II), sea (Act III), mountain wind (Act IV), rain/thunder | 1 loop each | |

### 2.1 Core library (M2-11)

`tools/gen_sfx.py` synthesises the combat library procedurally (own work, reproducible with
`--check`, listed in `assets/generated_assets.txt`, no third-party material): 80 WAV files,
48 kHz 16-bit mono, imported uncompressed (PCM), named `sfx_neu_<name>[_<nn>|_loop].wav` in
`assets/audio/sfx/{combat,engines,cockpit}/`. Coverage of the table above: ENG-PROP-S/M/L,
ENG-JET-S/M/L (roar + whine layer), ENG-DRONE-QUAD/PROP, WIND-SPEED, GUN-LIGHT/TWIN/TURRET
(3 starts + loop + 2 tails; loops hold whole shots at 18/14/10 rps), AA-FLAK (4 shots + 4 bursts),
MSL-LAUNCH (3), MSL-FLY (2), FLARE (3), HIT-METAL (6), HIT-PLAYER (6), EXP-AIR-S/M/L (4/4/3),
EXP-GND-S/M/L (4/4/3, L with cook-offs), LOCK-TONE, LOCK-WARN, MSL-WARN. IDs, bus, priority, base
volume and pitch jitter: `src/fx/sfx_bank.gd`. Designed or recorded replacements may swap files
later without code changes. The remaining rows (tank, SAM, bombs, debris, recon, UI, ambience) land
with the features that use them.

Warning rhythms (accessibility, distinguishable without visuals): own lock 1 kHz beep every 0.30 s,
0.10 s when locked; being locked 650 Hz pulse every 0.45 s; missile incoming continuous
1600/1150 Hz warble. Details: `docs/03-architecture.md` §4.3.3.

## 3. Music

Adaptive, stem-based. Each in-mission track has 4 stems at identical BPM/length:
`base` (pads/bass), `perc_low`, `perc_high`, `lead`. An intensity value 0..1 drives stem gains:

| Intensity | Trigger | Stems |
|-----------|---------|-------|
| 0.0–0.3 explore | No enemies within 800 m | base |
| 0.3–0.7 engage | Enemies in radar / objectives active | base + perc_low |
| 0.7–1.0 combat | Locked on, under fire, finale stage | all stems |

Crossfade 1.5 s, changes quantised to bar boundaries.

| ID | Track | Mood |
|----|-------|------|
| MUS-MENU | Main theme | Heroic, brass + strings, 90 s loop |
| MUS-ACT1..ACT4 | Act mission tracks (4 stems each) | I hopeful, II industrial, III tense/oceanic, IV dark/epic |
| MUS-BRIEF | Briefing / hangar | Calm, low drums |
| MUS-WIN / MUS-LOSE | Stingers | 6–8 s |
| MUS-FINALE | Final mission | Combines main theme motif with Act IV |

Source: commissioned or CC-BY/CC0 licensed; licence recorded per file.

## 4. Radio voice and subtitles

| Speaker | Role | Example line keys |
|---------|------|------------------|
| Command (Blue HQ) | Briefings, objective updates | `vo_cmd_objective_update`, `vo_cmd_mission_success` |
| Wingman 1 / 2 | Combat callouts, command acknowledgements | `vo_wing_engage`, `vo_wing_cover_you`, `vo_wing_hit` |
| Ground forces | CAS requests | `vo_gnd_need_support`, `vo_gnd_point_captured` |
| Red pilots (intercepted radio, filtered) | Flavour | `vo_red_intercept_*` |

MVP: ~150 lines per language (PL, EN). Fallback before recording: text-only radio box with a radio
"chirp" SFX, so voice is not a blocker for any milestone. Processing: band-pass 300 Hz–3.4 kHz,
light distortion, squelch on/off.

## 5. Mix and loudness

Buses: `Master` → `Music`, `SFX` (→ `SFX_World`, `SFX_UI`), `Voice`, `Ambience`.
Ducking: Voice ducks Music −6 dB and SFX_World −3 dB (sidechain via bus effect: `AudioEffectCompressor`
with `sidechain = Voice`, threshold −30 dB, ratio set so a voice line ~18 dB over the threshold gives
the target reduction). `SFX_World` carries a static −6 dB trim for dense fights; cockpit warnings use
`SFX` directly (never ducked, base −8…−10 dB). Master: `AudioEffectHardLimiter`, ceiling −1 dB.
Implementation: `AudioDirector` (`src/core/audio_director.gd`), layout file `default_bus_layout.tres`.
Target integrated loudness of a typical mission capture: about −16 LUFS, true peak ≤ −1 dBTP
(common mobile guideline; verify on the emulator, then on a physical device before release). Limiter on Master. Settings sliders: Master, Music, SFX, Voice.

## 6. Audio acceptance checklist

- [x] Correct format, sample rate, naming; loops are seamless (`tests/tools/test_gen_sfx.py`).
- [x] Variations present to avoid repetition (`SfxBank.pick` never repeats the previous file).
- [ ] Warning sounds distinguishable without visuals (designed in, needs a blind playtest note).
- [x] No clipping at Master during the 16-aircraft benchmark (hard limiter −1 dB; probe headroom
      estimate before the limiter −1.3 dBFS, voices never above 24; 30 s autopilot capture:
      −18.2 LUFS integrated, −5.2 dBFS peak).
- [x] License recorded (own work, `assets/generated_assets.txt`).
