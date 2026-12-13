# 11 — Art Bible

## 1. Style statement

**"Toy-diorama war, read from above."** Clean low-poly shapes, flat-shaded with soft vertex AO,
saturated faction colours against desaturated terrain. Inspiration is the readability of tabletop
miniatures, not photorealism. Every object must be identifiable from the oblique camera
(55–65° pitch, 60–180 m distance) on a 6" phone in under 0.5 s.

Rules:
1. **Silhouette first.** Each role has a unique top-down silhouette (scout: thin straight wing + long tail; fighter: swept delta; bomber: wide straight wing, 2–4 engines).
2. **Faction colour on top surfaces.** Top faces carry the faction colour (seen by the camera); undersides neutral grey.
3. **Terrain is quieter than units.** Terrain saturation ≤ 45 %, units ≥ 65 %.
4. **No black outlines**, but a 1-texel darker rim in the palette for edges; optional screen-space outline only on HIGH tier for the targeted unit.
5. **Damage is shown in 2 stages:** smoke trail at < 50 % HP, fire + sparks at < 25 % HP.

## 2. Palette (single shared palette texture `assets/palette/palette_main.png`, 16×16 swatches)

| Role | Hex | Use |
|------|-----|-----|
| Blue primary | `#2D6CDF` | Blue airframe top, UI ally |
| Blue accent | `#5FD3F3` | Canopy glow, engine glow, ally markers |
| Blue dark | `#1B2A4A` | Panel lines, shadows on Blue units |
| Red primary | `#C8312B` | Red airframe top, UI enemy |
| Red accent | `#FF8A3D` | Engine glow, enemy markers |
| Red dark | `#4A1B1B` | Panel lines on Red units |
| Neutral metal | `#8C9299` / `#5B6168` | Undersides, ground hardware |
| Grass / field | `#6E8B3D` / `#93A35A` | Act I terrain |
| Earth / rock | `#A68A5B` / `#6B5B4A` | Roads, cliffs |
| Water | `#3F7FA6` / `#2A5C7D` | Rivers, sea |
| Industry | `#7A7A72` / `#4E4A44` | Act II |
| Snow / ice | `#E6EEF2` | Act IV peaks |
| Objective | `#F2C230` | Objective markers (UI + world) |
| Colour-blind alt enemy | `#E08E0B` | Replaces Red primary when option enabled; enemy markers also change shape |

All meshes sample this palette via UV islands (no per-asset textures except landmarks and
UI). This gives one material per model, batching, tiny memory footprint and global recolouring.

## 3. Faction identity (original designs)

| | Blue clan | Red clan |
|---|---|---|
| Emblem | Stylised falcon wing inside a circle | Three-pointed crown over a gear |
| Shape language | Rounded noses, smooth fairings, swept curves | Angular plates, boxy intakes, chevrons |
| Engine glow | Cyan | Orange |
| Ground vehicles | Light, wheeled, many antennas | Tracked, heavy, armour skirts |

No real-world roundels, national flags or insignia.

## 4. Aircraft models

Budget: LOD0 ≤ 2,500 tris, LOD1 ≤ 600, 1 material, palette UVs, origin at centre of mass,
forward = −Z, wingspan in metres as listed. Mandatory nodes / animations in 12 §5.

| ID | Name (working) | Role / tier | Wingspan | Design notes |
|----|----------------|-------------|----------|--------------|
| AC-BLU-SCT-T1 | Swift | Scout T1 | 11 m | Single prop, high straight wing, camera pod under nose |
| AC-BLU-SCT-T2 | Swift Mk2 | Scout T2 | 12 m | Turboprop, wingtip sensor pods |
| AC-BLU-SCT-T3 | Kestrel | Scout T3 | 13 m | Jet, dorsal radar disc, decoy drone bay |
| AC-BLU-FTR-T1 | Lancer | Fighter T1 | 10 m | Single-prop, low wing, 2 wing MGs |
| AC-BLU-FTR-T2 | Lancer Jet | Fighter T2 | 10 m | Straight-wing jet, 2 missile rails |
| AC-BLU-FTR-T3 | Sabrewing | Fighter T3 | 11 m | Swept delta, 4 rails, canards |
| AC-BLU-BMR-T1 | Pelican | Bomber T1 | 22 m | Twin prop, glass nose, rear turret |
| AC-BLU-BMR-T2 | Pelican II | Bomber T2 | 24 m | Twin turboprop, larger bomb bay |
| AC-BLU-BMR-T3 | Albatross | Bomber T3 | 28 m | 4 jets, glide-bomb pylons |
| AC-RED-SCT-T1..T3 | Jackal / Jackal-M / Viper | Scout | 11–13 m | Twin-boom layouts, angular |
| AC-RED-FTR-T1..T3 | Hammer / Hammer-J / Talon | Fighter | 10–12 m | Thick wing roots, chin intakes |
| AC-RED-BMR-T1..T3 | Bison / Bison-B / Mammoth | Bomber | 24–32 m | Heavy, 2–6 engines, dorsal turret |

Each aircraft additionally needs: `_dmg` material state (palette offset to charred swatches, no
extra mesh), 2–4 wreck chunks (≤ 150 tris each) for break-up, propeller/blur disc or jet exhaust.

## 5. Drones

Drones are small, numerous units (pooled). LOD0 ≤ 400 tris, no LOD1, wingspan 1.5–4 m,
rendered with **scale-up of 1.5×** relative to physical size for readability.

| ID | Name | Faction | Function | Visual |
|----|------|---------|----------|--------|
| DR-NEU-TGT | Target drone | Neutral | Tutorial target, slow, predictable | Bright yellow, orange tail fin |
| DR-BLU-DECOY | Decoy drone | Blue | Scout T3 ability: emits fake heat/radar signature 6 s | Small delta, cyan strobe |
| DR-BLU-RECON | Recon quadcopter | Blue | AI ally: reveals ground units in radius on radar | 4 rotors, gimbal camera |
| DR-RED-RECON | Watcher | Red | Spots player, calls AA/fighters; destroying it delays enemy response | Fixed wing, red belly light |
| DR-RED-KAMI | Hornet | Red | Loitering munition: swarm of 3–6, chases aircraft in LOW/MID, 25 dmg on contact, or dives on Blue ground units | Pusher prop, X-tail, blinking orange |
| DR-RED-JAM | Static | Red | Jammer: within 300 m doubles missile lock time and blurs radar | Round body, antennas, pulsing ring FX |

Drone gameplay data lives in `content/units/drones/*.tres` (see `docs/04-aircraft-units.md` §5).

## 6. Ground units and structures

Budget: LOD0 ≤ 1,500 tris (vehicles), ≤ 3,000 (buildings), landmarks ≤ 8,000 with own 512² texture.

| ID | Unit | Notes |
|----|------|-------|
| GU-BLU-TANK / GU-RED-TANK | Light tank / Heavy tank | Turret yaw + gun pitch bones; track/wheel scroll via UV shader |
| GU-BLU-APC / GU-RED-APC | Wheeled transport | Capture units |
| GU-BLU-TRUCK / GU-RED-TRUCK | Supply truck | Convoy, canvas cover colour = faction |
| GU-RED-AA / GU-BLU-AA | Light AA gun | Twin barrels, yaw/pitch, muzzle sockets |
| GU-RED-SAM | SAM launcher | 4-tube box launcher, elevates before firing |
| GU-RED-RADAR / GU-BLU-RADAR | Radar station | Rotating dish (animated), destructible dish |
| GU-NEU-BRIDGE-* | Bridges (road, rail) | 3 segments, each destructible separately |
| GU-*-DEPOT, GU-*-FACTORY | Fuel depot, factory | Tanks/chimneys as separate destructible parts |
| GU-*-AIRFIELD | Airfield set | Runway tiles, hangar, tower, fuel trucks |
| GU-RED-HQ | Red Citadel HQ | Landmark, multi-part, Act IV |
| GU-NEU-SHIP-* | Cargo ship, patrol boat | Act III harbour |

Every destructible has `intact`, `damaged` (palette swap + missing parts) and `destroyed` (rubble
mesh + scorch decal) states.

## 7. Weapons and munitions (meshes)

| ID | Item | Mesh budget | Notes |
|----|------|-------------|-------|
| WP-NEU-BULLET | Gun round | none | Rendered as tracer (12 §2) |
| WP-NEU-ROCKET | Unguided rocket (pod of 7) | 120 / pod 300 | Optional fighter/CAS loadout |
| WP-BLU-MSL-IR / WP-RED-MSL-IR | IR missile | 150 | Fin silhouette differs per faction |
| WP-BLU-MSL-RDR / WP-RED-MSL-RDR | Radar missile (T3) | 180 | Longer body |
| WP-NEU-BOMB-250 | Free-fall bomb | 100 | Faction stripe via palette |
| WP-BLU-BOMB-GLIDE | Guided glide bomb (T3) | 200 | Small wings, cyan seeker light |
| WP-NEU-FLARE | Flare | none | Particle (12 §3) |
| WP-RED-SAM-MSL | SAM missile | 180 | Big smoke trail |
| WP-NEU-FLAK | Flak shell | none | Air burst FX only |
| WP-NEU-SHELL | Tank shell | none | Tracer + ground impact FX |

## 8. Environment kits (per biome)

Per biome: terrain material (4 splat layers), 15+ props (trees, rocks, houses, fences, poles,
crates) as MultiMesh-friendly meshes ≤ 300 tris, 1–3 landmarks, road/rail/river spline pieces,
clouds (2 billboard layers + shadow decals), sky gradient preset, fog colour. Biomes and their
palettes: see [15-mission-maps.md](15-mission-maps.md) §2.

## 9. Lighting presets

| Preset | Sun | Ambient | Fog | Use |
|--------|-----|---------|-----|-----|
| `day_clear` | Warm white, 50° elevation | Sky blue | Light, far | Default |
| `day_overcast` | Dim, diffuse | Grey | Medium | Act II |
| `dusk` | Orange, 15° | Purple | Medium | Act III selected |
| `night` | Moon blue, low intensity | Dark blue | Dense near | M07; tracers and fires become key light sources (omni ≤ 8) |
| `storm` | Dim | Dark grey | Dense + rain particles | M13 |

## 10. Art review checklist

- [ ] Greyscale silhouette test passes at 48 px.
- [ ] Faction readable at minimum zoom; top faces coloured.
- [ ] Tri budget and single material respected; LOD1 present where required.
- [ ] Palette UVs only (no stray textures) unless landmark.
- [ ] Pivot, scale (metres), forward axis correct; named nodes/sockets present.
- [ ] Looks correct in Mobile and Compatibility renderer, `day_clear` and `night`.
