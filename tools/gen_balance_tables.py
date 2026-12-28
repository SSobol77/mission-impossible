#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Write the balance tables of docs/04-aircraft-units.md from the shipped content (M8-61).

The tables between `<!-- balance:<name> -->` and `<!-- /balance -->` are generated: aircraft
(content/aircraft), ground units and drones (content/units), weapons (content/weapons), upgrades
(content/campaign/economy.tres). Text outside the markers is written by hand.

Usage:
  gen_balance_tables.py            rewrite the tables
  gen_balance_tables.py --check    exit 1 if the document differs from the content
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOC = ROOT / "docs/04-aircraft-units.md"
BLOCK = re.compile(r"(<!-- balance:(\w+) -->\n).*?(<!-- /balance -->)", re.S)

ROLES = ("scout", "stork", "fighter", "biplane", "falcon", "goshawk", "bomber", "condor", "kestrel")
WEAPON_KINDS = ("gun", "missile", "bomb", "rocket", "flak")
UNIT_KINDS = ("AA gun", "SAM", "radar", "tank", "vehicle", "structure")
STORES = {"ir_missile": "IR", "radar_missile": "radar", "bomb_250": "bombs", "glide_bomb": "glide bombs"}

# Defaults of the resource classes for properties that a .tres file leaves out.
AIRCRAFT_DEFAULTS = {"power_scale": 1.0, "armor": 0.0, "secondary_ammo": 0.0, "special_charges": 0.0}
UNIT_DEFAULTS = {"armor": 0.0, "bullet_factor": 1.0, "kind": 0.0, "max_hp": 80.0, "roof_armor": -1.0, "bomb_factor": 1.0}
WEAPON_DEFAULTS = {"kind": 0.0, "blast_radius_m": 0.0, "damage": 8.0, "fire_rate": 14.0, "range_m": 650.0}

Props = dict[str, float | str]


def read_resource(path: Path) -> Props:
    """Scalar properties of the [resource] section: numbers and string names."""
    text = path.read_text(encoding="utf-8").split("[resource]", 1)[1]
    out: Props = {}
    for key, value in re.findall(r"^(\w+) = (.+)$", text, re.M):
        if re.fullmatch(r"-?\d+(\.\d+)?", value):
            out[key] = float(value)
        elif name := re.fullmatch(r'&?"([^"]*)"', value):
            out[key] = name[1]
        else:
            out[key] = value
    return out


def num(value: float | str) -> str:
    return f"{float(value):g}"


def with_defaults(props: Props, defaults: dict[str, float]) -> Props:
    return {**defaults, **props}


def table(header: list[str], rows: list[list[str]]) -> str:
    lines = ["| " + " | ".join(header) + " |", "|" + "---|" * len(header)]
    lines += ["| " + " | ".join(row) + " |" for row in rows]
    return "\n".join(lines) + "\n"


def aircraft_order(path: Path) -> tuple[int, int, str]:
    clan, role, tier = path.stem.split("_")
    return (int(clan == "red"), ROLES.index(role), tier)


def aircraft_table() -> str:
    rows = []
    for path in sorted((ROOT / "content/aircraft").glob("*_t?.tres"), key=aircraft_order):
        p = with_defaults(read_resource(path), AIRCRAFT_DEFAULTS)
        gun = with_defaults(read_resource(ROOT / f"content/weapons/{p['primary_weapon_id']}.tres"), WEAPON_DEFAULTS)
        store = str(p.get("secondary_weapon_id", ""))
        stock = f"{STORES[store]} ×{num(p['secondary_ammo'])}" if store in STORES else "—"
        flares = num(p["special_charges"]) if p.get("special_ability_id") == "flares" else "—"
        turrets = len(re.findall(r'ExtResource\("turret', str(p.get("turrets", ""))))
        rows.append([
            f"`{path.stem}`", " / ".join(num(p[k]) for k in ("min_speed", "cruise_speed", "max_speed")),
            num(p["max_turn_rate"]), f"{num(p['max_hp'])} / {num(p['armor'])}", num(p["power_scale"]),
            f"`{p['primary_weapon_id']}` ({num(float(gun['damage']) * float(gun['fire_rate']) * float(p['power_scale']))}/s)",
            str(turrets) if turrets else "—", stock, flares, f"{num(p['radar_range'])} m",
        ])
    return table(["Aircraft (`id`)", "Speed min / cruise / max", "Turn", "HP / armour", "Power", "Front guns (damage)",
                  "Turrets", "Missiles or bombs", "Flares", "Radar"], rows)


def unit_table() -> str:
    rows = []
    for path in sorted((ROOT / "content/units").glob("*.tres")):
        p = with_defaults(read_resource(path), UNIT_DEFAULTS)
        roof = float(p["roof_armor"])
        armour = num(p["armor"]) if roof < 0 else f"{num(p['armor'])}, guns {num(roof)}"
        rows.append([f"`{path.stem}`", UNIT_KINDS[int(float(p["kind"]))], num(p["max_hp"]), armour,
                     f"{round(float(p['bullet_factor']) * 100)} %",
                     f"{round(float(p['bomb_factor']) * 100)} %",
                     f"`{p['weapon_id']}`" if p.get("weapon_id") else "—"])
    return table(["Unit (`id`)", "Kind", "HP", "Armour", "Gun damage that gets through", "Bomb damage", "Weapon"], rows)


def drone_table() -> str:
    rows = []
    for path in sorted((ROOT / "content/units/drones").glob("*.tres")):
        p = read_resource(path)
        rows.append([f"`{path.stem}`", num(p["max_hp"]), num(p["max_speed"])])
    return table(["Drone (`id`)", "HP", "Top speed (m/s)"], rows)


def weapon_table() -> str:
    rows = []
    for path in sorted((ROOT / "content/weapons").glob("*.tres")):
        p = with_defaults(read_resource(path), WEAPON_DEFAULTS)
        kind = WEAPON_KINDS[int(float(p["kind"]))]
        reach = f"{num(p['blast_radius_m'])} m blast" if kind == "bomb" else f"{num(p['range_m'])} m"
        flight = f"{num(p['projectile_speed'])} m/s, {num(p['fuel_time'])} s" if kind == "missile" else "—"
        decoy = f"{round((1 - float(p.get('decoy_resistance', 1.0))) * 100)} %" if kind == "missile" else "—"
        rows.append([f"`{path.stem}`", kind, num(p["damage"]), num(p["fire_rate"]), reach, flight, decoy])
    return table(["Weapon (`id`)", "Kind", "Damage", "Per second", "Range or blast", "Missile flight", "Fooled by one flare"],
                 rows)


def upgrade_table() -> str:
    p = read_resource(ROOT / "content/campaign/economy.tres")

    def share(gain: str) -> str:
        return f"+{num(round(float(p[gain]) * 100, 2))} %"

    gains = {
        "engine": f"{share('speed_gain')} top speed and {share('turn_gain')} turn rate",
        "armor": f"{share('hp_gain')} HP",
        "weapons": f"{share('power_gain')} damage of every weapon",
    }
    names = {"engine": "Engine", "armor": "Armour", "weapons": "Weapons"}
    rows = []
    for track, gain in gains.items():
        costs = re.findall(r"\d+", str(p[f"{track}_costs"]).split("(", 1)[1])
        rows.append([names[track], gain, " / ".join(costs)])
    return table(["Track", "Per level, of the aircraft's own value", "Credits for level 1 / 2 / 3"], rows)


TABLES = {"aircraft": aircraft_table, "units": unit_table, "drones": drone_table, "weapons": weapon_table,
          "upgrades": upgrade_table}


def render(text: str) -> str:
    found = {name for _open, name, _close in BLOCK.findall(text)}
    if found != set(TABLES):
        raise SystemExit(f"{DOC.name}: expected the blocks {sorted(TABLES)}, found {sorted(found)}")
    return BLOCK.sub(lambda m: m[1] + TABLES[m[2]]() + m[3], text)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="exit 1 if the document is out of date")
    args = parser.parse_args()
    current = DOC.read_text(encoding="utf-8")
    wanted = render(current)
    if current == wanted:
        print("balance tables: up to date")
        return 0
    if args.check:
        print(f"{DOC.relative_to(ROOT)} differs from content/: run python3 tools/gen_balance_tables.py")
        return 1
    DOC.write_text(wanted, encoding="utf-8")
    print(f"wrote {DOC.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
