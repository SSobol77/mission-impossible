#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
"""Generate the real-time cinematics (M7-11): `content/cinematics/<id>.tres` (CinematicDef).

Cinematics follow `docs/assets/12-vfx-animation-video.md` §6: VID-INTRO, VID-ACT1..4,
VID-ACT-END-1..4, VID-FINALE (campaign, `CinematicSchedule`) and VID-TRAILER (captured for the
stores with `tools/capture_trailer.sh`). Each one is a generated mission map, camera shots, moving
actor models (aircraft and ground units from the shipped glTF files), pooled effects and localised
subtitle lines. Every position is a map marker id plus an offset in metres, so shots and paths follow
the terrain heights of the generated maps; `CinematicDef.validate()` (content validator) checks that
every marker exists. Text keys must exist in every `i18n/<tag>.json` (validator rule 5).

Usage: python3 tools/gen_cinematics.py [--check]
"""

from __future__ import annotations

import argparse
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "content" / "cinematics"

Vec = tuple[float, float, float]

SCRIPTS = {
    "def": "res://src/data/cinematic/cinematic_def.gd",
    "shot": "res://src/data/cinematic/cinematic_shot_def.gd",
    "actor": "res://src/data/cinematic/cinematic_actor_def.gd",
    "line": "res://src/data/cinematic/cinematic_line_def.gd",
    "event": "res://src/data/cinematic/cinematic_event_def.gd",
}

MODELS = {
    "blue_fighter": "res://assets/aircraft/blue/fighter_t2/ac_blu_fighter_t2.glb",
    "blue_fighter_t3": "res://assets/aircraft/blue/fighter_t3/ac_blu_fighter_t3.glb",
    "blue_bomber": "res://assets/aircraft/blue/bomber_t2/ac_blu_bomber_t2.glb",
    "blue_bomber_t3": "res://assets/aircraft/blue/bomber_t3/ac_blu_bomber_t3.glb",
    "blue_scout": "res://assets/aircraft/blue/scout_t2/ac_blu_scout_t2.glb",
    "red_fighter": "res://assets/aircraft/red/fighter_t2/ac_red_fighter_t2.glb",
    "heavy_tank": "res://assets/ground/vehicles/heavy_tank/gu_neu_heavy_tank.glb",
    "battle_tank": "res://assets/ground/vehicles/battle_tank/gu_neu_battle_tank.glb",
    "tank_destroyer": "res://assets/ground/vehicles/tank_destroyer/gu_neu_tank_destroyer.glb",
    "howitzer": "res://assets/ground/vehicles/howitzer/gu_neu_howitzer.glb",
    "truck": "res://assets/ground/vehicles/truck/gu_neu_truck.glb",
    "armoured_car": "res://assets/ground/vehicles/armoured_car/gu_neu_armoured_car.glb",
}

SUBTITLE, TITLE = 0, 1


@dataclass
class Shot:
    start: float
    duration: float
    from_marker: str
    from_offset: Vec
    to_marker: str
    to_offset: Vec
    look_marker: str
    look_offset: Vec
    look_to_marker: str
    look_to_offset: Vec
    fov: float = 55.0


@dataclass
class Actor:
    model: str
    start: float
    duration: float
    lane: str = ""
    reverse: bool = False
    lane_offset: Vec = (0.0, 0.0, 0.0)
    points: list[tuple[str, Vec]] = field(default_factory=list)
    count: int = 1
    formation: Vec = (30.0, 0.0, 30.0)
    more: list[str] = field(default_factory=list)  # further models, the copies take turns


@dataclass
class Line:
    start: float
    duration: float
    text_key: str
    speaker_key: str = ""
    style: int = SUBTITLE


@dataclass
class Event:
    time: float
    marker: str
    offset: Vec = (0.0, 0.0, 0.0)
    effect: str = "fx_exp_gnd_l"
    scale: float = 1.0


@dataclass
class Cinematic:
    id: str
    title_key: str
    mission: str
    length: float
    music: str = ""
    weather: str = ""
    shots: list[Shot] = field(default_factory=list)
    actors: list[Actor] = field(default_factory=list)
    lines: list[Line] = field(default_factory=list)
    events: list[Event] = field(default_factory=list)


def orbit(start: float, duration: float, marker: str, a: Vec, b: Vec, look: Vec = (0.0, 0.0, 0.0),
          fov: float = 55.0) -> Shot:
    """A shot that moves from `marker + a` to `marker + b` looking at `marker + look`."""
    return Shot(start, duration, marker, a, marker, b, marker, look, marker, look, fov)


def blasts(marker: str, start: float, count: int = 3, spacing: float = 0.8, spread: float = 18.0,
           scale: float = 1.0) -> list[Event]:
    """A chain of large ground explosions around a marker."""
    offsets = [(0.0, 0.0, 0.0), (spread, 0.0, -spread * 0.6), (-spread, 0.0, spread * 0.5),
               (spread * 0.4, 0.0, spread), (-spread * 0.7, 0.0, -spread)]
    return [Event(start + i * spacing, marker, offsets[i % len(offsets)], "fx_exp_gnd_l", scale) for i in range(count)]


def act_title(act: int, length: float) -> list[Line]:
    return [Line(0.5, 4.5, f"ACT_{act}_TITLE", style=TITLE), Line(5.0, 4.0, f"ACT_{act}_SUBTITLE", style=TITLE)]


def cinematics() -> list[Cinematic]:
    out: list[Cinematic] = []
    # VID-INTRO (60 s): the border seen from above like a map table, Red armour crossing the ford,
    # the Blue squadron taking off.
    out.append(Cinematic(
        "intro", "CIN_INTRO_TITLE", "m03", 60.0, "act1", "",
        shots=[
            Shot(0.0, 14.0, "capture_ford", (0, 1700, 450), "capture_ford", (0, 1350, 220),
                 "capture_ford", (0, 0, 0), "capture_ford", (0, 0, -250), 50.0),
            Shot(14.0, 18.0, "capture_ford", (-50, 17, 62), "capture_ford", (62, 13, 52),
                 "capture_ford", (-72, 2, 0), "capture_ford", (30, 3, -4), 48.0),
            Shot(32.0, 16.0, "spawn_blue_player", (90, 14, 260), "spawn_blue_player", (160, 70, 40),
                 "spawn_blue_player", (0, 6, 120), "spawn_blue_player", (0, 140, -700), 52.0),
            Shot(48.0, 12.0, "spawn_blue_player", (-320, 300, -900), "spawn_blue_player", (-220, 340, -1700),
                 "spawn_blue_player", (0, 230, -1300), "spawn_blue_player", (0, 260, -2200), 50.0),
        ],
        actors=[
            # The road over the pontoon bridge, 14 m/s: the first tank is on the bridge when the second shot begins.
            Actor("heavy_tank", 4.0, 48.0, points=[
                ("capture_ford", (-214, 0, -57)), ("capture_ford", (-124, 0, 6)), ("capture_ford", (-78, 0, 0)),
                ("capture_ford", (78, 0, 0)), ("capture_ford", (276, 0, 300))],
                  count=8, formation=(0, 0, 24),
                  more=["battle_tank", "tank_destroyer", "howitzer"]),
            Actor("blue_fighter", 33.0, 27.0, points=[
                ("spawn_blue_player", (0, 3, 200)), ("spawn_blue_player", (0, 30, -250)),
                ("spawn_blue_player", (0, 200, -1200)), ("spawn_blue_player", (0, 280, -2500))],
                count=3, formation=(28, 0, 30)),
        ],
        lines=[
            Line(1.0, 5.0, "CIN_INTRO_TITLE", style=TITLE),
            Line(6.5, 7.0, "CIN_INTRO_L1"),
            Line(15.0, 7.5, "CIN_INTRO_L2"),
            Line(23.0, 8.0, "CIN_INTRO_L3", "RADIO_SPEAKER_COMMAND"),
            Line(33.0, 8.0, "CIN_INTRO_L4", "RADIO_SPEAKER_COMMAND"),
            Line(49.0, 9.0, "CIN_INTRO_L5"),
        ],
    ))
    # VID-ACT1..4 (24-26 s): title card of the act, then a flyover of its biome.
    out.append(Cinematic(
        "act_1", "ACT_1_TITLE", "m01", 24.0, "act1", "",
        shots=[
            Shot(0.0, 12.0, "spawn_blue_player", (0, 260, 300), "ford_2", (220, 210, 260),
                 "ford_1", (0, 0, 0), "ford_3", (0, 0, 0)),
            Shot(12.0, 12.0, "ford_3", (-320, 180, 220), "ford_4", (-120, 150, -180),
                 "ford_4", (0, 0, 0), "ford_4", (0, 0, -600)),
        ],
        actors=[Actor("blue_scout", 2.0, 22.0, points=[
            ("ford_1", (0, 120, 0)), ("ford_2", (0, 120, 0)), ("ford_3", (0, 120, 0)), ("ford_4", (0, 120, 0))],
            count=2, formation=(24, 0, 26))],
        lines=act_title(1, 24.0) + [Line(12.5, 9.0, "CIN_ACT_1_L1")],
    ))
    out.append(Cinematic(
        "act_2", "ACT_2_TITLE", "m06", 26.0, "act2", "",
        shots=[
            Shot(0.0, 13.0, "convoy_road_start", (-160, 70, 220), "aa_centre", (500, 90, 260),
                 "convoy_road_start", (-300, 0, 0), "aa_centre", (0, 0, 0)),
            Shot(13.0, 13.0, "area_convoy", (300, 420, 700), "area_convoy", (-500, 380, 500),
                 "area_convoy", (0, 0, 0), "aa_west", (0, 0, 0)),
        ],
        actors=[Actor("truck", 0.0, 26.0, lane="lane_convoy_road", count=4, formation=(0, 0, 24),
                      more=["armoured_car"])],
        lines=act_title(2, 26.0) + [Line(13.5, 10.0, "CIN_ACT_2_L1")],
    ))
    out.append(Cinematic(
        "act_3", "ACT_3_TITLE", "m11", 26.0, "act3", "",
        shots=[
            Shot(0.0, 13.0, "spawn_blue_player", (-200, 220, 200), "radar_cape", (-400, 200, 300),
                 "radar_cape", (0, 0, 0), "sam_cape", (0, 0, 0)),
            Shot(13.0, 13.0, "radar_harbour", (-500, 260, 500), "radar_harbour", (-300, 220, -200),
                 "radar_harbour", (0, 0, 0), "target_radar_north", (0, 0, 0)),
        ],
        actors=[Actor("blue_scout", 1.0, 25.0, points=[
            ("spawn_blue_player", (0, 150, 0)), ("radar_cape", (-200, 160, 0)),
            ("radar_harbour", (-250, 170, 0)), ("target_radar_north", (-150, 170, 0))], count=2)],
        lines=act_title(3, 26.0) + [Line(13.5, 10.0, "CIN_ACT_3_L1")],
    ))
    out.append(Cinematic(
        "act_4", "ACT_4_TITLE", "m16", 26.0, "act4", "",
        shots=[
            Shot(0.0, 13.0, "spawn_blue_player", (150, 60, 250), "spawn_blue_player", (300, 220, -500),
                 "spawn_blue_player", (0, 120, -400), "target_gate", (0, 0, 0)),
            Shot(13.0, 13.0, "target_road", (-400, 320, 400), "target_gate", (-300, 300, 600),
                 "target_gate", (0, 0, 0), "target_gate", (0, 60, -300)),
        ],
        actors=[Actor("blue_bomber_t3", 0.0, 26.0, points=[
            ("spawn_blue_player", (0, 220, 0)), ("target_road", (0, 260, 0)), ("target_gate", (0, 300, 200))],
            count=3, formation=(40, 0, 45))],
        lines=act_title(4, 26.0) + [Line(13.5, 10.0, "CIN_ACT_4_L1")],
    ))
    # VID-ACT-END-1..4 (15 s): the act's key target destroyed.
    out.append(Cinematic(
        "act_end_1", "CIN_ACT_END_1_TITLE", "m05", 15.0, "act1", "",
        shots=[orbit(0.0, 15.0, "area_bridgehead", (-420, 220, 320), (320, 200, 380))],
        actors=[Actor("blue_bomber", 0.0, 12.0, points=[
            ("area_bridgehead", (-700, 240, 900)), ("area_bridgehead", (700, 260, -900))], count=3,
            formation=(40, 0, 40))],
        events=blasts("area_bridgehead", 4.0, 5, 0.9, 40.0, 1.6),
        lines=[Line(7.0, 7.5, "CIN_ACT_END_1_L1")],
    ))
    out.append(Cinematic(
        "act_end_2", "CIN_ACT_END_2_TITLE", "m10", 15.0, "act2", "",
        shots=[orbit(0.0, 15.0, "area_bridge", (-450, 200, 300), (380, 180, 260), (0, 20, 0))],
        actors=[Actor("blue_bomber", 0.0, 11.0, points=[
            ("area_bridge", (0, 260, 1100)), ("area_bridge", (0, 260, -900))], count=3, formation=(40, 0, 40))],
        events=[e for i, span in enumerate(("bridge_span_1", "bridge_span_2", "bridge_span_3"))
                for e in blasts(span, 4.5 + i * 1.1, 2, 0.5, 14.0, 1.4)],
        lines=[Line(7.0, 7.5, "CIN_ACT_END_2_L1")],
    ))
    out.append(Cinematic(
        "act_end_3", "CIN_ACT_END_3_TITLE", "m15", 15.0, "act3", "",
        shots=[orbit(0.0, 15.0, "area_fortress", (-380, 240, 420), (360, 220, 360))],
        actors=[Actor("blue_bomber_t3", 0.0, 12.0, points=[
            ("area_fortress", (-900, 280, 800)), ("area_fortress", (900, 300, -700))], count=3,
            formation=(40, 0, 40))],
        events=blasts("area_fortress", 4.0, 5, 0.8, 45.0, 1.6),
        lines=[Line(7.0, 7.5, "CIN_ACT_END_3_L1")],
    ))
    out.append(Cinematic(
        "act_end_4", "CIN_ACT_END_4_TITLE", "m19", 15.0, "act4", "res://content/weather/night.tres",
        shots=[orbit(0.0, 15.0, "radar_citadel", (-420, 200, 360), (300, 220, 420))],
        actors=[Actor("blue_fighter_t3", 0.0, 10.0, points=[
            ("radar_citadel", (-800, 120, 700)), ("radar_citadel", (700, 160, -700))], count=2)],
        events=blasts("radar_citadel", 3.5, 3, 0.7, 15.0, 1.2) + blasts("sam_citadel", 5.5, 2, 0.6, 12.0, 1.2),
        lines=[Line(7.0, 7.5, "CIN_ACT_END_4_L1")],
    ))
    # VID-FINALE (60 s): the citadel falls, the squadron flies home past the last airfield.
    out.append(Cinematic(
        "finale", "CIN_FINALE_TITLE", "m20", 60.0, "finale", "",
        shots=[
            Shot(0.0, 14.0, "area_airfield", (200, 120, 300), "area_citadel", (300, 400, 1400),
                 "area_airfield", (0, 0, -400), "area_citadel", (0, 40, 0), 50.0),
            orbit(14.0, 18.0, "area_citadel", (-500, 300, 500), (450, 260, 450), (0, 30, 0)),
            Shot(32.0, 16.0, "area_airfield", (-300, 30, 200), "area_airfield", (250, 40, 180),
                 "area_airfield", (-200, 60, -300), "area_airfield", (300, 80, 200), 50.0),
            Shot(48.0, 12.0, "area_airfield", (0, 120, 400), "area_airfield", (0, 900, 1400),
                 "area_airfield", (0, 0, 0), "area_airfield", (0, 0, -1200), 55.0),
        ],
        actors=[
            Actor("blue_bomber_t3", 2.0, 20.0, points=[
                ("area_airfield", (0, 260, -200)), ("area_citadel", (0, 300, 600)), ("area_citadel", (0, 320, -700))],
                count=3, formation=(42, 0, 45)),
            Actor("blue_fighter_t3", 30.0, 22.0, points=[
                ("area_airfield", (-900, 60, -600)), ("area_airfield", (0, 50, 0)),
                ("area_airfield", (900, 90, 700))], count=5, formation=(26, 0, 22)),
        ],
        events=blasts("hq_command", 17.0, 3, 0.7, 14.0, 1.5) + blasts("hq_comms", 19.0, 3, 0.7, 14.0, 1.5)
        + blasts("hq_power", 21.0, 3, 0.7, 14.0, 1.5) + blasts("area_citadel", 23.5, 5, 0.6, 60.0, 2.2),
        lines=[
            Line(2.0, 9.0, "CIN_FINALE_L1", "RADIO_SPEAKER_COMMAND"),
            Line(15.0, 7.0, "CIN_FINALE_L2"),
            Line(24.0, 7.0, "CIN_FINALE_L3"),
            Line(33.0, 9.0, "CIN_FINALE_L4", "RADIO_SPEAKER_COMMAND"),
            Line(49.0, 9.0, "CIN_FINALE_L5", style=TITLE),
        ],
    ))
    # VID-TRAILER (45 s): store trailer, captured with Movie Maker (tools/capture_trailer.sh).
    out.append(Cinematic(
        "trailer", "CIN_TRAILER_TITLE", "m20", 45.0, "finale", "",
        shots=[
            Shot(0.0, 9.0, "area_airfield", (0, 30, 260), "area_airfield", (120, 90, -200),
                 "area_airfield", (0, 20, -300), "area_citadel", (0, 100, 0), 48.0),
            Shot(9.0, 12.0, "aa_west", (-300, 220, 600), "aa_east", (300, 240, 600),
                 "area_citadel", (-300, 100, 0), "area_citadel", (300, 100, 0), 50.0),
            orbit(21.0, 14.0, "area_citadel", (-450, 260, 450), (420, 240, 420), (0, 30, 0)),
            Shot(35.0, 10.0, "area_airfield", (0, 80, 300), "area_airfield", (0, 500, 1100),
                 "area_airfield", (0, 40, -200), "area_airfield", (0, 0, -1300), 55.0),
        ],
        actors=[
            Actor("blue_fighter_t3", 1.0, 20.0, points=[
                ("area_airfield", (0, 40, 0)), ("area_airfield", (0, 160, -900)),
                ("area_citadel", (-300, 200, 600)), ("area_citadel", (300, 220, -400))], count=3),
            Actor("red_fighter", 8.0, 16.0, points=[
                ("aa_east", (500, 240, -500)), ("aa_west", (-500, 220, 600))], count=2, formation=(30, 0, 30)),
            Actor("blue_bomber_t3", 18.0, 18.0, points=[
                ("area_citadel", (0, 300, 900)), ("area_citadel", (0, 320, -800))], count=3, formation=(42, 0, 45)),
        ],
        events=[Event(14.0, "aa_east", (0, 220, 300), "fx_exp_air_l", 1.4), Event(15.5, "aa_west", (0, 210, 200),
                                                                               "fx_exp_air_m", 1.2)]
        + blasts("hq_command", 25.0, 3, 0.6, 14.0, 1.6) + blasts("area_citadel", 27.0, 5, 0.6, 60.0, 2.2),
        lines=[
            Line(1.0, 7.0, "CIN_TRAILER_L1", style=TITLE),
            Line(10.0, 9.0, "CIN_TRAILER_L2", style=TITLE),
            Line(22.0, 9.0, "CIN_TRAILER_L3", style=TITLE),
            Line(36.0, 8.5, "CIN_TRAILER_L4", style=TITLE),
        ],
    ))
    return out


def _vec(v: Vec) -> str:
    return "Vector3(%s, %s, %s)" % tuple(_num(x) for x in v)


def _num(x: float) -> str:
    return str(int(x)) if float(x).is_integer() else repr(float(x))


def render(c: Cinematic) -> str:
    ext: list[tuple[str, str, str]] = [(t, p, i) for t, p, i in [
        ("Script", SCRIPTS["def"], "1_def"), ("Script", SCRIPTS["shot"], "2_shot"),
        ("Script", SCRIPTS["actor"], "3_actor"), ("Script", SCRIPTS["line"], "4_line"),
        ("Script", SCRIPTS["event"], "5_event"),
        ("PackedScene", f"res://content/missions/{c.mission}/map.tscn", "6_map")]]
    if c.music:
        ext.append(("Resource", f"res://content/audio/music/{c.music}.tres", "7_music"))
    if c.weather:
        ext.append(("Resource", c.weather, "8_weather"))
    model_ids: dict[str, str] = {}
    for actor in c.actors:
        for model in (actor.model, *actor.more):
            if model not in model_ids:
                model_ids[model] = f"{10 + len(model_ids)}_{model}"
                ext.append(("PackedScene", MODELS[model], model_ids[model]))
    lines: list[str] = ['[gd_resource type="Resource" script_class="CinematicDef" format=3]', ""]
    for kind, path, rid in ext:
        lines.append(f'[ext_resource type="{kind}" path="{path}" id="{rid}"]')
    lines.append("")
    subs: dict[str, list[str]] = {"shot": [], "actor": [], "line": [], "event": []}
    for i, s in enumerate(c.shots):
        rid = f"Shot_{i}"
        subs["shot"].append(rid)
        lines += [f'[sub_resource type="Resource" id="{rid}"]', 'script = ExtResource("2_shot")',
                  f"start_s = {_num(s.start)}", f"duration_s = {_num(s.duration)}",
                  f'from_marker = &"{s.from_marker}"', f"from_offset = {_vec(s.from_offset)}",
                  f'to_marker = &"{s.to_marker}"', f"to_offset = {_vec(s.to_offset)}",
                  f'look_marker = &"{s.look_marker}"', f"look_offset = {_vec(s.look_offset)}",
                  f'look_to_marker = &"{s.look_to_marker}"', f"look_to_offset = {_vec(s.look_to_offset)}",
                  f"fov = {_num(s.fov)}", ""]
    for i, a in enumerate(c.actors):
        rid = f"Actor_{i}"
        subs["actor"].append(rid)
        lines += [f'[sub_resource type="Resource" id="{rid}"]', 'script = ExtResource("3_actor")',
                  f'model = ExtResource("{model_ids[a.model]}")']
        if a.more:
            models = ", ".join(f'ExtResource("{model_ids[m]}")' for m in a.more)
            lines.append(f"more_models = Array[PackedScene]([{models}])")
        if a.lane:
            lines += [f'lane = &"{a.lane}"']
            if a.reverse:
                lines.append("reverse = true")
            if a.lane_offset != (0.0, 0.0, 0.0):
                lines.append(f"lane_offset = {_vec(a.lane_offset)}")
        else:
            markers = ", ".join(f'&"{m}"' for m, _ in a.points)
            offsets = ", ".join(", ".join(_num(x) for x in o) for _, o in a.points)
            lines += [f"markers = Array[StringName]([{markers}])", f"offsets = PackedVector3Array({offsets})"]
        lines += [f"start_s = {_num(a.start)}", f"duration_s = {_num(a.duration)}", f"count = {a.count}",
                  f"formation = {_vec(a.formation)}", ""]
    for i, ln in enumerate(c.lines):
        rid = f"Line_{i}"
        subs["line"].append(rid)
        lines += [f'[sub_resource type="Resource" id="{rid}"]', 'script = ExtResource("4_line")',
                  f"start_s = {_num(ln.start)}", f"duration_s = {_num(ln.duration)}", f'text_key = &"{ln.text_key}"']
        if ln.speaker_key:
            lines.append(f'speaker_key = &"{ln.speaker_key}"')
        if ln.style != SUBTITLE:
            lines.append(f"style = {ln.style}")
        lines.append("")
    for i, e in enumerate(c.events):
        rid = f"Event_{i}"
        subs["event"].append(rid)
        lines += [f'[sub_resource type="Resource" id="{rid}"]', 'script = ExtResource("5_event")',
                  f"time_s = {_num(round(e.time, 3))}", f'effect = &"{e.effect}"', f'marker = &"{e.marker}"',
                  f"offset = {_vec(tuple(round(x, 3) for x in e.offset))}", f"scale = {_num(e.scale)}", ""]

    def arr(script: str, ids: list[str]) -> str:
        inner = ", ".join(f'SubResource("{rid}")' for rid in ids)
        return f'Array[ExtResource("{script}")]([{inner}])'

    lines += ["[resource]", 'script = ExtResource("1_def")', f'id = &"{c.id}"', f'title_key = &"{c.title_key}"',
              'map_scene = ExtResource("6_map")']
    if c.weather:
        lines.append('weather = ExtResource("8_weather")')
    if c.music:
        lines.append('music = ExtResource("7_music")')
    lines += [f"length_s = {_num(c.length)}", f"shots = {arr('2_shot', subs['shot'])}",
              f"actors = {arr('3_actor', subs['actor'])}", f"lines = {arr('4_line', subs['line'])}",
              f"events = {arr('5_event', subs['event'])}", ""]
    return "\n".join(lines)


def outputs() -> dict[Path, str]:
    return {OUT_DIR / f"{c.id}.tres": render(c) for c in cinematics()}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="fail if a generated file is missing or differs")
    args = parser.parse_args(argv)
    stale: list[str] = []
    for path, text in outputs().items():
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != text:
                stale.append(str(path.relative_to(ROOT)))
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
    if stale:
        print("gen_cinematics: stale (run tools/gen_cinematics.py): " + ", ".join(stale), file=sys.stderr)
        return 1
    print(f"gen_cinematics: {len(outputs())} cinematics {'up to date' if args.check else 'written'}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
