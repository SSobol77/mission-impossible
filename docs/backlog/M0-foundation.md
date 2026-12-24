# M0 — Foundation
milestone: M0 — Foundation
description: Godot 4.8 project skeleton, repository hygiene, lint, tests, CI and Linux export. Exit: CI green, Linux artifact produced.

## [M0-01] Repository hygiene: license, .gitignore, .gitattributes, Git LFS
labels: type:tech, area:ci, prio:P0, size:S
depends: —

**Goal:** Repository is ready for a Godot project with binary assets.

**Scope**
- `.gitignore` for Godot 4 (`.godot/`, `export_credentials.cfg`, `build/`, `.venv/`, `*.tmp`).
- `.gitattributes`: LF line endings for text; LFS for `*.glb *.gltf *.png *.jpg *.webp *.ogg *.wav *.blend *.ttf *.otf`.
- Keep existing GPL-2.0 `LICENSE`; add SPDX header convention (`# SPDX-License-Identifier: GPL-2.0-only`) for source files; add an App Store distribution exception note per decision D-5 if the owner approves. (Superseded 2026-12-24 by M8-18: the game is proprietary.)
- `ASSETS_LICENSES.md` table (asset, author, source URL, license).
- `CHANGELOG.md` (Keep a Changelog).

**Acceptance criteria**
- [ ] `git lfs ls-files` shows a committed test PNG tracked by LFS.
- [ ] `.godot/` never appears in `git status` after opening the project.
- [ ] License file present and referenced in README.

## [M0-02] Create Godot 4.8 project skeleton and directory layout
labels: type:tech, area:core, prio:P0, size:S
depends: M0-01

**Goal:** `project.godot` and the directory layout from `docs/03-architecture.md` §1.

**Scope**
- Godot 4.8.x-stable, renderer `mobile`, fallback to OpenGL 3 enabled, landscape orientation, physics tick 60, max physics steps per frame 4.
- Typed GDScript warnings as errors: `untyped_declaration`, `inferred_declaration` (warn), `unsafe_property_access`, `unsafe_method_access`, `unsafe_cast`, `unsafe_call_argument`.
- Empty `Boot` scene that loads `MainMenu` placeholder.
- `application/config/version = "0.0.1"`.
- Document the exact engine version in `docs/02-tech-stack.md`; track upgrade to first 4.8 patch release.

**Acceptance criteria**
- [ ] `godot --headless --path . --quit` exits 0 without errors or warnings.
- [ ] Directory tree matches the architecture doc.

## [M0-03] Lint and format tooling (gdtoolkit)
labels: type:tech, area:ci, prio:P0, size:S
depends: M0-02

**Scope**
- `requirements-dev.txt` pinning `gdtoolkit` 4.x.
- `gdlintrc` (max line 120, class/function naming rules).
- `tools/lint.sh`: `gdformat --check src tests` + `gdlint src tests`; non-zero exit on failure.

**Acceptance criteria**
- [ ] `./tools/lint.sh` passes on the skeleton and fails on a deliberately mis-formatted file.

## [M0-04] Test framework: gdUnit4 headless
labels: type:test, area:ci, prio:P0, size:M
depends: M0-02

**Scope**
- Vendor gdUnit4 (pinned release compatible with 4.8) into `addons/gdUnit4`.
- `tools/run_tests.sh` running all tests headless, producing JUnit XML in `build/reports/`.
- One sample unit test and one scene test.

**Acceptance criteria**
- [ ] `./tools/run_tests.sh` exits 0 with 2 passing tests, non-zero when a test fails.
- [ ] JUnit XML report generated.

## [M0-05] Core autoloads: Rng, GameClock, Settings, SceneRouter, EventLog
labels: type:feature, area:core, prio:P0, size:M
depends: M0-04

**Goal:** Implement the `core/` services per `docs/03-architecture.md` §3 (SaveService is M5).

**Acceptance criteria**
- [ ] `Rng.seed_mission(42)` then `stream(&"ai").randi()` sequence is identical across runs (unit test).
- [ ] Named streams are independent: consuming `ai` does not change `weapons` sequence (unit test).
- [ ] `GameClock` pause stops `mission_time_s`; time scale applies (unit test).
- [ ] `Settings` persists to `user://settings.cfg` and emits `settings_changed` (integration test).
- [ ] `SceneRouter.goto()` loads a scene asynchronously with a loading screen (scene test).

## [M0-06] CI workflow: lint, import, tests
labels: type:tech, area:ci, prio:P0, size:M
depends: M0-03, M0-04

**Scope**
- `.github/workflows/ci.yml` on push/PR: checkout with LFS, download Godot 4.8 Linux binary from `godotengine/godot-builds` releases with pinned SHA-512, cache it, run lint, `--headless --import`, tests; upload JUnit report.

**Acceptance criteria**
- [ ] CI green on `main`; a failing test makes the workflow red.
- [ ] Godot download verified by checksum; cache hit on second run.
- [ ] CI runs `python3 tools/impl_index.py check` and `python3 tools/sync_backlog.py --validate-only`; a stale index dump fails the build.

## [M0-07] Architecture conformance check
labels: type:tech, area:ci, prio:P1, size:S
depends: M0-06

**Goal:** Enforce layering invariants 1, 3 and 5 from `docs/03-architecture.md` §2.

**Scope:** `tools/check_architecture.py` (stdlib): forbids `Input.` usage outside `src/input/` and `src/ui/`; forbids `randf(`, `randi(`, `randomize(` outside `src/core/rng.gd`; forbids `core/` importing gameplay paths. Run in CI.

**Acceptance criteria**
- [ ] Script fails with file:line output on a seeded violation; passes on clean tree.

## [M0-08] Linux export preset and CI artifact
labels: type:tech, area:platform, prio:P0, size:M
depends: M0-06

**Scope**
- `export_presets.cfg` with `Linux` preset (x86_64, embedded PCK).
- `.github/workflows/build-linux.yml`: install export templates (checksum), export Release, upload `sky-clans-linux-x86_64.tar.gz`.

**Acceptance criteria**
- [ ] Artifact downloads and runs on Debian 13 and Fedora (manual check, documented in PR).

## [M0-09] Issue templates; keep CLAUDE.md commands in sync
labels: type:docs, area:ci, prio:P1, size:S
depends: M0-01

**Context:** PR template and `CLAUDE.md` already exist from the planning commit.

**Acceptance criteria**
- [ ] `.github/ISSUE_TEMPLATE/` has feature, bug and content templates using the backlog structure (Goal, Scope, Acceptance criteria).
- [ ] Every command listed in `CLAUDE.md` exists and works after M0-03…M0-06.

## [M0-10] Asset pipeline: folders, import presets, naming check
labels: type:tech, area:art, prio:P0, size:M
depends: M0-02

**Goal:** Implement `docs/assets/README.md` §1–§3 so asset production can start in parallel with code.

**Scope**
- Folder tree under `assets/` and `source_assets/` (with `.gdignore`).
- Godot import presets per category: glTF (LOD generation on, physics off, materials external), textures (VRAM compressed, mipmaps), audio (loop flags for `*_loop`), SVG UI (scale).
- `tools/check_assets.py` (stdlib): file naming regex per §2, forbids files in `assets/` without a matching source or an `ASSETS_LICENSES.md` entry, reports tri counts of `.glb` (parse glTF JSON accessor counts) against budgets in `docs/assets/11-art-bible.md`.
- Shared palette texture `assets/palette/palette_main.png` (16×16 swatches per art bible §2) and its source.

**Acceptance criteria**
- [ ] `check_assets.py` fails on a mis-named file and on an over-budget test `.glb`; passes on clean tree; runs in CI.
- [ ] Palette PNG generated from a script so hex values in docs and texture cannot drift.
