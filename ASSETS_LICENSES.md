# Third-party asset licenses

Every file in `assets/` that is not original work of this project must be listed here.
Allowed licenses: CC0-1.0, CC-BY-4.0 (attribution in credits), OFL-1.1 (fonts).
`tools/check_assets.py` (M0-10) verifies that third-party files are listed.

| File(s) | Author | Source URL | License | Notes |
|---------|--------|------------|---------|-------|
| `assets/ui/fonts/ui_neu_font_inter_var.ttf` (Inter 4.001, variable `opsz`/`wght`; licence `ui_neu_font_inter_ofl.txt`) | The Inter Project Authors (Rasmus Andersson) | https://github.com/google/fonts/tree/main/ofl/inter (upstream https://github.com/rsms/inter) | OFL-1.1 | Body and buttons (Regular 400, SemiBold 600 via `FontVariation`). Renamed for the asset naming rule (allowed by OFL; no Reserved Font Name). |
| `assets/ui/fonts/ui_neu_font_rajdhani_semibold.ttf` (Rajdhani SemiBold 1.201; licence `ui_neu_font_rajdhani_ofl.txt`) | Indian Type Foundry | https://github.com/google/fonts/tree/main/ofl/rajdhani | OFL-1.1 | Headings and HUD numbers. |
| `assets/ui/fonts/ui_neu_font_rajdhani_bold.ttf` (Rajdhani Bold 1.201, Latin subset; licence `ui_neu_font_rajdhani_ofl.txt`) | Indian Type Foundry | https://github.com/google/fonts/tree/main/ofl/rajdhani | OFL-1.1 | Main menu heading (M8-13). Subset = modified version (fontTools `pyftsubset`); no Reserved Font Name. |
| `assets/ui/fonts/ui_neu_font_roboto_medium.ttf` (Roboto 3.015, static wght 500 / wdth 100, Latin + Cyrillic subset; licence `ui_neu_font_roboto_ofl.txt`) | The Roboto Project Authors | https://github.com/google/fonts/tree/main/ofl/roboto (upstream https://github.com/googlefonts/roboto-classic) | OFL-1.1 | Main menu buttons (M8-13). Subset = modified version (fontTools `varLib.instancer` + `pyftsubset`); no Reserved Font Name. |
| `assets/ui/fonts/ui_neu_font_roboto_regular.ttf` (Roboto 3.015, static wght 400 / wdth 100, same subset; licence `ui_neu_font_roboto_ofl.txt`) | The Roboto Project Authors | https://github.com/google/fonts/tree/main/ofl/roboto | OFL-1.1 | Body text of the campaign map, briefing and hangar (M8-14). Subset = modified version; no Reserved Font Name. |
| `assets/ui/fonts/ui_neu_font_sairastencil_regular.ttf` (Saira Stencil One, unmodified; licence `ui_neu_font_sairastencil_ofl.txt`) | The Saira Stencil Project Authors (Omnibus-Type) | https://github.com/google/fonts/tree/main/ofl/sairastencilone (upstream https://github.com/Omnibus-Type/Saira) | OFL-1.1 | Room and game codes in Multiplayer (M8-15). |
| `assets/ui/fonts/ui_neu_font_jetbrainsmono_regular.ttf` (JetBrains Mono 2.305; licence `ui_neu_font_jetbrainsmono_ofl.txt`) | The JetBrains Mono Project Authors | https://github.com/JetBrains/JetBrainsMono | OFL-1.1 | Debug overlay; fallback for symbols missing in Inter (▸ ⚠). |
| `assets/ui/fonts/ui_neu_font_notosanssc_subset.ttf` (Noto Sans SC 2.004, static wght 400 subset made by `tools/gen_cjk_font.py` from `NotoSansSC[wght].ttf`, SHA-256 a3041811…af0da; licence `ui_neu_font_notosanssc_ofl.txt`) | Adobe / Google (Noto Sans CJK / Source Han Sans) | https://github.com/google/fonts/tree/main/ofl/notosanssc | OFL-1.1 | Simplified Chinese fallback (M7-08). Subset = modified version; it keeps the name Noto Sans SC, which is not the Reserved Font Name ("Source"). |
| `assets/ui/fonts/ui_neu_font_inter_ofl.txt`, `ui_neu_font_rajdhani_ofl.txt`, `ui_neu_font_roboto_ofl.txt`, `ui_neu_font_jetbrainsmono_ofl.txt`, `ui_neu_font_notosanssc_ofl.txt` | (font authors above) | (as above) | OFL-1.1 | Licence texts shipped with the fonts. |
| `assets/aircraft/blue/fighter_t1_la/ac_blu_fighter_t1_la.glb`, `assets/aircraft/blue/fighter_t1_la/ac_blu_fighter_t1_la_lod1.glb`, `assets/aircraft/blue/fighter_t1_la/ac_blu_fighter_t1_la_wreck.glb`, `assets/aircraft/blue/fighter_t1_la/ac_blu_fighter_t1_la_atlas.png`, `assets/aircraft/blue/fighter_t1_la/ac_blu_fighter_t1_la_material.tres`, `assets/aircraft/blue/fighter_t1_la/ac_blu_fighter_t1_la_dmg.tres` | Gonzalo Sánchez (https://sketchfab.com/gonz45c) | "WWII Soviet Plane (with interior)", https://sketchfab.com/3d-models/wwii-soviet-plane-with-interior-7e23e8dd241e4d0798322014ff2079d1 | CC-BY-4.0 (http://creativecommons.org/licenses/by/4.0/) | Modified: interior and pilot removed, reduced from 39,672 to 2,473 triangles, textures baked into one 1024² atlas, repainted in Blue clan colours, national markings removed, LOD1 and wreck chunks added. |
| `assets/ui/fonts/ui_neu_font_inter_ofl.txt`, `ui_neu_font_rajdhani_ofl.txt`, `ui_neu_font_roboto_ofl.txt`, `ui_neu_font_sairastencil_ofl.txt`, `ui_neu_font_jetbrainsmono_ofl.txt`, `ui_neu_font_notosanssc_ofl.txt` | (font authors above) | (as above) | OFL-1.1 | Licence texts shipped with the fonts. |

Original hand-written resources (no generator, no source file): `assets/palette/pal_neu_surface.gdshader`, `assets/palette/pal_neu_material.tres`
(shared palette material, original work), `assets/palette/pal_neu_material_dmg.tres` (the same material with
the UVs offset to the charred palette rows: aircraft `_dmg` state), `assets/env/shared/terrain/env_neu_biome_ground.gdshader`
(four-layer biome ground shader of the Act II-IV kits, M7-01). Script-generated assets (including the soundtrack, `tools/gen_music.py`) are listed in
`assets/generated_assets.txt` instead.

Original assets of this project are licensed under the project license (GPL-2.0-only) unless a
separate art license is decided (decision D-5, `docs/01-game-design.md`).

## Third-party code

| Path | Project | Version | License |
|------|---------|---------|---------|
| `addons/gdUnit4/` | gdUnit4 (Mike Schulze), https://github.com/MikeSchulze/gdUnit4 | v6.2.3 | MIT (`addons/gdUnit4/LICENSE`) |
| `addons/webrtc_native/` | webrtc-native (Godot Engine contributors), https://github.com/godotengine/webrtc-native, with libdatachannel, libjuice, Mbed TLS, libsrtp, usrsctp, plog | 1.2.2-stable | MIT, MPL-2.0, GPL-2.0-or-later, BSD-3-Clause (`addons/webrtc_native/README.md`); shipped with the game; Android files changed by `tools/patch_webrtc_entropy.py` |
