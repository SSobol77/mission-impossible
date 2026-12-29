# 01 — Game Design Document

Status: Draft v0.1 · Owner: Siergej · Scope: MVP = Blue campaign, Acts 1–4

## 1. Vision

A readable, fast, tactile air-war game for touch screens. The player commands one aircraft at a
time inside a larger battle between two clans. Each mission is a self-contained operation of
2–12 minutes with a clear objective, optional secondary objectives and a visible effect on the
front line of the campaign.

**One sentence:** "Fly the right aircraft for the job, change the battle below you."

## 2. Pillars

1. **Role matters.** Scouts, fighters and bombers play differently. Choosing an aircraft is a
   tactical decision, not a cosmetic one.
2. **Air and ground are one battle.** Ground units fight on their own; what the player does in the
   air shifts the outcome on the ground (and vice versa: ground AA shapes the air space).
3. **Readable at a glance.** Pseudo-3D oblique camera, strong faction colours (Blue / Red), clear
   silhouettes, minimal HUD. A 6-inch phone screen is the design reference.
4. **Short sessions, deep campaign.** One mission per sitting; campaign progress gives long-term
   motivation.

## 3. Visual style: pseudo-3D (2.5D)

- Full 3D scene (low-poly, flat/vertex-colour shading, ~300–2,500 tris per aircraft) rendered by a
  **fixed-pitch oblique chase camera** (≈55–65° pitch, yaw follows aircraft heading with damping).
  Since M8-21 a second camera behind the tail shows the horizon and what lies ahead. It is the default in every flight
  on every device (M8-22, owner decision 2026-12-24); the oblique camera stays as the view "from above".
- Gameplay is resolved on a **horizontal plane (XZ) plus a continuous altitude** flown with the
  elevator stick (M8-10). Three bands around fixed heights decide what AA, bombs, missiles and missions see:
  - `LOW` (≈ 30 m): ground attack, bombing runs, exposed to all AA, can hide behind terrain.
  - `MID` (≈ 120 m): default combat band.
  - `HIGH` (≈ 300 m): scouting, safe from light AA, exposed to SAM and interceptors, guns cannot hit ground.
  An aircraft belongs to the band whose height is nearest. Aircraft guns do not depend on bands: they aim up to
  35° up or down, so aircraft at different heights can hit each other from a distance.
- **Real flight for pilots** (M8-78, owner decision 2026-12-28): lift, weight, thrust and drag move the aircraft. Turns are flown by
  banking and pulling, a dive gains speed, a climb and a hard turn cost it, and an aircraft that is too slow stalls. Loops, rolls and
  every other figure are flown by the pilot with the stick; nothing is scripted. How well an aircraft does it depends on its type:
  biplanes loop tightly, heavy bombers not at all.
- A **flight assistant** is offered, not forced: it flies clean turns and climbs, levels the wings and holds the height. It is on with
  touch controls and off on a computer until the pilot chooses otherwise.
- **One target** (M8-79): guns, sight and missiles aim at the same framed target; a key takes the next one.
- **Rounds go where the aircraft flies** (M8-12): in a climb, dive, loop or roll the guns fire along the flight
  path. Ground targets are strafed in a dive, from any height.
- Rationale: one touch stick flies turns and altitude (M8-11), removes 3D disorientation,
  allows true 3D visuals (banking, shadows, contrails using Godot 4.8 native 3D trails).

## 4. Core loop

```
Campaign map → pick mission → pick aircraft + loadout → fly mission
     ↑                                                     │
     └── upgrades / unlocks ← rewards (stars, credits) ← results screen
```

In-mission loop (seconds): spot → approach (choose band) → engage / evade → reposition.

## 5. Factions

| | Blue clan (player in MVP) | Red clan |
|---|---|---|
| Doctrine | Agile, precision, recon-driven | Mass, armour, heavy AA |
| Aircraft feel | Faster turn rate, lighter armour | Higher HP, heavier payload |
| Visual language | Cyan/blue accents, rounded hulls | Crimson accents, angular hulls |
| Ground | Light armour, mobile radar | Heavy tanks, SAM networks |

Stats are mirrored within ±15 % so content can be reused; asymmetry is expressed mainly through
AI doctrine and mission composition. A Red campaign is post-MVP (see roadmap).

## 6. Aircraft roles (summary, full data in `04-aircraft-units.md`)

- **Scout:** fastest, weak gun, *Recon Camera* (hold to photograph targets), *Mark* (marked targets
  take +25 % damage from allies), long radar range. Main role in recon and spotting missions.
- **Fighter:** balanced, guns + short-range IR missiles, flares. Air superiority, escort, intercept.
- **Bomber:** slow, high HP, bombs (dumb, then guided), auto rear-turret. Strike missions,
  must be escorted or fly smart routes.

Each role has 3 tiers per faction (T1–T3) unlocked through the campaign.

## 7. Mission structure

- 1 primary objective (mandatory), 0–2 secondary objectives, 1 bonus condition (e.g. "no damage",
  "under 6 minutes").
- Stars: primary = 1★, all secondary = 2★, bonus = 3★.
- Failure states: player aircraft destroyed (with 0 reserve lives), protected asset destroyed,
  timer expired.
- Mid-mission events through triggers: reinforcements, weather change, objective updates.

## 8. Progression and economy (MVP)

- **Credits** earned per mission (base + stars + kills); spent on upgrades (engine, armour, weapon)
  with 3 levels per aircraft.
- **Unlocks**: aircraft tiers unlocked by campaign progress (not purchasable).
- **Front line**: campaign map shows sectors; completing missions moves the front.
- No monetisation in MVP. Business model is an open decision (premium vs. F2P without
  pay-to-win). Design keeps economy data-driven to allow either.

## 9. AI (game AI, not ML)

Finite-state + utility-scored behaviour per unit type: `Patrol`, `Intercept`, `Attack`, `Evade`,
`Escort`, `RTB`. Ground units follow lanes between capture points. Difficulty scales accuracy,
reaction time and aggression, not hidden HP buffs.

## 10. Audio direction

Arcade-realistic engine loops (pitch tied to throttle), punchy guns, distinct lock-on warning,
music layers that intensify with combat intensity (2–3 stems crossfaded).

## 11. Non-goals (MVP)

Study-level flight simulation (engine management, spins, flight by angle of attack; the flight physics of M8-78 is a
point mass with roll), user-generated missions, monetisation, cloud saves.
All can be revisited after release. Multiplayer was on this list until M9: a 1v1 duel between two
devices over Wi-Fi or a phone hotspot is implemented and ships in 1.0 ([12-multiplayer.md](12-multiplayer.md));
play over the Internet by room code is implemented (M9-09); Bluetooth play follows; co-op missions remain a non-goal.

## 12. Open decisions

| ID | Question | Default until decided |
|----|----------|-----------------------|
| D-1 | Final public title | **Decided 2026-12-23 by the owner: "Skies of Clans"** (store name, launcher label, Flatpak/desktop name; replaces the working title "Sky Clans"). **Technical names stay (owner, 2026-12-24):** the application ID `com.glaeron.skyclans` (it cannot change after the first store upload) and the Internet play address `sky-clans-signal.glaeron.workers.dev` (it is built into installed versions). For the same reason, continuity of installs, the Flatpak ID `io.github.ssobol77.SkyClans`, file names `sky-clans*`, `SkyClans.py` and the Linux save directory `app_userdata/Sky Clans` keep the old form. The owner runs the trademark search in the target markets before submission (M8-08). Icon set: `assets/branding/` from the logo `icon.svg` (`tools/gen_app_icons.py`, M8-03). |
| D-2 | Business model | Current build stays ad-free. Future Android AdMob placements are [planned separately](11-android-admob.md). |
| D-3 | Red campaign in v1.0 or post-launch | Post-launch |
| D-4 | Tilt controls offered | Optional, off by default |
| D-5 | Code license | **Decided 2026-12-24 (owner): proprietary, "© 2027 Glaeron LLC. All rights reserved."** (repository `LICENSE`, SPDX `LicenseRef-Glaeron-Proprietary`, M8-18). It replaces GPL-2.0-only and removes the conflict with the App Store terms. Copies that somebody took from the public repository before that day stay under GPL-2.0; a licence that was given cannot be taken back. Third-party parts keep their licences (MIT, MPL-2.0, Apache-2.0, BSD, OFL, CC BY). Publisher on Play and the App Store: Glaeron LLC (owner, 2026-12-22, [store/publisher.md](store/publisher.md)). |
