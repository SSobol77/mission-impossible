#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Release version consistency and release notes (M8-08, docs/08-build-release.md §5).

The single source of truth is project.godot application/config/version (SemVer MAJOR.MINOR.PATCH).
Everything else that carries a version must agree with it:

- export_presets.cfg: version/code of every Android preset = MAJOR*10000 + MINOR*100 + PATCH
  (version/name stays empty so Godot takes config/version);
- export_presets.cfg: iOS application/short_version and application/version stay empty (same reason);
- packaging/flatpak/*.metainfo.xml: the newest <release> entry is this version;
- CHANGELOG.md: a "## [X.Y.Z] - YYYY-MM-DD" section exists (Keep a Changelog).

Usage:
  python3 tools/release.py check [--tag vX.Y.Z]   # exit 1 with one line per problem
  python3 tools/release.py bump X.Y.Z [--date YYYY-MM-DD] [--type stable|development]
  python3 tools/release.py notes [--version X.Y.Z]  # changelog section body, for the GitHub Release
"""

from __future__ import annotations

import argparse
import datetime as dt
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJECT = "project.godot"
PRESETS = "export_presets.cfg"
METAINFO = "packaging/flatpak/io.github.ssobol77.SkyClans.metainfo.xml"
CHANGELOG = "CHANGELOG.md"

SEMVER = re.compile(r"^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$")
VERSION_LINE = re.compile(r'^config/version="([^"]*)"$', re.M)
RELEASE_TAG = re.compile(r'<release version="([^"]+)" date="([^"]+)" type="([^"]+)">')
CHANGELOG_SECTION = re.compile(r"^## \[(\d+\.\d+\.\d+)\] - (\d{4}-\d{2}-\d{2})$", re.M)


def version_code(version: str) -> int:
    """Android versionCode for a SemVer string (docs/08 §5). Minor and patch must stay below 100."""
    match = SEMVER.match(version)
    if match is None:
        raise ValueError(f"not a MAJOR.MINOR.PATCH version: {version!r}")
    major, minor, patch = (int(part) for part in match.groups())
    if minor > 99 or patch > 99:
        raise ValueError(f"minor and patch must be <= 99 for the versionCode scheme: {version}")
    return major * 10000 + minor * 100 + patch


def read(root: Path, rel: str) -> str:
    return (root / rel).read_text(encoding="utf-8")


def write(root: Path, rel: str, text: str) -> None:
    (root / rel).write_text(text, encoding="utf-8")


def project_version(root: Path) -> str:
    match = VERSION_LINE.search(read(root, PROJECT))
    if match is None:
        raise ValueError(f"{PROJECT}: no config/version line")
    return match.group(1)


def preset_sections(text: str) -> list[tuple[str, str, int, int]]:
    """(name, platform, start, end) of every [preset.N] + [preset.N.options] block pair."""
    headers = list(re.finditer(r"^\[preset\.(\d+)\]$", text, re.M))
    sections: list[tuple[str, str, int, int]] = []
    for index, header in enumerate(headers):
        end = headers[index + 1].start() if index + 1 < len(headers) else len(text)
        block = text[header.start() : end]
        name = re.search(r'^name="([^"]*)"$', block, re.M)
        platform = re.search(r'^platform="([^"]*)"$', block, re.M)
        sections.append(
            (name.group(1) if name else "", platform.group(1) if platform else "", header.start(), end)
        )
    return sections


def check(root: Path, tag: str | None) -> list[str]:
    problems: list[str] = []
    try:
        version = project_version(root)
        code = version_code(version)
    except ValueError as err:
        return [str(err)]
    if tag is not None and tag != f"v{version}":
        problems.append(f"tag {tag} does not match {PROJECT} version {version} (expected v{version})")

    presets = read(root, PRESETS)
    for name, platform, start, end in preset_sections(presets):
        block = presets[start:end]
        if platform == "Android":
            found = re.search(r"^version/code=(\d+)$", block, re.M)
            if found is None or int(found.group(1)) != code:
                got = found.group(1) if found else "missing"
                problems.append(f'{PRESETS} "{name}": version/code={got}, expected {code} for {version}')
            if not re.search(r'^version/name=""$', block, re.M):
                problems.append(f'{PRESETS} "{name}": version/name must stay "" (taken from config/version)')
        elif platform == "iOS":
            for key in ("application/short_version", "application/version"):
                if not re.search(rf'^{re.escape(key)}=""$', block, re.M):
                    problems.append(f'{PRESETS} "{name}": {key} must stay "" (taken from config/version)')

    releases = RELEASE_TAG.findall(read(root, METAINFO))
    if not releases:
        problems.append(f"{METAINFO}: no <release> entry")
    elif releases[0][0] != version:
        problems.append(f"{METAINFO}: newest <release> is {releases[0][0]}, expected {version}")

    sections = dict(CHANGELOG_SECTION.findall(read(root, CHANGELOG)))
    if version not in sections:
        problems.append(f'{CHANGELOG}: no "## [{version}] - YYYY-MM-DD" section')
    elif releases and releases[0][0] == version and releases[0][1] != sections[version]:
        problems.append(f"{METAINFO} release date {releases[0][1]} differs from {CHANGELOG} {sections[version]}")
    return problems


def notes(root: Path, version: str) -> str:
    """Body of the CHANGELOG section for version, without its heading."""
    text = read(root, CHANGELOG)
    heading = re.search(rf"^## \[{re.escape(version)}\] - \d{{4}}-\d{{2}}-\d{{2}}$", text, re.M)
    if heading is None:
        raise ValueError(f"{CHANGELOG}: no section for {version}")
    following = re.search(r"^## \[", text[heading.end() :], re.M)
    end = heading.end() + following.start() if following else len(text)
    # Drop trailing link reference definitions ("[1.0.0]: https://...") that belong to the whole file.
    body = re.sub(r"^\[[^\]]+\]: \S+$", "", text[heading.end() : end], flags=re.M)
    return body.strip() + "\n"


def bump(root: Path, version: str, date: str, release_type: str) -> None:
    code = version_code(version)
    old = project_version(root)

    project = read(root, PROJECT)
    write(root, PROJECT, VERSION_LINE.sub(f'config/version="{version}"', project, count=1))

    presets = read(root, PRESETS)
    pieces: list[str] = []
    cursor = 0
    for _name, platform, start, end in preset_sections(presets):
        pieces.append(presets[cursor:start])
        block = presets[start:end]
        if platform == "Android":
            block = re.sub(r"^version/code=\d+$", f"version/code={code}", block, flags=re.M)
        pieces.append(block)
        cursor = end
    pieces.append(presets[cursor:])
    write(root, PRESETS, "".join(pieces))

    metainfo = read(root, METAINFO)
    releases = RELEASE_TAG.findall(metainfo)
    if releases and releases[0][0] == version:
        metainfo = metainfo.replace(
            f'<release version="{version}" date="{releases[0][1]}" type="{releases[0][2]}">',
            f'<release version="{version}" date="{date}" type="{release_type}">',
            1,
        )
    else:
        entry = (
            f'    <release version="{version}" date="{date}" type="{release_type}">\n'
            f"      <description>\n"
            f"        <p>Skies of Clans {version}. Full notes: CHANGELOG.md.</p>\n"
            f"      </description>\n"
            f"    </release>\n"
        )
        metainfo = metainfo.replace("  <releases>\n", "  <releases>\n" + entry, 1)
    write(root, METAINFO, metainfo)

    changelog = read(root, CHANGELOG)
    existing = rf"^## \[{re.escape(version)}\] - \d{{4}}-\d{{2}}-\d{{2}}$"
    if re.search(existing, changelog, re.M):
        # Re-bumping the same version only moves its date (e.g. the day the tag is finally cut).
        changelog = re.sub(existing, f"## [{version}] - {date}", changelog, count=1, flags=re.M)
    elif "## [Unreleased]" in changelog:
        # The Unreleased section becomes the release; a fresh empty Unreleased goes above it.
        changelog = changelog.replace("## [Unreleased]", f"## [Unreleased]\n\n## [{version}] - {date}", 1)
    else:
        changelog = changelog.rstrip("\n") + f"\n\n## [{version}] - {date}\n"
    write(root, CHANGELOG, changelog)
    print(f"release: {old} -> {version} (Android versionCode {code}, metainfo {release_type} {date})")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--root", type=Path, default=ROOT, help=argparse.SUPPRESS)
    sub = parser.add_subparsers(dest="command", required=True)
    p_check = sub.add_parser("check", help="verify every version field agrees with project.godot")
    p_check.add_argument("--tag", help="git tag that must equal v<version> (release workflow)")
    p_bump = sub.add_parser("bump", help="set a new version everywhere")
    p_bump.add_argument("version")
    p_bump.add_argument("--date", default=dt.date.today().isoformat())
    p_bump.add_argument("--type", dest="release_type", default="stable", choices=["stable", "development"])
    p_notes = sub.add_parser("notes", help="print the CHANGELOG section of a version")
    p_notes.add_argument("--version")
    args = parser.parse_args(argv)

    root: Path = args.root
    try:
        if args.command == "check":
            problems = check(root, args.tag)
            for problem in problems:
                print(f"release: {problem}", file=sys.stderr)
            print(f"release: version {project_version(root)}: {len(problems)} problem(s)")
            return 1 if problems else 0
        if args.command == "bump":
            if not SEMVER.match(args.version):
                raise ValueError(f"not a MAJOR.MINOR.PATCH version: {args.version!r}")
            dt.date.fromisoformat(args.date)
            bump(root, args.version, args.date, args.release_type)
            return 0
        sys.stdout.write(notes(root, args.version or project_version(root)))
        return 0
    except ValueError as err:
        print(f"release: {err}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
