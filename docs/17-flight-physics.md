# 17 — Flight physics of the slim version

Applies to M8-83. Pilots of **Skies of Clans Lite on a computer** fly this model. The full version, every phone and all AI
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
4. State stays finite: `_limit_air` restarts a broken state and reports it.

## 3. Airframes and sizing

`AirframeDef` (`content/airframes/*.tres`, field `airframe` of `AircraftDef`) holds what can be measured on an aircraft: spans, areas, arms, travel of the
surfaces, propeller. `AirframeSizing` solves mass, drag, thrust, inertia and aileron power from the performance sheet, so that the equations give the
sheet back. A balance change of a speed or a turn rate therefore needs no change of an airframe. The results are masses that fit the slow, tight
flight of the game and are **not** the masses of real aircraft.

- Mass: the wing at its critical angle carries the hardest turn of the sheet at cruising speed.
- Drag and power: full power holds the top speed and accelerates at cruising speed as the sheet says.
- Ailerons: full travel at cruising speed gives the roll rate of the sheet.

## 4. Levels of help

One physics, three levels (`controls/flight_assist`; key E, pause menu, Settings).

| | Arcade (`on`) | Assisted (`manual`) | Simulation (`simulation`) |
|---|---|---|---|
| The stick asks for | turn and climb | angle of attack, roll rate | travel of the elevator, roll rate |
| Trim | automatic | automatic | trim wheel, PageUp / PageDown |
| Feet in a turn | automatic | automatic until the pilot uses the rudder | pilot |
| Torque of the engine | held | trimmed away in 2.5 s | tabs fit cruising power only |
| Over the critical angle | prevented | possible | possible |

`auto` is Arcade with touch or mouse steering and Assisted otherwise. In every level the autopilot takes over for a turn back at the edge of the area
and, with the automatic pull-up on, to end a dive (M8-80).

## 5. Input

`StickCurveDef` per device class in `content/input/`:

```
z = sgn(u) max(0, (|u| - d) / (1 - d))        out = (1 - e) z + e z^3
```

Flight stick and gamepad have their own values for pitch, roll and yaw: dead zone `d`, expo `e`, filter time. Example of the specification:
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
| Assistant in a full turn | no separated flow, height within 25 m |
| Mass + 20 % | turn 0.70 to 0.92 of the turn before |
| Centre of gravity 5 % ahead | nose falls without trim |
| 3000 m against 300 m | larger angle of attack |
| Half the time step | place after 6 s of figures within 8 m |

`--csv` writes telemetry of every tick (`FlightValidation.COLUMNS`: time, step, mass, place, attitude, airspeed, angles, rates, raw stick, surfaces, load, power,
separated flow). The ranges check the model against the sheet of the game, **not** against measurements of real aircraft or of IL-2.
Unit tests: `tests/unit/flight/test_segment_dynamics.gd`, `tests/unit/data/test_airframe_def.gd`, `tests/unit/input/test_pilot_stick.gd`.
