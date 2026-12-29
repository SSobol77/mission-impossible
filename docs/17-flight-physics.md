# 17 — Flight physics of the slim version

Applies to M8-83 and M8-84. Pilots of **Skies of Clans Lite on a computer** fly this model. The full version, every phone and all AI
aircraft keep the flight of M8-78 (docs/03 §4.2). The switch is `SlimBuild.has_new_flight()`; `-- --slim` turns it on in a project run.

## 1. Goal and comparison

Owner decision 2026-12-29: flying should feel like IL-2 Sturmovik or better, tried in the slim version first. The specification is the owner's
document "Advanced Flight Dynamics Model".

IL-2's source is closed and nobody here has measured it. The comparison rests on what its developers and players publish:
update 2.012 (<https://il2sturmovik.com/news/338/update-2012/>), developer blog 138
(<https://il2sturmovik.com/news/257/dev-blog-138>) and a pilot's review
(<https://stormbirds.blog/2017/09/02/il-2-patch-2-012-flight-model-impressions/>). The method of segments and separated flow follows
M. Selig, "Modeling Full-Envelope Aerodynamics of Small UAVs in Realtime", AIAA 2010-7635.

| Property | Flight of M8-78 | This model |
|---|---|---|
| Body | point mass, nose = flight path | rigid body, six degrees of freedom, moments of inertia |
| Stall | below a speed | above an angle of attack, at any speed; each wing half by itself |
| Spin | none | grows out of stall and yaw, ends with opposite rudder and released stick |
| Warning | none | shaking and sound of the airflow from 82 % of the critical angle |
| Controls | rates | surfaces with travel, speed of movement and hand force that limits them above the corner speed |
| Engine | acceleration | power lag, thrust by speed, torque, slipstream, P-factor, gyroscopic moments |
| Trim | none | automatic within seconds, or a trim wheel |
| Air | wind | density by height, wind, gusts, ground effect |

**Not modelled:** flaps, undercarriage and brakes on the ground (the game has no take-off or landing), engine temperature, mixture and fuel mass,
wake turbulence, icing, black-out of the pilot, loss of single parts of the wing. AI aircraft do not use the model.

## 2. Layers

```
device -> PilotStick (dead zone, curve, filter)      src/input/
       -> ControlIntent (stick, pedals, trim, level)
       -> SegmentDynamics._controls_for  (what the surfaces should do; the level of help acts here and only here)
       -> surfaces with lag and limited rate
       -> forces and moments of every part (r x F)   src/flight/segment_dynamics.gd
       -> rigid body, two steps of 1/120 s per physics tick
```

Invariants:

1. Stick and assistant move control surfaces only. No code sets attitude, rates or path.
2. Dynamic pressure enters once, in the forces. The stick is not scaled with it; `_hand()` limits travel by hinge moment.
3. The complete state is `pack()` (13 numbers) with heading, pitch and bank. Equal state and intents give equal flight, which replays and
   duels need. Gusts are a function of the place.
4. The flight of the full version stays identical to the bit: values shared through `AirframeDynamics` keep 64 bits (no `Vector2`). Compare the hashes of
   `tools/smoke_missions.tscn` before and after a change of the base class.
5. State stays finite: `_limit_air` restarts a broken state and reports it.

## 3. Airframes and sizing

`AirframeDef` (`content/airframes/*.tres`, field `airframe` of `AircraftDef`) holds what can be measured on an aircraft: spans, areas, arms, travel of the
surfaces, propeller. `AirframeSizing` solves mass, drag, thrust, inertia and aileron power from the performance sheet, so that the equations give the
sheet back. A balance change of a speed or a turn rate therefore needs no change of an airframe. The results are masses that fit the slow, tight
flight of the game and are **not** the masses of real aircraft.

- Mass: the wing at its critical angle carries the hardest turn of the sheet at cruising speed.
- Drag and power: full power holds the top speed and accelerates at cruising speed as the sheet says.
- Ailerons: full travel at cruising speed gives the roll rate of the sheet.

## 4. Levels of help

**Switched off for now (M8-85, owner decision 2026-12-29):** the slim version on computers flies without any helper, so that the owner can judge the
physics alone. `SlimBuild.has_flight_aids()` is the one switch (`offers_flight_aids = false`); the full version and phones are not concerned. While it is
off, whatever the settings, the training or the key E say:

- every person flies `by_hand`: the stick moves the elevator, no automatic trim, no automatic feet, no limit of the angle of attack;
- no automatic pull-up, no autopilot at the edge of the area: the edge only warns and is a wall; no lid that levels the nose above the ceiling
  (`ZOOM_ROOM`), there the engine fades out and the aircraft falls back;
- the mouse does not call the assistant. The pointer is the stick and is taken hold of near the middle of the screen; a key takes over again;
- the turns are those of the game (§3), not the real scale of §8, so that only the helpers differ from the flight before;
- the settings and pause menu hide the two rows without effect; duels between games with and without helpers are refused (bit `0x40`).

Not a helper and still there: aim assist and automatic fire of the guns (own settings), the smoothing of keys, and that a key alone pulls 78 % of the
elevator, short of the stall; with a rudder key it pulls all of it.

The rest of this section describes the helpers for the time they are on.

One physics, three levels (`controls/flight_assist`; key E, pause menu, Settings).

| | Arcade (`on`) | Assisted (`manual`) | Simulation (`simulation`) |
|---|---|---|---|
| The stick asks for | turn and climb | angle of attack, roll rate | travel of the elevator, roll rate |
| Trim | automatic | automatic | trim wheel, PageUp / PageDown |
| Feet in a turn | automatic | automatic until the pilot uses the rudder | pilot |
| Torque of the engine | held | trimmed away in 2.5 s | tabs fit cruising power only |
| Over the critical angle | prevented | possible | possible |
| Scale (M8-84) | game (§3) | game (§3) | real (§8) |

`auto` is Arcade with touch or mouse steering and Assisted otherwise. In every level the autopilot takes over for a turn back at the edge of the area
and, with the automatic pull-up on, to end a dive (M8-80).

## 5. Input

`StickCurveDef` per device class in `content/input/`:

```
z = sgn(u) max(0, (|u| - d) / (1 - d))        out = (1 - e) z + e z^3
```

| Device | Dead zone pitch / roll / yaw | Expo | Filter (s) |
|---|---|---|---|
| Flight stick | 0.02 / 0.02 / 0.04 | 0.40 / 0.25 / 0.50 | 0.025 / 0.020 / 0.035 |
| Gamepad | 0.10 / 0.10 / 0.12 | 0.50 / 0.40 / 0.55 | 0.045 / 0.040 / 0.060 |

The dead zone of the two axes of a stick is one circle, so that a small diagonal push is not bent towards an axis; the corners still give full travel on
both. Damaged values (not finite) count as zero. The mouse always flies with the assistant and has its own virtual stick. Touch is not concerned.

Example of the specification for a single axis:
`d` 3 %, `e` 35 %, half way gives 35.5 %. Keys ramp up and return with the setting "smoothness of the controls". A key knows only full travel, so
alone it pulls to the edge of the buffet; together with a rudder key it pulls all the way, which stalls the wing and starts a spin. The stick does the
same in the last tenth of its way. A third axis is taken for the twist of a flight stick once it was seen near its middle.

**Spin recovery:** release the stick, rudder against the rotation, pull out gently when the speed is back.

## 6. Failure modes

| Failure | Containment |
|---|---|
| Not a number in the state | restart in level flight, error in the log |
| Damaged packet of a duel | range checks in `AircraftNetState.read`, clamps in `set_motion` |
| Games with different physics meet | protocol version with bit `0x80`: they refuse each other (docs/12 §4) |
| Assistant stalls the wing | the angle it asks for ends at 88 % of the critical one; after a stall it lowers the nose first |
| New aircraft without an airframe | it keeps the flight of M8-78 |

## 7. Validation

`tools/flight_report.gd` flies every aircraft through the same tests and compares the results with ranges; exit code 1 when one is outside:

```
godot --headless --path . -s tools/flight_report.gd -- [--aircraft blue_fighter_t1,...] [--csv DIR] [--all]
```

| Test | Requirement |
|---|---|
| Level flight, hands off, 20 s | height within 4 m, speed within 3 % |
| Full power / lever back | top speed within 5 %; slowest speed 0.90 to 1.12 of the sheet, no separated flow |
| Step of the ailerons | roll rate within 15 % of the sheet |
| Step of the elevator | turn 0.75 to 1.15 of the sheet, load factor up to the limit of the wing |
| Stick released | roll below 6 deg/s after 2 s |
| Step of the rudder | slip 4 to 22 deg, bank follows |
| Stall and spin | separated flow, one wing deeper than the other, recovery within 2.5 s and 500 m |
| Simulation, hands off 30 s; trim | speed within 10 %; nose follows the wheel |
| Assistant in a full turn | turn 0.88 to 1.03 of the sheet (the biplanes reach 0.89 to 0.94, limited by the safe angle; all others 0.95 or more), no separated flow, height within 25 m |
| Mass + 20 % | turn 0.70 to 0.92 of the turn before |
| Centre of gravity 5 % ahead | nose falls without trim |
| 3000 m against 300 m | larger angle of attack |
| Half the time step | place after 6 s of figures within 8 m |

`--csv` writes telemetry of every tick (`FlightValidation.COLUMNS`: time, step, mass, place, attitude, airspeed, angles, rates, raw stick, surfaces, load, power,
separated flow). The ranges check the model against the sheet of the game, **not** against measurements of real aircraft or of IL-2.
Unit tests: `tests/unit/flight/test_segment_dynamics.gd`, `tests/unit/data/test_airframe_def.gd`, `tests/unit/input/test_pilot_stick.gd`.

## 8. Real scale of the level Simulation (M8-84)

Owner's specification "FDM 6DoF" (TDD 1.0) with 30 balance profiles. Its open decision **D-FDM-01** asks whether the tight turns of the game (82 deg/s
at 64 m/s need 9.4 g) or turns that fit gravity are right. The recommendation there is taken: gravity rules in Simulation; Arcade and
Assisted keep the game. The owner has not confirmed this reading in so many words.

`FlightProfileDef` (`content/flight/profiles/<aircraft>.tres`, field `flight_profile` of `AircraftDef`) holds span, aspect ratio, mass, moments of inertia, polar,
derivatives, travel and speed of the surfaces, power lag. `AirframeSizing` sizes the same segments from it that the game scale uses, so there is one solver
and one set of failure modes. Crewed aircraft have exactly one profile, drones have none.

| | Game scale | Real scale |
|---|---|---|
| Sustained turn of a light fighter | about 80 deg/s | about 11 deg/s |
| Slowest speed | held by the engine | a stall |
| Lever | speed | idle, power for cruising, full power; speed follows |
| Air brake, limit by hand force | yes | no |
| Climb | climb rate of the sheet | spare power |

Rules that are not obvious:

- **Calibration.** `tools/gen_flight_profiles.gd` takes the numbers of the specification and solves the three control derivatives from its own step cases F04 to F06, because
  the printed derivatives and the printed answers do not agree. Status `CALIBRATED`; `QUALIFIED` is left for the owner's decision. `-- --check` compares.
- **Gearing of the elevator** 0.5: the answer to a quarter of the stick (F05) and enough elevator to stall (F03) do not fit on one straight line.
- **Tabs.** Tailplane and rudder are trimmed for cruising power, so that the hands-off aircraft flies straight.
- **Critical angle.** `lift_max` belongs to the trimmed aircraft, therefore the wing alone stalls a little earlier than `lift_max / lift_slope`.
- **Changing the level in flight** changes mass and feel at once; speed, place and attitude stay. A new life begins at the game scale and takes the level
  with the first tick.

**Consequence for play.** AI aircraft still turn at the rates of the game. A pilot in Simulation loses every turning fight and has to use speed and
height. The missions are balanced for Arcade and Assisted, not for Simulation.

## 9. Qualification cases

```
python3 tools/flight_qualify.py --all-aircraft --all-cases --legacy-drones --out build/reports/fdm
python3 tools/flight_qualify.py --aircraft blue_biplane_t1 --case F07_BANK_TURN --telemetry
```

Runs the 530 cases of the specification (F01 to F16 for 30 aircraft, S01 to S10 by type, D01 to D04 for 5 drones) and writes `manifest.json` (hashes,
versions), `results.json`, `results.csv`, `junit.xml`. A case without a result is UNDECIDED, never passed. Exit code 0 all passed, 1 failed, 2 blocked or
undecided, 3 the tool failed. The reference numbers come from the specification; they are figures of the game, not measurements of real aircraft.

**Result of 2026-12-29:** 530 PASS, 0 FAIL, 0 BLOCKED, 0 UNDECIDED.

**Changed criterion (owner decision 2026-12-29):** F02 (top speed) flies 180 s instead of the 90 s of the specification. After 90 s six aircraft (Scout T3, Fighter T2 and T3 of both
clans) still gained speed, Blue Scout T3 114 of 126 m/s; it follows from mass and thrust in the specification itself. Range (5 %) and limit of the acceleration are unchanged.
`--full-speed-seconds 90` flies the original case.

## 10. Missions of the slim version

`PROBE_ARGS="-- --slim" python3 tools/balance_qualify.py missions --cells recommended`, scripted pilot in Arcade, criterion Q2 of docs/16.

**Result of 2026-12-29:** 22 of 24 missions PASS.

| Mission | Aircraft | Won | Interval | Median | Verdict |
|---|---|---|---|---|---|
| M01 | `blue_scout_t1` | 8/8 | 68-100 % | 32 s | PASS |
| M02 | `blue_fighter_t1` | 9/10 | 60-98 % | 130 s | PASS |
| M03 | `blue_bomber_t1` | 8/8 | 68-100 % | 188 s | PASS |
| M04 | `blue_bomber_t1` | 8/8 | 68-100 % | 359 s | PASS |
| M05 | `blue_fighter_t1` | 25/40 | 47-76 % | 86 s | UNDECIDED |
| M06 | `blue_fighter_t2` | 8/8 | 68-100 % | 120 s | PASS |
| M07 | `blue_scout_t2` | 8/8 | 68-100 % | 65 s | PASS |
| M08 | `blue_bomber_t2` | 8/8 | 68-100 % | 384 s | PASS |
| M09 | `blue_fighter_t2` | 8/8 | 68-100 % | 239 s | PASS |
| M10 | `blue_bomber_t2` | 8/8 | 68-100 % | 190 s | PASS |
| M11 | `blue_scout_t3` | 8/8 | 68-100 % | 68 s | PASS |
| M12 | `blue_fighter_t3` | 18/24 | 55-88 % | 553 s | PASS |
| M13 | `blue_fighter_t3` | 8/8 | 68-100 % | 264 s | PASS |
| M14 | `blue_bomber_t2` | 8/8 | 68-100 % | 273 s | PASS |
| M15 | `blue_fighter_t3` | 13/25 | 33-70 % | 89 s | FAIL |
| M16 | `blue_scout_t3` | 8/8 | 68-100 % | 105 s | PASS |
| M17 | `blue_bomber_t3` | 8/8 | 68-100 % | 211 s | PASS |
| M18 | `blue_fighter_t3` | 11/13 | 58-96 % | 291 s | PASS |
| M19 | `blue_bomber_t3` | 8/8 | 68-100 % | 220 s | PASS |
| M20 | `blue_bomber_t3` | 8/8 | 68-100 % | 565 s | PASS |
| M21 | `blue_bomber_t1` | 8/8 | 68-100 % | 424 s | PASS |
| M22 | `blue_fighter_t2` | 8/8 | 68-100 % | 166 s | PASS |
| M23 | `blue_bomber_t2` | 8/8 | 68-100 % | 355 s | PASS |
| M24 | `blue_scout_t3` | 8/8 | 68-100 % | 96 s | PASS |

M05 and M15 miss the criterion on **both** flights. The same seeds on the flight of M8-78: M05 29/40 (new 25/40), M15 12/25 (new 13/25). The difference between the flights is
within chance; the missions got harder than in docs/16 §4 before this work, in the full version too. Changing them is a separate balance decision.

The first run failed M05 (1 of 6) and M12 (9 of 19): the autopilot trimmed the elevator as if the aircraft flew level, which cost 7 to 16 % of every banked turn.
It now uses the share of the weight that acts against the lift, damps the yaw of the entry and keeps back some angle of attack while it rolls.
