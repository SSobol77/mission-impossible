# Skies of Clans

Pseudo-3D (2.5D) air-combat game built with **Godot 4.8**. Two clans, **Blue** and **Red**, fight a
war in the air and on the ground. The player flies scouts, fighters and bombers through a
mission-based campaign, alone, or a duel against a second player on the same Wi-Fi or phone hotspot, or over the Internet.

Target platforms: **Android** (phones, tablets), **iOS / iPadOS**, **Linux desktop**
(Debian 12+/13, Fedora 40+; x86_64, arm64 optional).

> The repository name `mission-impossible` is internal only and must not become the public product name
> (registered film franchise trademark). Title decision: D-1 in `docs/01-game-design.md` §12. File names and IDs with
> `SkyClans` / `sky-clans` come from the former working title and stay.

## Play on Linux

Open a terminal in the project directory and run one command with Python 3.11 or later.

```text
python3 SkyClans.py
```

The launcher finds Godot 4.8.x or installs a checksum-verified official build on Linux x86_64
in your home directory. First launch may download about 64 MiB for Godot plus any missing Git LFS
assets. A clone with LFS pointers requires Git LFS. Play uses a private import cache so the editor
does not rewrite tracked files. Use `--check` for a 60-frame headless check, `--opengl` for the
compatibility renderer or `--offline` to skip network requests. No pip packages are needed.

[Instrukcja po polsku — pierwsze uruchomienie, PySH i Android Studio](docs/Readme_first.md)

## Play on the Android Studio emulator from Linux

```text
python3 SkyClans.py --android
```

With the [Android SDK and a phone image](docs/08-build-release.md) installed, this builds a
signed debug APK, starts or reuses an emulator, installs the update and opens Skies of Clans.
Use `--avd Pixel_8` to choose a specific virtual device. This mode skips USB phones.

## Documentation map

| Doc | Content |
|-----|---------|
| [docs/01-game-design.md](docs/01-game-design.md) | Game Design Document: vision, pillars, core loop, factions, progression |
| [docs/02-tech-stack.md](docs/02-tech-stack.md) | Stack and Architecture Decision Records (ADRs) |
| [docs/03-architecture.md](docs/03-architecture.md) | Runtime architecture, module contracts, data model, invariants |
| [docs/04-aircraft-units.md](docs/04-aircraft-units.md) | Aircraft classes, weapons, ground units, balance baseline |
| [docs/05-campaign-missions.md](docs/05-campaign-missions.md) | Campaign structure, mission types, mission list, mission data format |
| [docs/06-controls-ux.md](docs/06-controls-ux.md) | Touch / gamepad / keyboard controls, HUD, menus, accessibility |
| [docs/07-performance-budgets.md](docs/07-performance-budgets.md) | Frame, memory, content and size budgets; quality tiers |
| [docs/08-build-release.md](docs/08-build-release.md) | Toolchain, CI, Android/iOS/Linux export and packaging |
| [docs/09-testing-qa.md](docs/09-testing-qa.md) | Test strategy, test levels, device matrix, release gates |
| [docs/10-roadmap.md](docs/10-roadmap.md) | Milestones M0–M9, exit criteria, dependencies |
| [docs/12-multiplayer.md](docs/12-multiplayer.md) | Peer-to-peer duel: links, authority model, protocol, screens, privacy, verification |
| [docs/16-balance-qualification.md](docs/16-balance-qualification.md) | Balance criteria, statistical method, results |
| [docs/assets/](docs/assets/README.md) | Art bible, VFX/animation/video, audio, UI, mission maps, asset catalogue |
| [docs/development/](docs/development/README.md) | Implementation index (SQLite): runs, changed files, code dependency graph |
| [docs/backlog/](docs/backlog/) | Source of truth for GitHub issues, one file per milestone |
| [CLAUDE.md](CLAUDE.md) | Working agreement for AI-assisted implementation |

## Backlog → GitHub

Issues and milestones live as Markdown in `docs/backlog/` and are pushed to GitHub with:

```bash
python3 tools/sync_backlog.py --repo SSobol77/mission-impossible --dry-run   # preview
python3 tools/sync_backlog.py --repo SSobol77/mission-impossible             # apply (idempotent)
```

Requires an authenticated `gh` CLI. The script is idempotent: it matches issues by their stable
ID prefix (e.g. `[M1-03]`) and only creates what is missing, then rewrites dependency IDs into
issue links.

## Developer tools

```bash
# Linux, Godot 4.8 in PATH as `godot`
godot --path . --editor             # open project
godot --path . --headless --import  # import assets (CI does this)
./tools/run_tests.sh                # gdUnit4 headless test run
./tools/lint.sh                     # gdlint + gdformat --check
```

## License

Every source file starts with an SPDX header, e.g. `# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary` (GDScript, Python, shell).

© 2027 Glaeron LLC. All rights reserved. Proprietary, see `LICENSE`: no permission to use, copy, change or distribute the
code and assets. Third-party components keep their own licenses, tracked in `ASSETS_LICENSES.md`.
