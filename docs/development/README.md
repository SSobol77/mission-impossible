# Development records

## Implementation index

`implementation_index.sqlite3` is the full map of the implementation: backlog issues and their
dependencies, every implementation run (who, when, which branch/commit/PR, outcome, tests), every
file each run touched, and the code dependency graph (scripts, scenes, resources, autoloads, tools,
doc links) with the symbols each file declares.

`implementation_index.sql` is a deterministic text dump of the same database. Reviewers read the
dump diff in PRs; CI checks that the dump matches the database (`tools/impl_index.py check`).
Never edit either file by hand: always go through `tools/impl_index.py`.

### Mandatory procedure for every implementation pass

```bash
# 1. Before writing code (refuses to start if dependencies are not done)
RUN=$(python3 tools/impl_index.py run-start --issue M1-03 --branch m1/M1-03-flight-model)

# 2. Implement, test, commit on the issue branch

# 3. After the last code commit of the pass
python3 tools/impl_index.py run-finish --run "$RUN" --base origin/main --outcome done \
    --summary "FlightModel: speed/turn invariants, determinism test" \
    --tests-passed 14 --tests-failed 0 --pr 123
git add docs/development/implementation_index.*
git commit -m "index: record run $RUN for M1-03"
```

Outcomes: `done` (issue → done), `partial` / `failed` (issue stays in progress), `abandoned`
(issue back to planned). After the backlog Markdown changes, run
`python3 tools/impl_index.py import-backlog --gh-repo SSobol77/mission-impossible`.

### Queries

```bash
python3 tools/impl_index.py status                     # progress per milestone, ready issues, open runs
python3 tools/impl_index.py deps M1-03                  # issue: depends on, blocks, files implemented
python3 tools/impl_index.py deps src/flight/flight_model.gd   # file: uses, used by, change history
sqlite3 docs/development/implementation_index.sqlite3 "SELECT * FROM v_module_graph"
```

### Schema (v1)

| Table / view | Content |
|--------------|---------|
| `meta` | schema version, creation time, engine version |
| `milestones`, `issues`, `issue_dependencies` | Backlog imported from `docs/backlog/`, GitHub numbers, status `planned/in_progress/done/blocked/dropped` |
| `decisions` | ADRs and open design decisions with their documents |
| `runs` | One row per implementation pass: issue, kind, branch, base, commit, PR, agent, timestamps, outcome, summary, test counts |
| `artifacts` | Every tracked file: kind (script/scene/resource/test/doc/tool/config/asset), module, active/deleted, first and last run |
| `artifact_changes` | Per run: added/modified/deleted/renamed files with line counts (from `git diff` against the base) |
| `issue_artifacts` | Which files implement which issue |
| `artifact_dependencies` | Code graph: `extends`, `preload`, `load`, `class_ref`, `ext_resource`, `autoload`, `python_import`, `doc_link` |
| `symbols` | `class_name`, functions, signals, constants, enums, exported properties, autoload names, with line numbers |
| `v_ready_issues` | Planned issues whose dependencies are all done |
| `v_milestone_progress` | Done / in progress / total per milestone |
| `v_module_graph` | Module-to-module edge counts (layering checks, see `docs/03-architecture.md` §2) |
| `v_dangling_dependencies` | References to files that do not exist |

Schema changes bump `SCHEMA_VERSION` in `tools/impl_index.py` and add a migration block; the
database refuses to be opened by an older tool.

### Known limits

- The scanner matches GDScript class names and global autoload identifiers after stripping
  comments and quoted strings. It records literal resource constants, the logo, the translations,
  the root audio bus layout and test imports from `tools/`. Direct loads with `%s` or `%d` filename
  substitutions include matching files as possible dependencies. Computed directories, runtime
  paths and local identifier shadowing still require manual review.
- The SQLite file is binary in Git; review happens on the `.sql` dump. Concurrent branches that
  both record runs conflict on the binary file: resolve by taking `main`'s database and re-running
  `run-finish` for the branch's run (runs are reproducible from git history).
