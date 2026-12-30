#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Implementation index: full map of backlog, implementation runs, files and code dependencies.

Database: docs/development/implementation_index.sqlite3
Text dump: docs/development/implementation_index.sql (diffable in review; must match the DB)

Typical implementation pass:

    python3 tools/impl_index.py run-start --issue M1-03 --branch m1/M1-03-flight-model
    ... implement, commit ...
    python3 tools/impl_index.py run-finish --run <id> --base origin/main --outcome done \
        --summary "FlightModel with speed/turn invariants" --tests-passed 12 --tests-failed 0
    git add docs/development/ && git commit -m "index: record run <id>"

Other commands: init, import-backlog, scan, status, deps, dump, check.
Standard library only (Python 3.9+).
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import sqlite3
import subprocess
import sys
from pathlib import Path
from typing import Iterable, Optional

ROOT = Path(__file__).resolve().parent.parent
DB_PATH = ROOT / "docs" / "development" / "implementation_index.sqlite3"
DUMP_PATH = ROOT / "docs" / "development" / "implementation_index.sql"
SCHEMA_VERSION = 1
INDEX_PREFIX = "docs/development/implementation_index."

SCAN_DIRS = ("src", "tests", "content", "assets", "source_assets", "tools", "docs", "packaging", ".github", "i18n")
SCAN_FILES = ("SkyClans.py", "project.godot", "icon.svg", "default_bus_layout.tres", "export_presets.cfg", "CLAUDE.md", "README.md")
SKIP_PARTS = {".godot", ".git", "build", ".venv", "__pycache__", "addons"}
SKIP_NAMES = {".gitkeep", ".gdignore"}

SCHEMA = """
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS meta (
    key   TEXT PRIMARY KEY,
    value TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS milestones (
    id          TEXT PRIMARY KEY,                  -- 'M0'
    title       TEXT NOT NULL,
    description TEXT NOT NULL DEFAULT '',
    gh_number   INTEGER
);

CREATE TABLE IF NOT EXISTS issues (
    id           TEXT PRIMARY KEY,                 -- 'M1-03'
    milestone_id TEXT NOT NULL REFERENCES milestones(id),
    title        TEXT NOT NULL,
    labels       TEXT NOT NULL DEFAULT '[]',       -- JSON array
    gh_number    INTEGER,
    status       TEXT NOT NULL DEFAULT 'planned'
                 CHECK (status IN ('planned','in_progress','done','blocked','dropped')),
    updated_at   TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS issue_dependencies (
    issue_id      TEXT NOT NULL REFERENCES issues(id) ON DELETE CASCADE,
    depends_on_id TEXT NOT NULL REFERENCES issues(id) ON DELETE CASCADE,
    PRIMARY KEY (issue_id, depends_on_id),
    CHECK (issue_id <> depends_on_id)
);

CREATE TABLE IF NOT EXISTS decisions (
    id       TEXT PRIMARY KEY,                     -- 'ADR-001', 'D-5'
    title    TEXT NOT NULL,
    status   TEXT NOT NULL CHECK (status IN ('proposed','accepted','superseded','open','decided')),
    doc_path TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS runs (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    issue_id     TEXT REFERENCES issues(id),       -- NULL for planning / maintenance runs
    kind         TEXT NOT NULL DEFAULT 'implementation'
                 CHECK (kind IN ('planning','implementation','fix','refactor','maintenance')),
    branch       TEXT,
    base_ref     TEXT,
    commit_sha   TEXT,
    pr_number    INTEGER,
    agent        TEXT NOT NULL,
    started_at   TEXT NOT NULL,
    finished_at  TEXT,
    outcome      TEXT CHECK (outcome IN ('done','partial','failed','abandoned')),
    summary      TEXT NOT NULL DEFAULT '',
    tests_passed INTEGER,
    tests_failed INTEGER,
    CHECK (finished_at IS NULL OR outcome IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS artifacts (
    path         TEXT PRIMARY KEY,                 -- repo-relative POSIX path
    kind         TEXT NOT NULL CHECK (kind IN
                 ('script','scene','resource','test','doc','tool','config','asset','other')),
    module       TEXT NOT NULL,                    -- e.g. 'flight', 'core', 'docs', 'tools'
    status       TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','deleted')),
    created_run  INTEGER REFERENCES runs(id),
    last_run     INTEGER REFERENCES runs(id)
);

CREATE TABLE IF NOT EXISTS artifact_changes (
    run_id        INTEGER NOT NULL REFERENCES runs(id) ON DELETE CASCADE,
    path          TEXT NOT NULL REFERENCES artifacts(path),
    change        TEXT NOT NULL CHECK (change IN ('added','modified','deleted','renamed')),
    old_path      TEXT,
    lines_added   INTEGER,
    lines_removed INTEGER,
    PRIMARY KEY (run_id, path)
);

CREATE TABLE IF NOT EXISTS issue_artifacts (
    issue_id TEXT NOT NULL REFERENCES issues(id),
    path     TEXT NOT NULL REFERENCES artifacts(path),
    run_id   INTEGER NOT NULL REFERENCES runs(id),
    PRIMARY KEY (issue_id, path, run_id)
);

-- Code dependency graph; rebuilt for scanned files on every 'scan' / 'run-finish'.
CREATE TABLE IF NOT EXISTS artifact_dependencies (
    from_path TEXT NOT NULL REFERENCES artifacts(path),
    to_path   TEXT NOT NULL,                       -- may point to a not-yet-indexed path
    kind      TEXT NOT NULL CHECK (kind IN
              ('extends','preload','load','class_ref','ext_resource','autoload','python_import','doc_link')),
    PRIMARY KEY (from_path, to_path, kind)
);

CREATE TABLE IF NOT EXISTS symbols (
    path TEXT NOT NULL REFERENCES artifacts(path),
    name TEXT NOT NULL,
    kind TEXT NOT NULL CHECK (kind IN ('class_name','func','signal','const','enum','export','autoload')),
    line INTEGER NOT NULL,
    PRIMARY KEY (path, name, kind)
);

CREATE INDEX IF NOT EXISTS idx_issue_dep_on ON issue_dependencies(depends_on_id);
CREATE INDEX IF NOT EXISTS idx_art_dep_to ON artifact_dependencies(to_path);
CREATE INDEX IF NOT EXISTS idx_changes_path ON artifact_changes(path);
CREATE INDEX IF NOT EXISTS idx_symbols_name ON symbols(name);

-- Issues whose dependencies are all done and which are not started yet.
CREATE VIEW IF NOT EXISTS v_ready_issues AS
SELECT i.id, i.title, i.milestone_id
FROM issues i
WHERE i.status = 'planned'
  AND NOT EXISTS (
      SELECT 1 FROM issue_dependencies d JOIN issues p ON p.id = d.depends_on_id
      WHERE d.issue_id = i.id AND p.status <> 'done');

CREATE VIEW IF NOT EXISTS v_milestone_progress AS
SELECT m.id, m.title,
       COUNT(i.id)                                   AS total,
       SUM(CASE WHEN i.status = 'done' THEN 1 ELSE 0 END)        AS done,
       SUM(CASE WHEN i.status = 'in_progress' THEN 1 ELSE 0 END) AS in_progress
FROM milestones m LEFT JOIN issues i ON i.milestone_id = m.id
GROUP BY m.id ORDER BY CAST(SUBSTR(m.id, 2) AS INTEGER);

CREATE VIEW IF NOT EXISTS v_module_graph AS
SELECT fa.module AS from_module, COALESCE(ta.module, '?') AS to_module, COUNT(*) AS edges
FROM artifact_dependencies d
JOIN artifacts fa ON fa.path = d.from_path
LEFT JOIN artifacts ta ON ta.path = d.to_path
WHERE d.kind <> 'doc_link'
GROUP BY 1, 2;

-- Dependencies pointing at files that do not exist (or were deleted).
CREATE VIEW IF NOT EXISTS v_dangling_dependencies AS
SELECT d.* FROM artifact_dependencies d
LEFT JOIN artifacts a ON a.path = d.to_path AND a.status = 'active'
WHERE a.path IS NULL;
"""

DECISIONS = [
    ("ADR-001", "Pseudo-3D: 3D scene, oblique camera, altitude bands", "accepted", "docs/02-tech-stack.md"),
    ("ADR-002", "Typed GDScript as primary language", "accepted", "docs/02-tech-stack.md"),
    ("ADR-003", "Arcade kinematic flight model", "accepted", "docs/02-tech-stack.md"),
    ("ADR-004", "Data-driven content via Godot Resource", "accepted", "docs/02-tech-stack.md"),
    ("ADR-005", "Renderer: Mobile + Compatibility fallback", "accepted", "docs/02-tech-stack.md"),
    ("ADR-006", "GDExtension only with evidence", "accepted", "docs/02-tech-stack.md"),
    ("ADR-007", "Linux distribution via Flatpak", "accepted", "docs/02-tech-stack.md"),
    ("ADR-008", "iOS build on macOS CI runner", "accepted", "docs/02-tech-stack.md"),
    ("ADR-009", "Determinism and seeded randomness", "accepted", "docs/02-tech-stack.md"),
    ("ADR-010", "Save data format: atomic JSON with schema version", "accepted", "docs/02-tech-stack.md"),
    ("ADR-011", "Crash and error reporting: local logs only, no remote reporter", "accepted", "docs/02-tech-stack.md"),
    ("ADR-012", "Peer-to-peer multiplayer: host-authoritative duel, LAN first", "accepted", "docs/02-tech-stack.md"),
    ("D-1", "Final public title", "open", "docs/01-game-design.md"),
    ("D-2", "Business model", "open", "docs/01-game-design.md"),
    ("D-3", "Red campaign in v1.0 or post-launch", "open", "docs/01-game-design.md"),
    ("D-4", "Tilt controls offered", "open", "docs/01-game-design.md"),
    ("D-5", "Code license: proprietary, Glaeron LLC, all rights reserved", "decided", "docs/01-game-design.md"),
]


# --------------------------------------------------------------------------- helpers


def now() -> str:
    return dt.datetime.now(dt.timezone.utc).replace(microsecond=0).isoformat()


def git(*args: str) -> str:
    proc = subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True, check=False)
    if proc.returncode != 0:
        raise RuntimeError(f"git {' '.join(args)} failed: {proc.stderr.strip()}")
    return proc.stdout


def connect(db_path: Path = DB_PATH) -> sqlite3.Connection:
    db_path.parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(db_path)
    conn.execute("PRAGMA foreign_keys = ON")
    conn.row_factory = sqlite3.Row
    return conn


def ensure_schema(conn: sqlite3.Connection) -> None:
    version = conn.execute("PRAGMA user_version").fetchone()[0]
    if version > SCHEMA_VERSION:
        raise RuntimeError(f"database schema v{version} is newer than this tool (v{SCHEMA_VERSION})")
    conn.executescript(SCHEMA)
    # Future migrations: `if version < 2: ...` blocks go here, in order.
    conn.execute(f"PRAGMA user_version = {SCHEMA_VERSION}")
    conn.execute("INSERT OR REPLACE INTO meta(key, value) VALUES ('schema_version', ?)", (str(SCHEMA_VERSION),))
    conn.execute("INSERT OR IGNORE INTO meta(key, value) VALUES ('created_at', ?)", (now(),))
    conn.execute("INSERT OR REPLACE INTO meta(key, value) VALUES ('engine', 'Godot 4.8.x-stable')")
    conn.executemany("INSERT OR REPLACE INTO decisions(id, title, status, doc_path) VALUES (?,?,?,?)", DECISIONS)


def classify(path: str) -> tuple[str, str]:
    """Return (kind, module) for a repo-relative path."""
    parts = path.split("/")
    suffix = Path(path).suffix.lower()
    if parts[0] == "docs":
        return "doc", "docs"
    if parts[0] == "tests":
        return "test", parts[1] if len(parts) > 2 else "tests"
    if path == "SkyClans.py":
        return "tool", "launcher"
    if parts[0] == "tools":
        return "tool", "tools"
    if parts[0] == "packaging":
        return "config", "packaging"
    if parts[0] == ".github":
        return "config", "ci"
    if parts[0] == "source_assets":
        return "asset", "source_assets"
    if parts[0] == "assets":
        return "asset", parts[1] if len(parts) > 2 else "assets"
    if len(parts) == 1:
        module = "root"
    else:
        module = parts[1] if parts[0] in ("src", "content") and len(parts) > 2 else parts[0]
    if suffix == ".gd":
        return "script", module
    if suffix in (".tscn", ".scn"):
        return "scene", module
    if suffix in (".tres", ".res"):
        return "resource", module
    if suffix in (".md",):
        return "doc", "root"
    if suffix in (".godot", ".cfg", ".yml", ".yaml", ".toml", ".json"):
        return "config", module
    return "other", module


def iter_repo_files() -> Iterable[str]:
    for name in SCAN_FILES:
        if (ROOT / name).is_file():
            yield name
    for top in SCAN_DIRS:
        base = ROOT / top
        if not base.is_dir():
            continue
        for p in sorted(base.rglob("*")):
            rel = p.relative_to(ROOT)
            if p.is_file() and p.name not in SKIP_NAMES and not (set(rel.parts) & SKIP_PARTS) and p.suffix not in (".import", ".uid", ".sqlite3", ".pyc"):
                if rel.as_posix() == DUMP_PATH.relative_to(ROOT).as_posix():
                    continue
                yield rel.as_posix()


# --------------------------------------------------------------------------- dependency scanner

RE_CLASS_NAME = re.compile(r"^\s*class_name\s+([A-Za-z_]\w*)", re.M)
RE_EXTENDS_PATH = re.compile(r'^\s*extends\s+"(res://[^"]+)"', re.M)
RE_EXTENDS_CLASS = re.compile(r"^\s*extends\s+([A-Za-z_]\w*)", re.M)
RE_PRELOAD = re.compile(r'\bpreload\(\s*"(res://[^"]+)"\s*\)')
RE_LOAD = re.compile(r'\b(?:load|ResourceLoader\.load)\(\s*"(res://[^"]+)"')
RE_FUNC = re.compile(r"^\s*(?:static\s+)?func\s+([A-Za-z_]\w*)", re.M)
RE_SIGNAL = re.compile(r"^\s*signal\s+([A-Za-z_]\w*)", re.M)
RE_CONST = re.compile(r"^\s*const\s+([A-Za-z_]\w*)", re.M)
RE_ENUM = re.compile(r"^\s*enum\s+([A-Za-z_]\w*)", re.M)
RE_EXPORT = re.compile(r"^\s*@export\w*(?:\([^)]*\))?\s+var\s+([A-Za-z_]\w*)", re.M)
RE_EXT_RESOURCE = re.compile(r'\[ext_resource[^\]]*\bpath="(res://[^"]+)"')
RE_AUTOLOAD = re.compile(r'^([A-Za-z_]\w*)="\*?(res://[^"]+)"', re.M)
RE_PY_IMPORT = re.compile(r"^\s*(?:from|import)\s+([A-Za-z_][\w.]*)", re.M)
RE_MD_LINK = re.compile(r"\]\((?!https?://|#|mailto:)([^)\s#]+)")


def res_to_rel(res: str) -> str:
    return res[len("res://"):] if res.startswith("res://") else res


def line_of(text: str, pos: int) -> int:
    return text.count("\n", 0, pos) + 1


def build_class_map(files: list[str]) -> dict[str, str]:
    class_map: dict[str, str] = {}
    for rel in files:
        if rel.endswith(".gd"):
            text = (ROOT / rel).read_text(encoding="utf-8", errors="replace")
            for m in RE_CLASS_NAME.finditer(text):
                class_map[m.group(1)] = rel
    return class_map


def build_autoload_map() -> dict[str, str]:
    """Only starred autoloads expose global GDScript identifiers."""
    text = (ROOT / "project.godot").read_text(encoding="utf-8")
    section = re.search(r"^\[autoload\]\s*$(.*?)(?=^\[|\Z)", text, re.M | re.S)
    if not section:
        return {}
    return {m[1]: res_to_rel(m[2]) for m in RE_AUTOLOAD.finditer(section[1]) if '="*' in m[0]}


def scan_file(rel: str, class_map: dict[str, str], autoloads: Optional[dict[str, str]] = None) -> tuple[set[tuple[str, str]], list[tuple[str, str, int]]]:
    """Return (dependencies {(to_path, kind)}, symbols [(name, kind, line)])."""
    path = ROOT / rel
    deps: set[tuple[str, str]] = set()
    syms: list[tuple[str, str, int]] = []
    try:
        text = path.read_text(encoding="utf-8")
    except (UnicodeDecodeError, OSError):
        return deps, syms
    suffix = path.suffix.lower()

    if suffix == ".gd":
        for m in RE_EXTENDS_PATH.finditer(text):
            deps.add((res_to_rel(m.group(1)), "extends"))
        for m in RE_EXTENDS_CLASS.finditer(text):
            if m.group(1) in class_map:
                deps.add((class_map[m.group(1)], "extends"))
        for m in RE_PRELOAD.finditer(text):
            deps.add((res_to_rel(m.group(1)), "preload"))
        for m in RE_LOAD.finditer(text):
            target = res_to_rel(m[1])
            # Expand file-name substitutions against actual resources.
            if "%" not in target:
                deps.add((target, "load"))
            elif "%" not in Path(target).parent.as_posix():
                directory = (ROOT / target).parent
                pattern = re.escape(Path(target).name).replace("%s", ".+").replace("%d", "[0-9]+")
                if directory.is_dir() and directory.resolve().is_relative_to(ROOT):
                    for candidate in directory.iterdir():
                        if candidate.is_file() and re.fullmatch(pattern, candidate.name):
                            deps.add((candidate.relative_to(ROOT).as_posix(), "load"))
        # Match identifiers once, excluding strings and documentation examples.
        code = re.sub(r""""(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|#[^\n]*""", " ", text)
        for name in set(re.findall(r"\b[A-Za-z_]\w*\b", code)):
            if name in class_map and class_map[name] != rel:
                deps.add((class_map[name], "class_ref"))
            if autoloads and name in autoloads and autoloads[name] != rel:
                deps.add((autoloads[name], "autoload"))
        # Resolve literal paths loaded via constants, including scene router destinations.
        for m in re.finditer(r'^\s*const\s+\w+[^=\n]*=\s*"res://([^"%]+)"', text, re.M):
            target = m[1]
            if (ROOT / target).is_file() and target not in {path for path, _ in deps}:
                deps.add((target, "ext_resource"))
        for regex, kind in ((RE_CLASS_NAME, "class_name"), (RE_FUNC, "func"), (RE_SIGNAL, "signal"),
                            (RE_CONST, "const"), (RE_ENUM, "enum"), (RE_EXPORT, "export")):
            for m in regex.finditer(text):
                syms.append((m.group(1), kind, line_of(text, m.start())))
    elif suffix in (".tscn", ".tres"):
        for m in RE_EXT_RESOURCE.finditer(text):
            deps.add((res_to_rel(m.group(1)), "ext_resource"))
    elif rel == "project.godot":
        section = re.search(r"^\[autoload\]\s*$(.*?)(?=^\[|\Z)", text, re.M | re.S)
        if section:
            for m in RE_AUTOLOAD.finditer(section.group(1)):
                deps.add((res_to_rel(m.group(2)), "autoload"))
                syms.append((m.group(1), "autoload", line_of(text, section.start(1) + m.start())))
    elif suffix == ".py":
        if rel == "SkyClans.py":
            deps.update((name, "ext_resource") for name in ("project.godot", "icon.svg", "default_bus_layout.tres"))
        if rel == "tools/android_emulator.py":
            deps.add(("export_presets.cfg", "ext_resource"))
        for m in RE_PY_IMPORT.finditer(text):
            module = m.group(1).replace(".", "/") + ".py"
            if "." in m.group(1) and (ROOT / module).is_file():
                deps.add((module, "python_import"))
                continue
            candidate = f"{Path(rel).parent.as_posix()}/{m.group(1).split('.')[0]}.py"
            if (ROOT / candidate).is_file():
                deps.add((candidate, "python_import"))
            elif rel.startswith("tests/tools/") and "sys.path.insert" in text:
                if m.group(1) == "SkyClans":
                    deps.add(("SkyClans.py", "python_import"))
                    continue
                tool = f"tools/{m.group(1).split('.')[0]}.py"
                if (ROOT / tool).is_file():
                    deps.add((tool, "python_import"))
        for m in re.finditer(r"^def\s+([A-Za-z_]\w*)", text, re.M):
            syms.append((m.group(1), "func", line_of(text, m.start())))
    elif suffix == ".md":
        for m in RE_MD_LINK.finditer(text):
            target = (path.parent / m.group(1)).resolve()
            if target.is_dir():
                continue  # directory links are navigation, not file dependencies
            try:
                deps.add((target.relative_to(ROOT).as_posix(), "doc_link"))
            except ValueError:
                pass
    # Deduplicate symbols (same name/kind keeps first line).
    seen: set[tuple[str, str]] = set()
    unique: list[tuple[str, str, int]] = []
    for name, kind, line in syms:
        if (name, kind) not in seen:
            seen.add((name, kind))
            unique.append((name, kind, line))
    return deps, unique


def rescan(conn: sqlite3.Connection, run_id: Optional[int]) -> int:
    """Full rescan: register all files, rebuild dependency graph and symbols. Returns file count."""
    files = list(iter_repo_files())
    present = set(files)
    class_map = build_class_map(files)
    autoloads = build_autoload_map()
    for rel in files:
        kind, module = classify(rel)
        conn.execute(
            """INSERT INTO artifacts(path, kind, module, status, created_run, last_run)
               VALUES (?, ?, ?, 'active', ?, ?)
               ON CONFLICT(path) DO UPDATE SET kind=excluded.kind, module=excluded.module, status='active'""",
            (rel, kind, module, run_id, run_id),
        )
    for row in conn.execute("SELECT path FROM artifacts WHERE status='active'").fetchall():
        if row["path"] not in present:
            conn.execute("UPDATE artifacts SET status='deleted' WHERE path=?", (row["path"],))
    conn.execute("DELETE FROM artifact_dependencies")
    conn.execute("DELETE FROM symbols")
    for rel in files:
        deps, syms = scan_file(rel, class_map, autoloads)
        conn.executemany("INSERT OR IGNORE INTO artifact_dependencies(from_path, to_path, kind) VALUES (?,?,?)",
                         [(rel, to, kind) for to, kind in sorted(deps) if to != rel])
        conn.executemany("INSERT OR IGNORE INTO symbols(path, name, kind, line) VALUES (?,?,?,?)",
                         [(rel, n, k, ln) for n, k, ln in syms])
    return len(files)


# --------------------------------------------------------------------------- commands


def cmd_init(conn: sqlite3.Connection, _: argparse.Namespace) -> None:
    ensure_schema(conn)
    print(f"schema v{SCHEMA_VERSION} ready: {DB_PATH.relative_to(ROOT)}")


def cmd_import_backlog(conn: sqlite3.Connection, args: argparse.Namespace) -> None:
    sys.path.insert(0, str(ROOT / "tools"))
    import sync_backlog  # noqa: E402  (local tool module)

    ensure_schema(conn)
    milestones = sync_backlog.load_backlog(ROOT / "docs" / "backlog")
    gh_issues: dict[str, int] = {}
    gh_ms: dict[str, int] = {}
    if args.gh_repo:
        gh = sync_backlog.GitHub(args.gh_repo, dry_run=True)
        for item in gh.get_all(f"repos/{args.gh_repo}/issues?state=all"):
            m = sync_backlog.TITLE_ID.match(item["title"])
            if m and "pull_request" not in item:
                gh_issues[m["id"]] = item["number"]
        gh_ms = {m["title"]: m["number"] for m in gh.get_all(f"repos/{args.gh_repo}/milestones?state=all")}
    ts = now()
    backlog_ids: set[str] = set()
    for ms in milestones:
        ms_id = ms.title.split(" ", 1)[0]
        conn.execute(
            """INSERT INTO milestones(id, title, description, gh_number) VALUES (?,?,?,?)
               ON CONFLICT(id) DO UPDATE SET title=excluded.title, description=excluded.description,
               gh_number=COALESCE(excluded.gh_number, milestones.gh_number)""",
            (ms_id, ms.title, ms.description, gh_ms.get(ms.title)),
        )
        for issue in ms.issues:
            backlog_ids.add(issue.id)
            conn.execute(
                """INSERT INTO issues(id, milestone_id, title, labels, gh_number, status, updated_at)
                   VALUES (?,?,?,?,?, 'planned', ?)
                   ON CONFLICT(id) DO UPDATE SET milestone_id=excluded.milestone_id, title=excluded.title,
                   labels=excluded.labels, gh_number=COALESCE(excluded.gh_number, issues.gh_number)""",
                (issue.id, ms_id, issue.title, json.dumps(sorted(issue.labels)), gh_issues.get(issue.id), ts),
            )
    conn.execute("DELETE FROM issue_dependencies")
    for ms in milestones:
        for issue in ms.issues:
            conn.executemany("INSERT INTO issue_dependencies(issue_id, depends_on_id) VALUES (?,?)",
                             [(issue.id, dep) for dep in issue.depends])
    for row in conn.execute("SELECT id FROM issues WHERE status <> 'dropped'").fetchall():
        if row["id"] not in backlog_ids:
            conn.execute("UPDATE issues SET status='dropped', updated_at=? WHERE id=?", (ts, row["id"]))
    print(f"imported {len(milestones)} milestones, {len(backlog_ids)} issues")


def cmd_run_start(conn: sqlite3.Connection, args: argparse.Namespace) -> None:
    ensure_schema(conn)
    if args.issue and not conn.execute("SELECT 1 FROM issues WHERE id=?", (args.issue,)).fetchone():
        raise RuntimeError(f"unknown issue {args.issue}; run import-backlog first")
    open_run = conn.execute("SELECT id FROM runs WHERE finished_at IS NULL AND issue_id IS ?", (args.issue,)).fetchone()
    if open_run:
        raise RuntimeError(f"run {open_run['id']} for {args.issue} is still open; finish it first")
    if args.issue:
        blockers = conn.execute(
            """SELECT d.depends_on_id FROM issue_dependencies d JOIN issues p ON p.id = d.depends_on_id
               WHERE d.issue_id = ? AND p.status <> 'done'""", (args.issue,)).fetchall()
        if blockers and not args.force:
            raise RuntimeError(f"{args.issue} blocked by {[b[0] for b in blockers]} (use --force to override)")
    cur = conn.execute(
        "INSERT INTO runs(issue_id, kind, branch, agent, started_at) VALUES (?,?,?,?,?)",
        (args.issue, args.kind, args.branch, args.agent, now()),
    )
    if args.issue:
        conn.execute("UPDATE issues SET status='in_progress', updated_at=? WHERE id=?", (now(), args.issue))
    print(cur.lastrowid)


def git_changes(base: str) -> list[tuple[str, str, Optional[str], Optional[int], Optional[int]]]:
    """Changes between merge-base(base, HEAD) and HEAD: (path, change, old_path, added, removed)."""
    merge_base = git("merge-base", base, "HEAD").strip()
    numstat: dict[str, tuple[Optional[int], Optional[int]]] = {}
    for line in git("diff", "--numstat", "-M", merge_base, "HEAD").splitlines():
        added, removed, path = line.split("\t", 2)
        if " => " in path:  # rename in numstat: 'a/{x => y}/b' or 'x => y'
            path = re.sub(r"\{[^}]* => ([^}]*)\}", r"\1", path).split(" => ")[-1].replace("//", "/")
        numstat[path] = (None if added == "-" else int(added), None if removed == "-" else int(removed))
    result = []
    for line in git("diff", "--name-status", "-M", merge_base, "HEAD").splitlines():
        fields = line.split("\t")
        if fields[-1].startswith(INDEX_PREFIX) or set(Path(fields[-1]).parts) & SKIP_PARTS:
            continue  # the index records itself only implicitly; vendored addons are not mapped
        code = fields[0][0]
        if code == "R":
            old, new = fields[1], fields[2]
            result.append((new, "renamed", old, *numstat.get(new, (None, None))))
        else:
            change = {"A": "added", "M": "modified", "D": "deleted"}.get(code, "modified")
            result.append((fields[1], change, None, *numstat.get(fields[1], (None, None))))
    return result


def cmd_run_finish(conn: sqlite3.Connection, args: argparse.Namespace) -> None:
    ensure_schema(conn)
    run = conn.execute("SELECT * FROM runs WHERE id=?", (args.run,)).fetchone()
    if run is None:
        raise RuntimeError(f"run {args.run} not found")
    if run["finished_at"]:
        raise RuntimeError(f"run {args.run} already finished")
    sha = git("rev-parse", "HEAD").strip()
    changes = git_changes(args.base) if args.base else []
    rescan(conn, args.run)
    for path, change, old_path, added, removed in changes:
        kind, module = classify(path)
        conn.execute(
            """INSERT INTO artifacts(path, kind, module, status, created_run, last_run) VALUES (?,?,?,?,?,?)
               ON CONFLICT(path) DO UPDATE SET last_run=excluded.last_run,
               status=CASE WHEN ?='deleted' THEN 'deleted' ELSE artifacts.status END""",
            (path, kind, module, "deleted" if change == "deleted" else "active", args.run, args.run, change),
        )
        if change == "added":
            conn.execute("UPDATE artifacts SET created_run=? WHERE path=? AND created_run IS NULL", (args.run, path))
        conn.execute(
            "INSERT OR REPLACE INTO artifact_changes(run_id, path, change, old_path, lines_added, lines_removed) "
            "VALUES (?,?,?,?,?,?)", (args.run, path, change, old_path, added, removed))
        if run["issue_id"]:
            conn.execute("INSERT OR IGNORE INTO issue_artifacts(issue_id, path, run_id) VALUES (?,?,?)",
                         (run["issue_id"], path, args.run))
    conn.execute(
        """UPDATE runs SET finished_at=?, outcome=?, summary=?, commit_sha=?, base_ref=?, pr_number=?,
           tests_passed=?, tests_failed=? WHERE id=?""",
        (now(), args.outcome, args.summary, sha, args.base, args.pr, args.tests_passed, args.tests_failed, args.run),
    )
    if run["issue_id"]:
        status = {"done": "done", "partial": "in_progress", "failed": "in_progress", "abandoned": "planned"}[args.outcome]
        conn.execute("UPDATE issues SET status=?, updated_at=? WHERE id=?", (status, now(), run["issue_id"]))
    conn.commit()
    write_dump(conn)
    print(f"run {args.run} finished ({args.outcome}); {len(changes)} changed files recorded at {sha[:10]}")


def cmd_record_planning(conn: sqlite3.Connection, args: argparse.Namespace) -> None:
    """Record a finished non-issue run (planning/maintenance) covering the current tree."""
    ensure_schema(conn)
    ts = now()
    cur = conn.execute(
        """INSERT INTO runs(issue_id, kind, branch, commit_sha, pr_number, agent, started_at, finished_at,
           outcome, summary) VALUES (NULL, ?, ?, ?, ?, ?, ?, ?, 'done', ?)""",
        (args.kind, args.branch, git("rev-parse", "HEAD").strip(), args.pr, args.agent, ts, ts, args.summary),
    )
    run_id = cur.lastrowid
    count = rescan(conn, run_id)
    for row in conn.execute("SELECT path FROM artifacts WHERE created_run=?", (run_id,)).fetchall():
        conn.execute("INSERT OR IGNORE INTO artifact_changes(run_id, path, change) VALUES (?,?, 'added')",
                     (run_id, row["path"]))
    conn.commit()
    write_dump(conn)
    print(f"run {run_id} ({args.kind}) recorded, {count} files indexed")


def cmd_scan(conn: sqlite3.Connection, _: argparse.Namespace) -> None:
    ensure_schema(conn)
    count = rescan(conn, None)
    conn.commit()
    write_dump(conn)
    print(f"scanned {count} files")


def cmd_status(conn: sqlite3.Connection, _: argparse.Namespace) -> None:
    print("Milestone progress:")
    for r in conn.execute("SELECT * FROM v_milestone_progress"):
        print(f"  {r['title']:<42} {r['done']:>3}/{r['total']:<3} done, {r['in_progress']} in progress")
    print("Ready to start:")
    for r in conn.execute("SELECT * FROM v_ready_issues ORDER BY milestone_id, id LIMIT 15"):
        print(f"  [{r['id']}] {r['title']}")
    open_runs = conn.execute("SELECT id, issue_id, branch FROM runs WHERE finished_at IS NULL").fetchall()
    for r in open_runs:
        print(f"Open run {r['id']}: {r['issue_id']} on {r['branch']}")
    dangling = conn.execute("SELECT COUNT(*) FROM v_dangling_dependencies WHERE kind <> 'doc_link'").fetchone()[0]
    print(f"Dangling code dependencies: {dangling}")


def cmd_deps(conn: sqlite3.Connection, args: argparse.Namespace) -> None:
    target = args.target
    if re.match(r"^M\d+-\d{2,3}$", target):
        print(f"{target} depends on:")
        for r in conn.execute("""SELECT p.id, p.title, p.status FROM issue_dependencies d JOIN issues p
                                 ON p.id=d.depends_on_id WHERE d.issue_id=?""", (target,)):
            print(f"  [{r['id']}] {r['title']} ({r['status']})")
        print("Blocks:")
        for r in conn.execute("""SELECT i.id, i.title, i.status FROM issue_dependencies d JOIN issues i
                                 ON i.id=d.issue_id WHERE d.depends_on_id=?""", (target,)):
            print(f"  [{r['id']}] {r['title']} ({r['status']})")
        print("Files:")
        for r in conn.execute("SELECT DISTINCT path FROM issue_artifacts WHERE issue_id=? ORDER BY path", (target,)):
            print(f"  {r['path']}")
    else:
        print(f"{target} uses:")
        for r in conn.execute("SELECT to_path, kind FROM artifact_dependencies WHERE from_path=? ORDER BY 1",
                              (target,)):
            print(f"  {r['to_path']} ({r['kind']})")
        print("Used by:")
        for r in conn.execute("SELECT from_path, kind FROM artifact_dependencies WHERE to_path=? ORDER BY 1",
                              (target,)):
            print(f"  {r['from_path']} ({r['kind']})")
        print("Changed in runs:")
        for r in conn.execute("""SELECT c.run_id, c.change, r.issue_id, r.commit_sha FROM artifact_changes c
                                 JOIN runs r ON r.id=c.run_id WHERE c.path=? ORDER BY c.run_id""", (target,)):
            print(f"  run {r['run_id']} {r['change']} {r['issue_id'] or '-'} {(r['commit_sha'] or '')[:10]}")


def render_dump(conn: sqlite3.Connection) -> str:
    # Deterministic: iterdump orders by table name and rowid.
    return "\n".join(conn.iterdump()) + "\n"


def write_dump(conn: sqlite3.Connection) -> None:
    DUMP_PATH.write_text(render_dump(conn), encoding="utf-8")


def cmd_dump(conn: sqlite3.Connection, _: argparse.Namespace) -> None:
    write_dump(conn)
    print(f"wrote {DUMP_PATH.relative_to(ROOT)}")


def cmd_check(conn: sqlite3.Connection, _: argparse.Namespace) -> None:
    problems: list[str] = []
    if conn.execute("PRAGMA integrity_check").fetchone()[0] != "ok":
        problems.append("integrity_check failed")
    fk = conn.execute("PRAGMA foreign_key_check").fetchall()
    if fk:
        problems.append(f"{len(fk)} foreign key violations")
    if not DUMP_PATH.is_file() or DUMP_PATH.read_text(encoding="utf-8") != render_dump(conn):
        problems.append(f"{DUMP_PATH.relative_to(ROOT)} out of date (run: tools/impl_index.py dump)")
    open_runs = conn.execute("SELECT COUNT(*) FROM runs WHERE finished_at IS NULL").fetchone()[0]
    if open_runs:
        problems.append(f"{open_runs} unfinished run(s)")
    if problems:
        for p in problems:
            print(f"FAIL: {p}", file=sys.stderr)
        raise SystemExit(1)
    print("OK: index consistent")


MUTATING = {"init", "import-backlog", "run-start", "run-finish", "record-run", "scan"}


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--db", type=Path, default=DB_PATH)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("init")
    s = sub.add_parser("import-backlog")
    s.add_argument("--gh-repo", help="owner/name to fetch GitHub issue/milestone numbers (read-only)")
    s = sub.add_parser("run-start")
    s.add_argument("--issue")
    s.add_argument("--branch", required=True)
    s.add_argument("--kind", default="implementation",
                   choices=["planning", "implementation", "fix", "refactor", "maintenance"])
    s.add_argument("--agent", default="claude")
    s.add_argument("--force", action="store_true", help="start even if dependencies are not done")
    s = sub.add_parser("run-finish")
    s.add_argument("--run", type=int, required=True)
    s.add_argument("--base", help="git ref the branch started from, e.g. origin/main")
    s.add_argument("--outcome", required=True, choices=["done", "partial", "failed", "abandoned"])
    s.add_argument("--summary", required=True)
    s.add_argument("--pr", type=int)
    s.add_argument("--tests-passed", type=int)
    s.add_argument("--tests-failed", type=int)
    s = sub.add_parser("record-run", help="record a finished planning/maintenance run over the current tree")
    s.add_argument("--kind", default="planning", choices=["planning", "maintenance"])
    s.add_argument("--branch", required=True)
    s.add_argument("--summary", required=True)
    s.add_argument("--pr", type=int)
    s.add_argument("--agent", default="claude")
    sub.add_parser("scan")
    sub.add_parser("status")
    s = sub.add_parser("deps")
    s.add_argument("target", help="issue id (M1-03) or repo-relative file path")
    sub.add_parser("dump")
    sub.add_parser("check")
    args = p.parse_args()

    handlers = {
        "init": cmd_init, "import-backlog": cmd_import_backlog, "run-start": cmd_run_start,
        "run-finish": cmd_run_finish, "record-run": cmd_record_planning, "scan": cmd_scan,
        "status": cmd_status, "deps": cmd_deps, "dump": cmd_dump, "check": cmd_check,
    }
    conn = connect(args.db)
    try:
        handlers[args.cmd](conn, args)
        conn.commit()
        if args.cmd in MUTATING:
            write_dump(conn)
    except RuntimeError as exc:
        conn.rollback()
        print(f"error: {exc}", file=sys.stderr)
        return 1
    finally:
        conn.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
