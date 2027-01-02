# CLAUDE.md — working agreement

## Source of truth
- Requirements: `docs/` (GDD, architecture, budgets). Work items: GitHub issues generated from `docs/backlog/*.md`.
- Change a backlog item in Markdown first, then run `python3 tools/sync_backlog.py --repo SSobol77/mission-impossible`.
- One issue = one branch = one PR. Branch name: `m<milestone>/<issue-id>-<slug>`, e.g. `m1/M1-03-flight-model`.
- Keep a PR a draft until the local checks pass: `ci.yml` skips drafts and runs once when it is marked ready (docs/08 §8).
  Game builds run on the owner's computer; do not start build workflows on GitHub unless asked.
- PR title starts with the issue ID: `[M1-03] FlightModel: kinematic arcade flight`; body contains `Closes #<n>`.

## Implementation index (mandatory)
Every implementation pass is recorded in `docs/development/implementation_index.sqlite3`
(procedure: `docs/development/README.md`):
1. `RUN=$(python3 tools/impl_index.py run-start --issue <ID> --branch <branch>)` before coding.
2. `python3 tools/impl_index.py run-finish --run $RUN --base origin/main --outcome <done|partial|failed|abandoned> --summary "..."` after the last code commit.
3. Commit `docs/development/implementation_index.*` in the same PR. `tools/impl_index.py check` must pass.

## Engine and language
- Godot 4.8.x-stable, standard (non-.NET) build. Do not use APIs newer than the pinned version.
- Statically typed GDScript only. Every variable, parameter and return value typed. No `randf()/randi()`; use `Rng`.
- Gameplay mutation only in `_physics_process`; `_process` is presentation.
- Respect layering in `docs/03-architecture.md` §2. Input devices are read only in `src/input/` and `src/ui/`.
- Numbers that are balance go into `content/**/*.tres`, never into code.
- Source files start with `# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary`.

## Commands
```bash
./tools/lint.sh                       # gdformat --check + gdlint
./tools/run_tests.sh                  # gdUnit4 headless, JUnit in build/reports/
godot --headless --path . --import    # reimport assets
godot --headless --path . -s tools/economy_report.gd    # M7-10 credit curve per act vs. price of every upgrade (break-even star share)
godot --headless --path . -s tools/validate_content.gd   # content rules 1-5 + validate(); -- --dir <res://...> --i18n <res://dir>
python3 tools/check_i18n.py            # M7-08 language files i18n/<tag>.json (JSON, duplicate keys, tag, key set, placeholders) + L6 no literal UI text in src/ui (M8-09)
python3 tools/gen_cjk_font.py [--check] [--source NotoSansSC[wght].ttf]  # Noto Sans SC subset for zh-Hans (downloads the pinned source)
python3 tools/gen_invalid_fixtures.py [--check]  # one-defect fixtures for the validator (tests/fixtures/invalid_content)
./tools/export_linux.sh               # Linux release export + tar.gz with install.sh/uninstall.sh (needs 4.8 templates)
python3 -m unittest tests.tools.test_linux_installer   # M8-02 user-local installer contract (packaging/linux/)
./tools/build_flatpak.sh [--install]  # M8-01 Flatpak bundle from build/linux (after export_linux.sh; needs flatpak-builder, Flathub; icons from assets/branding)
./tools/export_android.sh             # Android arm64 debug APK (needs JDK 17, SDK build-tools, templates)
./tools/export_linux.sh --slim; ./tools/export_android.sh --slim  # M8-82 Skies of Clans Lite for old computers and phones (docs/07 §6.2)
xvfb-run -a godot --rendering-driver opengl3 --path . res://tools/bake_slim_ground.tscn  # M8-82 ground pictures of the slim version (assets/env/slim); run after changing a terrain or a ground shader; BAKE_TERRAINS=ash_coast
./tools/export_android_release.sh [--ci-test-key]  # signed Android App Bundle (Gradle, preset "Android Release"); key from GODOT_ANDROID_KEYSTORE_RELEASE_*, docs/08 §6
./tools/export_ios.sh [--unsigned|--simulator]   # macOS only: Xcode project (preset "iOS") -> unsigned archive, signed IPA (IOS_TEAM_ID, IOS_PROVISIONING_PROFILE_UUID) or iOS Simulator .app, docs/08 §7
tools/ios_simulator_smoke.sh build/ios/simulator/sky-clans.app /tmp/sim iphone ipad   # macOS only: start + main menu on iPhone/iPad simulators (CI: test-ios-simulator.yml, docs/09 §7)
./tools/export_android_emulator.sh    # x86_64 debug APK for the Android Studio emulator, Compatibility renderer (M6-10)
python3 tools/sync_backlog.py --validate-only
python3 tools/impl_index.py status      # progress, ready issues
python3 tools/impl_index.py check       # index integrity + dump in sync
python3 tools/check_architecture.py     # layering rules R1/R3/R5/R6
python3 tools/check_assets.py           # asset naming, provenance, triangle budgets
python3 tools/gen_palette.py [--check]  # palette texture from docs/assets/11-art-bible.md
python3 tools/gen_red_liveries.py [--check]  # M8-35 red campaign map shield (Pillow, numpy)
python3 tools/gen_side_texts.py [--check]  # M8-35 texts of a Red campaign i18n/red/<tag>.json; run after changing any i18n/<tag>.json
python3 tools/gen_placeholder_models.py [--check]  # procedural placeholder .glb models
python3 tools/gen_balance_tables.py [--check]  # M8-61 tables of docs/04 (aircraft, units, drones, weapons, upgrades) from content/; run after changing a balance number
python3 tools/balance_qualify.py missions|roles|duels|difficulty [--only m05,m15] [--csv out.csv]  # M8-63 statistical balance criteria (docs/16); run the affected ones after a balance change
python3 tools/gen_aircraft_lods.py [--check]  # aircraft LOD1 + wreck chunks from each LOD0 (M4-10)
python3 tools/gen_landing_gear.py [--check]  # M8-47 folding landing gear of the aircraft + gear_scene/parked_pitch_deg in content/aircraft; run after changing an airframe
python3 tools/gen_ground_vehicles.py --source DIR [--only TYPE] | --check  # M8-65 tanks, transports, AA tank, gun turret (near + far model) from the owner's files (numpy, scipy, Pillow, fast-simplification; --check needs nothing)
python3 tools/gen_wide_ground.py [--check]  # M8-96 ground pictures of the generated land around the maps (slim version, docs/18)
godot --headless --path . -s tools/gen_wide_rim.gd [-- --check]  # M8-96 heights of the map borders (content/terrain/rim); run after changing a terrain
godot --headless --path . -s tools/gen_wide_roads.gd [-- ash_coast ...] | -- --check  # M8-97 roads and railways of the generated land (content/terrain/roads, docs/18 §3); run after changing a terrain, a rim or content/terrain/<biome>.tres
python3 tools/gen_railway_models.py [--check]  # M8-97 station, platform, level crossing, signal and train models
PROBE_OUT=/tmp/land xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . res://tools/probe_wide_land.tscn -- --slim  # M8-96 pictures and cost of the generated land; PROBE_MAP, PROBE_VIEWS="x,y,z,heading,pitch;..."
python3 -I tools/blend_to_vehicle.py --help  # M8-67 Blender file -> .glb for gen_ground_vehicles.py (needs bpy)
python3 tools/gen_cloud_noise.py [--check]  # M8-99 3D noise and map of the clouds of the slim version (numpy, Pillow; docs/19); CLOUDS=flat|light|full fixes the cost level of a run
python3 tools/gen_arms_layouts.py [--check]  # M8-53 places of pylons, barrels, turrets and bomb bay on every airframe (content/arms); run after changing an airframe
python3 tools/gen_weapon_models.py [--check]  # M4-12 WP-* weapon and munition meshes (art bible §7)
python3 tools/gen_drone_models.py [--check]  # M4-11 Hornet, Static jammer, recon quad drone models (art bible §5)
tools/turntable.sh /tmp/tt assets/aircraft/blue/scout_t1/ac_blu_scout_t1.glb  # turntable GIF for art review
python3 tools/check_silhouettes.py [--sheet /tmp/s.png]  # Red vs Blue top-down silhouettes at 48 px (IoU < 0.80)
LINEUP=air xvfb-run -a godot --rendering-driver opengl3 --resolution 2340x1080 --path . res://tools/silhouette_lineup.tscn -- --out /tmp/lineup  # greyscale screenshot at minimum zoom; LINEUP=ground
python3 tools/gen_test_map.py [--check]  # M1 test map (terrain, river, props, mission markers, map.tscn)
python3 tools/gen_border_kit.py [--check]  # Border Skies kit (props, roads, landmarks, GU depot/factory/airfield) + Act I maps M00-M05
python3 tools/gen_biome_kits.py [--check]  # M7-01 Iron Valley, Ash Coast, Red Citadel kits (16 props, landmarks, ground material, sky, sample tile, kit scene each)
python3 tools/gen_iron_valley_maps.py [--check]  # M7-03 Iron Valley terrain (6 km, 3x3 chunks), Act II maps M06-M10 (markers, convoy lanes, scenery, lights), wagon/cooling tower/bridge span models
python3 tools/gen_ash_coast_maps.py [--check]  # M7-04 Ash Coast terrain (6 km, coast-following grid), Act III maps M11-M15 (sea spawns, beach lanes, patrol boat lane), ship/patrol boat/crane/bunker models
python3 tools/gen_red_citadel_maps.py [--check]  # M7-05 Red Citadel terrain (6 km valley, ridges with passes, citadel plateau), Act IV maps M16-M20 (convoy lane, SAM grid, finale with hangar stop), HQ parts + tunnel gate models
python3 tools/gen_terrain_maps.py [--check]  # M8-27 Dogfight maps Green Plateau and Death Valley from the owner's terrain models (height fields in source_assets/env, numpy, Pillow); --extract reads the original .glb files (scipy)
python3 tools/gen_trees.py [--check] [--only oak_a --sheet /tmp/x.png]  # M8-77 atlas of drawn trees and bushes (numpy, Pillow)
python3 tools/gen_ground_detail.py [--check]  # M8-76 seamless grass, soil and rock of the ground shaders (numpy, Pillow)
godot --headless --path . -s tools/gen_woods.gd [-- --check] [-- m03 ...]  # M8-71 woods.tres of every map; run after changing a map, its markers or a terrain, then the briefing and map pictures
godot --headless --path . -s tools/gen_collision_maps.gd [-- --check] [-- m03 ...]  # M8-36 collision.tres of every map + content/maps/ground; run after changing a map, a prop or a landmark
godot --headless --path . res://tools/probe_collisions.tscn   # M8-36 collision detection cost (budget 0.2 ms/tick)
PROBE_SCREENSHOT_DIR=/tmp/kits xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . res://tools/probe_biome_kits.tscn  # biome kit draw calls/primitives + screenshots + prop line-up; PROBE_KITS=ash_coast PROBE_TIER=low
xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . res://tools/probe_map_render.tscn  # Act I map draw calls/primitives from 8 poses (tier HIGH); PROBE_TIER=low|medium|high, PROBE_MAPS=res://..., PROBE_SCREENSHOT_DIR=/tmp/maps
[PROBE_SIDE=red] [TEXT_SCALE=1.5] [LOCALES="en ru zh-Hans pseudo"] tools/probe_layout.sh /tmp/layout   # M6-08 layout audit of 11 screens x 6 screen shapes (dp, cutout) per language (M7-08; pseudo = +35 % pseudolocalised text), screenshots + layout.jsonl
xvfb-run -a godot --rendering-driver opengl3 --path . res://tools/probe_render_stats.tscn  # draw calls
godot --headless --path . --fixed-fps 120 res://tools/probe_camera_jitter.tscn  # camera jitter (also 30, 60)
godot --headless --path . res://tools/probe_ai_cost.tscn   # CPU cost of 12 AI fighters (budget 2 ms/frame)
godot --headless --path . res://tools/probe_hornets.tscn   # M4-11 CPU cost of 6 Hornets (budget 0.5 ms/frame)
godot --headless --path . res://tools/probe_spawner.tscn   # frame spike of spawning 30 pooled AA guns (budget 4 ms)
godot --headless --path . res://tools/probe_ground_battle.tscn   # 60 lane ground units, tick frame cost (budget 1.5 ms)
godot --headless --path . res://tools/probe_mission_flow.tscn  # menu → (slot picker / Continue) → campaign map → briefing → mission → pause → results → map; keyboard, gamepad, touch
PROBE_TIER=low xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . res://tools/probe_draw_breakdown.tscn  # M6-06 draw calls per category (map, aircraft, ground, missiles, projectiles, fx, ui) on the benchmark
godot --path . -- --benchmark          # M6-05 benchmark (autopilot, 120 s), CSV in user://perf/, then quits; -- --perf-record records every mission
python3 tools/perf_emulator.py --avd sc_medium_phone   # benchmark on the Android Studio emulator, CSV to perf/<avd>/
godot --headless --fixed-fps 60 --path . res://tools/smoke_missions.tscn  # every mission: autopilot 60 s, record + replay hash, no errors
tools/run_mission_probes.sh [3]  # all scripted mission probes of the CI (roles, routes, stars), 3 side by side (~4 min)
PROBE_MISSION=res://content/missions/m01/mission.tres godot --headless --fixed-fps 60 --path . res://tools/probe_mission_route.tscn  # scripted route through the recon targets; PROBE_BAND=0..2
godot --headless --fixed-fps 60 --path . res://tools/probe_mission_roles.tscn  # CAS/strike/escort missions per role (StrikeInputSource, default M03); PROBE_MISSION=res://content/missions/m04/mission.tres PROBE_ROLES=scout,fighter,bomber PROBE_AIRCRAFT=blue_bomber_t2 PROBE_PRIMARY=first|last PROBE_TRACE=1 PROBE_SEED=5 (other mission seed) PROBE_PROFILE=fighter_ace (skill of the scripted pilot) PROBE_NO_WEAPONS=1 (control: no fire, no wingman orders)
xvfb-run -a godot --rendering-driver opengl3 --resolution 2340x1080 --path . res://tools/probe_hud.tscn  # mission HUD cost (budget 1 ms on device); PROBE_SCREENSHOT=/tmp/hud.png PROBE_COLORBLIND=1 PROBE_TEXT_SCALE=1.5
godot --headless --path . -s tools/flight_report.gd -- [--aircraft ids] [--csv DIR] [--all]  # M8-83 test flights of the segment physics (slim version): controls, loop, engine off, glide, restart, stall, spin (docs/17 §7); run after changing an airframe, a speed or a turn rate
godot --headless --path . -s tools/climb_report.gd -- --slim [--aircraft ids] [--pilots gentle,steep,restless,astray] [--trace]  # M8-101 every aircraft climbs to its own ceiling (docs/20) after a gentle, a hard, a repeated pull and a touch of the ailerons: time, bank, speed, shaking (docs/17 §4.5); run after changing trim, engine or airframe
DUEL_MAP=0 DUEL_SECONDS=20 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 30 --resolution 1280x720 --write-movie /tmp/duel.avi --path . res://tools/capture_duel.tscn -- --slim  # M8-100 film of a duel of two AI pilots in one process
godot --headless --path . -s tools/gen_flight_profiles.gd [-- --check]  # M8-84 real scale profiles of the slim version (content/flight/profiles) from tests/fixtures/flight; run after changing an airframe or a speed
CAPTURE_FIGURE=loop CAPTURE_EVERY=60 CAPTURE_OUT=/tmp/loop.png xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --resolution 1280x720 --path . res://tools/capture_aerobatics.tscn -- --slim  # M8-86 contact sheet of a loop or a glide (CAPTURE_FIGURE=glide) in a running mission
KEYS="1+Equal 6+Down" KEYS_SECONDS=24 godot --headless --fixed-fps 60 --path . res://tools/capture_keys.tscn -- --slim  # M8-87 a mission flown by real key events ("Down@75" waits for 75 m/s; KEYS_MISSION, KEYS_AIRCRAFT), prints speed, energy, angles, engine; with xvfb-run, --rendering-driver opengl3 and --write-movie a film
python3 tools/flight_log.py LOG.csv.gz [--from S --to S]  # M8-105 reads a flight log of the slim version (pause menu, docs/17 §11): shakes, sticks without an answer, stalls, slow frames
python3 tools/flight_qualify.py --all-aircraft --all-cases --legacy-drones --out build/reports/fdm  # M8-84 the 530 cases of the owner's flight specification (docs/17 §9)
PROBE_ARGS="-- --slim" tools/run_mission_probes.sh  # the mission probes on the segment physics of the slim version
python3 tools/duel_probe.py [--limit 25] [--seed 1] [--slim]   # M9-08 two headless games play a duel + rematch over ENet on 127.0.0.1; equal results, traffic budget (docs/12 §7)
python3 tools/duel_probe.py --internet   # M9-09 the same duel by room code over WebRTC, with the signalling service run locally (needs `npm ci` in server/signal)
(cd server/signal && npm ci && npm test)   # M9-09 signalling service (Cloudflare Worker) in the local runtime; deployment: server/signal/README.md
python3 tools/patch_webrtc_entropy.py [--check]  # M9-09 Android webrtc-native libraries read /dev/urandom (the released ones freeze the game on old kernels)
python3 tools/cvd_sim.py --check | --image hud.png --out sheet.png   # M7-09 colour-blind palette ΔE under protan/deutan/tritan simulation; 2x2 simulator sheet (Pillow)
PROBE_PER_SIDE=8 PROBE_TIER=medium godot --headless --path . res://tools/probe_particles.tscn  # particles (<= 2,000) + audio voices (<= 24), 16 aircraft + AA
FX_GALLERY_AUTO=1 xvfb-run -a godot --rendering-driver opengl3 --path . res://tools/fx_gallery.tscn  # all VFX, tiers 1/2/3, F = reduce flashes
CAPTURE_SECONDS=45 xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 30 --write-movie /tmp/dogfight.avi --path . res://tools/capture_dogfight.tscn  # gameplay clip (autopilot)
python3 tools/gen_cinematics.py [--check]  # M7-11 real-time cinematics content/cinematics/*.tres (intro, act intros/outros, finale, trailer)
PROBE_TIER=low xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . res://tools/probe_cinematics.tscn  # cinematic frame times vs tier budget; PROBE_CINEMATICS=intro,finale PROBE_SCREENSHOT_DIR=/tmp/cin
tools/capture_trailer.sh /tmp/trailer.mp4 [1920x1080] [60]  # store trailer: Movie Maker capture of the trailer cinematic + ffmpeg H.264; CINEMATIC=<id> CAPTURE_LOCALE=pl
python3 tools/gen_sfx.py [--check]      # procedural SFX library, 97 WAVs (assets/audio/sfx/{combat,engines,cockpit,ui})
python3 tools/gen_music.py [--check] [--only act1,menu]  # M7-06 adaptive soundtrack: 4-stem act tracks, menu, briefing, stingers (OGG via ffmpeg; --check needs only numpy)
python3 tools/gen_icons.py [--check]    # icon set v1, 69 SVGs (assets/ui/icons)
tools/capture_store_screenshots.sh [build/store]   # M8-05 store screenshots (4 devices x en/pl) + Play feature graphic; python3 tools/store_assets.py --check-listing | --check-shots DIR
python3 tools/gen_menu_art.py [--check]  # M8-13 main menu background, emblem, ornament and button frames cut from the owner's design picture (needs opencv; --check does not)
python3 tools/gen_screen_art.py [--check]  # M8-14 campaign map, briefing and hangar art cut from the owner's design pictures (needs opencv; --check does not)
python3 tools/gen_window_art.py [--check]  # M8-15 Multiplayer windows, keys and save slot cards cut from the owner's design pictures (Pillow, numpy)
python3 tools/gen_dialog_art.py [--check]  # M8-17 pause, results, help, credits, cinematics, settings art cut from the owner's design pictures (Pillow, numpy)
python3 tools/gen_finale_art.py [--check]  # M8-20 dogfight setup, campaign report and aircraft swap art cut from the owner's design pictures (Pillow, numpy)
python3 tools/gen_flight_hud_art.py [--check]  # M8-19 flight controls and mission HUD art cut from and drawn after the owner's design picture (Pillow, numpy)
CAPTURE_LABEL=phone CAPTURE_DP=411 CAPTURE_DIR=/tmp xvfb-run -a godot --rendering-driver opengl3 --resolution 2340x1080 --path . res://tools/capture_flight_hud.tscn -- --touch  # M8-19 flight HUD screenshots at rest and in use (tutorial mission); without --touch the computer's instruments
xvfb-run -a godot --rendering-driver opengl3 --resolution 640x360 --path . res://tools/gen_briefing_art.tscn  # M8-14 briefing terrain pictures + aircraft side views; run after changing a map, its markers or an airframe; BRIEFING_MISSIONS=m01,m02
xvfb-run -a godot --rendering-driver opengl3 --resolution 640x360 --path . res://tools/gen_map_pictures.tscn  # M9-14 pictures of the skirmish maps (duel and Dogfight setup)
python3 tools/gen_app_icons.py [--check]  # M8-03/M8-13 app icons + traced icon.svg from source_assets/branding (needs "vtracer<1"; --check does not): Android adaptive/legacy, iOS 1024, Play 512, Linux 64-512 (assets/branding)
python3 tools/gen_store_pages.py [--check]  # M8-08 Skies of Clans privacy policy + terms HTML for glaeron.com (docs/store/web/skies-of-clans/)
python3 tools/release.py check [--tag vX.Y.Z] | bump X.Y.Z [--date D] | notes   # M8-08 version fields + release notes (docs/release/README.md)
python3 tools/check_ui_theme.py         # no per-control theme overrides (T1, docs/assets/14-ui.md §7)
godot --headless --path . -s tools/gen_theme.gd [-- --check]   # assets/ui/ui_neu_theme_main.tres from UiTheme.build()
godot --headless --path . -s tools/icon_sheet.gd -- --size 32 --out /tmp/icons.png   # icon review sheet (colour + greyscale)
godot --headless --path . -s tools/gen_bus_layout.gd   # default_bus_layout.tres from AudioDirector.ensure_buses()
PROBE_TOUCH_DEMO=1 PROBE_SCREENSHOT=/tmp/s.png xvfb-run -a godot --rendering-driver opengl3 --resolution 2340x1080 --path . res://tools/capture_screenshot.tscn -- --touch
python3 -m unittest discover -s tests/tools   # tests of the Python tools
```

## Definition of Done
See `docs/10-roadmap.md`. Acceptance criteria checkboxes in the issue must be demonstrably met;
tests for logic; CI green; docs updated when contracts or data formats change.
