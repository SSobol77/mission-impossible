# CLAUDE.md — working agreement

## Source of truth
- Requirements: `docs/` (GDD, architecture, budgets). Work items: GitHub issues generated from `docs/backlog/*.md`.
- Change a backlog item in Markdown first, then run `python3 tools/sync_backlog.py --repo SSobol77/mission-impossible`.
- One issue = one branch = one PR. Branch name: `m<milestone>/<issue-id>-<slug>`, e.g. `m1/M1-03-flight-model`.
- PR title starts with the issue ID: `[M1-03] FlightModel: kinematic arcade flight`; body contains `Closes #<n>`.

## Engine and language
- Godot 4.8.x-stable, standard (non-.NET) build. Do not use APIs newer than the pinned version.
- Statically typed GDScript only. Every variable, parameter and return value typed. No `randf()/randi()`; use `Rng`.
- Gameplay mutation only in `_physics_process`; `_process` is presentation.
- Respect layering in `docs/03-architecture.md` §2. Input devices are read only in `src/input/` and `src/ui/`.
- Numbers that are balance go into `content/**/*.tres`, never into code.
- Source files start with `# SPDX-License-Identifier: GPL-2.0-only`.

## Commands
```bash
./tools/lint.sh                       # gdformat --check + gdlint
./tools/run_tests.sh                  # gdUnit4 headless, JUnit in build/reports/
godot --headless --path . --import    # reimport assets
godot --headless --path . -s tools/validate_content.gd
python3 tools/sync_backlog.py --validate-only
```

## Definition of Done
See `docs/10-roadmap.md`. Acceptance criteria checkboxes in the issue must be demonstrably met;
tests for logic; CI green; docs updated when contracts or data formats change.
