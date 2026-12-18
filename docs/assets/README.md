# Assets — Overview, Pipeline and Conventions

This folder specifies **every** visual, audio and UI asset of the game before production starts.
Implementation issues reference asset IDs from [16-asset-catalog.md](16-asset-catalog.md).

| Doc | Content |
|-----|---------|
| [11-art-bible.md](11-art-bible.md) | Visual style, palette, lighting, model specs: aircraft, drones, ground units, weapons, environment |
| [12-vfx-animation-video.md](12-vfx-animation-video.md) | Gunfire, hits, air and ground explosions, trails, debris, animations, cinematics and video |
| [13-audio.md](13-audio.md) | SFX catalogue, music, radio voice, mixing and loudness |
| [14-ui.md](14-ui.md) | UI style, screens, HUD components, icons, typography |
| [15-mission-maps.md](15-mission-maps.md) | Biome kits, map grid, layout of missions M00–M20 |
| [16-asset-catalog.md](16-asset-catalog.md) | Master list of assets with IDs, budgets, owners, status |

## 1. Folder layout

```
assets/                         # imported by Godot (Git LFS for binaries)
  aircraft/<faction>/<role>_<tier>/   # blue/red, scout|fighter|bomber, t1..t3: .glb, textures
  drones/<faction>/<type>/
  ground/<faction>/<unit>/            # tanks, trucks, aa, sam, radar, buildings
  weapons/                            # projectiles, missiles, bombs, pods (meshes)
  env/<biome>/{terrain,props,landmarks}/
  env/shared/{sky,water,clouds,decals}/
  fx/{particles,textures,trails,shaders}/
  ui/{icons,hud,screens,fonts,map}/
  audio/{sfx/<category>,music/<track>,voice/<lang>,ambience}/
  video/                              # only pre-rendered clips that cannot be real-time (see 12 §6)
  palette/                            # pal_neu_main.png, generated from the art bible table (tools/gen_palette.py)
source_assets/                  # editable sources: .blend, .kra/.psd, DAW projects, .svg; has .gdignore
  aircraft/ drones/ ground/ weapons/ env/ ui/ audio/ video/
```

`source_assets/` contains a `.gdignore` so Godot never imports it. Every exported file in
`assets/` must have its source in `source_assets/` (same relative path), except CC0 third-party
files, which are listed in `ASSETS_LICENSES.md` instead.

## 2. Naming convention

`<category>_<faction>_<name>_<variant>.<ext>`, lowercase, ASCII, underscores, no spaces.

| Part | Values |
|------|--------|
| category | `ac` aircraft, `dr` drone, `gu` ground unit, `wp` weapon, `env`, `fx`, `ui`, `sfx`, `mus`, `vo`, `vid` |
| faction | `blu`, `red`, `neu` (neutral/shared) |
| variant | `t1..t3`, `lod0/lod1`, `dmg` (damaged), `a/b/c` alternatives |

Examples: `ac_blu_fighter_t1.glb`, `gu_red_sam_launcher_dmg.glb`, `fx_neu_explosion_air_m.tscn`,
`sfx_neu_gun_light_loop.wav`, `mus_act2_combat_stem_drums.ogg`, `vo_pl_wingman_engage_01.ogg`.

Asset IDs in the catalogue (e.g. `AC-BLU-FTR-T1`) map 1:1 to these file names.

## 3. Pipeline

| Step | Tool | Output | Gate |
|------|------|--------|------|
| Concept | Krita / Inkscape (sketch, silhouette sheet) | `source_assets/**/concept_*.png` | Silhouette readable at 48 px height in greyscale |
| Model | Blender 4.x | `.blend` → glTF 2.0 binary (`.glb`, +Y up, metres, applied transforms) | Tri budget, single material, palette UVs |
| Rig / animate | Blender (actions exported in glTF) | Named actions (see 12 §5) | Names match spec |
| Import | Godot 4.8 `[importer_defaults]` in `project.godot` (glTF: LODs, shadow meshes, static light baking, animations; textures: lossless, VRAM-compressed automatically when used in 3D; palette kept lossless via its `.import`) | `.import` files committed; each model's `.import` maps its glTF material `mat_palette` to the external `assets/palette/pal_neu_material.tres` (`_subresources` → `use_external`), so all models share one material | `tools/check_assets.py`: naming (A1), provenance (A2), triangle budget (A3, LOD1 600), wreck chunks (A4) |
| VFX | Godot GPUParticles3D, 4.8 native trails, shaders | `.tscn` scenes in `assets/fx/` | Works in Mobile + Compatibility renderer |
| Audio | Reaper / Audacity → WAV 48 kHz 16-bit / OGG Vorbis | `assets/audio/**` | Loudness targets (13 §5) |
| UI | Inkscape SVG → Godot (SVG import or PNG atlas) | `assets/ui/**` | Scales 1×–3× without blur |
| Placeholder | `tools/gen_placeholder_models.py` (procedural low-poly `.glb`, same names and node/animation contract as the final asset) | `assets/**.glb` listed in `assets/generated_assets.txt` | `--check` in CI; replaced by the Blender asset later |
| Review | PR with turntable GIF / screenshot / audio clip | Catalogue status → `approved` | Art bible checklist |

## 4. Asset status workflow

`spec` → `placeholder` (CC0 or blockout, gameplay-ready) → `wip` → `review` → `approved` → `final`.
Gameplay code never waits for final art: every asset ID has a placeholder from M1 on.

## 5. Licensing and sources

- Own work: GPL-2.0 like the code, unless the owner decides a separate art license (open item in D-5).
- Third-party: only CC0 / CC-BY / OFL with attribution in `ASSETS_LICENSES.md` (author, URL, license, files).
  Candidate CC0 sources for placeholders: Kenney, Quaternius, Poly Pizza (CC0 items only), Freesound (CC0 filter), OpenGameArt (CC0 filter).
- No assets resembling real-world military insignia, real aircraft type names or trademarked designs.
  All aircraft are fictional; faction symbols are original (11 §3).
- AI-generated assets: allowed for concepts only; production assets must have a clear license chain.
