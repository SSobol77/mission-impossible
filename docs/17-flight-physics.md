# 17 — Flight physics of the slim version

Applies to M8-83 to M8-89. Pilots of **Skies of Clans Lite on a computer** fly this model; AI aircraft there keep the simple flight of M8-78 within the
limits of the same wing and engine (§10). The full version and every phone keep the flight of M8-78 unchanged (docs/03 §4.2). The switch is `SlimBuild.has_new_flight()`; `-- --slim` turns it on in a project run.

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
| Engine | acceleration | power from 0 %, on and off, revolutions, blades with their own angle of attack, governor, windmilling, torque, slipstream, P-factor, gyroscopic moments |
| Trim | none | automatic within seconds, or a trim wheel |
| Air | wind | density by height, wind, gusts, ground effect |

**Still simplified or missing:**

- no flaps, take-off, landing, brakes; no engine temperature, mixture or fuel; no wake turbulence, icing, black-out, loss of single parts of the wing;
- one switch for all engines of an aircraft, no failure of a single engine;
- a propeller is one blade element at 75 % of the radius; a jet is an idle, a lag and a windmill, not a compressor map;
- speeds are those of the game sheet and of the owner's specification: the Mustang flies 331 km/h at most, the real one about 700;
- AI aircraft are a point mass with real limits of turn, speed and climb; the change between height bands is a curve, not a flown manoeuvre;
- the moments of inertia come from statistics of built aircraft, not from the specification (§8);
- torque, P-factor, swirl and gyroscopic moment of a single propeller reach the airframe with 4 % of their size (`SegmentDynamics.SIDE_EFFECTS`), so that a loop
  flown with the stick alone stays on its axis; all of it would need the rudder all the time;
- power by weight of the engines comes from the role of the aircraft (330 W/kg, bombers 190; jets 0.5 and 0.28 of their weight), not from the specification, which names none;
- lever at the idle stop cuts the engine off; a real one would go on idling there.

**Rework (M8-86, owner decision 2026-12-29 22:04).** The owner flew the model of M8-84 and refused it: the aircraft fell to a side at the top of a loop, the
power did not begin at nothing, the engine could not be stopped, the propeller turned the same at every speed, and the turns of the game were still there.
Since then there is one scale, the real one; the fast turns of the game are forbidden in this version, for opponents as well.

Causes of the fall at the top of a loop, all three faults of the model and not of the pilot:

1. The side force of the propeller disc (P-factor) grew without a limit with the angle of attack and turned the nose. It is capped now (`CROSS_FLOW`).
2. The wing gave up at once and one half before the other. The flow separates over a range of angles now (`stall_width_deg`, 9 to 16 deg by type), the lift moves aft with it
   (`STALL_SHIFT`), so that the nose drops instead of a wing.
3. The end of the way of a key, mouse or gamepad was full elevator, deep in the stall. It was 62 % then, 50 % since M8-87 (`ControlIntent.PULL_BY_HAND`), all of it with the pedals.

**Second rework (M8-87, owner decision 2026-12-30 00:40).** The owner flew M8-86 in the training mission: no loop even at full power, no visible propeller, no loss of
speed without power. All three were true. The tests had begun the loop at top speed; the mission begins at 230 km/h and 54 % power, and the player has only keys.

1. **Thrust.** The power had been derived from the drag at top speed, about 120 W/kg. Full power brought 5 km/h in 5 s. It comes from the profile now (`power_loading`);
   a coarse stop of the blades and a limiter of the revolutions keep the top speed. Full thrust at 240 km/h: 9.4 kN instead of 4.9 kN.
2. **Fall to a side.** The side effects of the propeller added up over the 15 s of a slow loop to more than 90 deg. They are damped (see above), and a held key pulls 50 % instead of
   62 % of the elevator, below the critical angle.
3. **No power.** The propeller went on turning at 400 rpm with 120 N of drag. The lever at its stop cuts the engine now, the compression stops the blades within about 6 s, and they
   brake with 650 to 850 N. A trimmed aircraft whose nose nobody holds lowers it and trades height for speed; held level it loses 14 % of its speed in 6 s.
4. **Picture.** 66 deg of blade way between two pictures at 30 per second looked like a standing propeller (`PropellerVisual`, §3).

Since then the same flights are repeated with real key events in the real mission: `tools/capture_keys.tscn`.

**Third rework (M8-88, owner decision 2026-12-30 10:42).** The owner flew M8-87: with the engine off the speed did not drop but rose, and full power out of a glide at
135 km/h gave no push. Both were true, measured with key events in the training mission:

1. **Glide.** Hands off, the fighter went from 230 to 277 km/h. The slipstream on the tail holds the nose up; with the engine off it is gone, the nose falls and the aircraft
   trims itself for a higher speed. A real builder tilts the engine down against that. `SegmentDynamics._rig` now finds the height of the thrust line at which the
   aircraft trims itself at 0.89 of the cruising speed without power (`GLIDE_SPEED`, at most `HIGHEST_LINE`). Full power takes half of this moment away, so the nose rises.
   Blades that stood at a coarse angle braked with 600 to 900 N; without oil pressure they fall back to 0.2 rad, nearly across the wind.
2. **Power.** The start took 1.6 s with the blades braking (up to -2900 N), full thrust 4 s. Now the engine catches after 0.3 s on the starter, the governor keeps the blades
   ahead of the flow, and the key moves the lever through in half a second. Thrust at 40 m/s: 12 kN about 1.8 s after the key, 0.5 of the weight.
3. **Slipstream on the wing.** The part of the wing behind the disc gets more lift when there is more slipstream than in cruising flight (`_blown_lift`).
4. **Seat.** `EngineFeel` measures the push that is new to the pilot. The camera falls back and widens with it, shakes when the engine catches, the sound swells, and
   `EngineStartFx` throws puffs out of the exhausts. Presentation only.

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

1. Stick, assistant and autopilot move control surfaces and the engine lever only. No code sets attitude, rates or path.
2. Dynamic pressure enters once, in the forces. The stick is not scaled with it; `_hand()` limits travel by hinge moment.
3. The complete state is `pack()` (16 numbers, of which 5 belong to the engine) with heading, pitch and bank, and what the autopilot holds. Equal state and intents give equal flight, which replays and
   duels need. Gusts are a function of the place.
4. The flight of the full version stays identical to the bit: values shared through `AirframeDynamics` keep 64 bits (no `Vector2`). Compare the hashes of
   `tools/smoke_missions.tscn` before and after a change of the base class.
5. State stays finite: `_limit_air` restarts a broken state and reports it.

## 3. Airframes, sizing, engine

`AirframeDef` (`content/airframes/*.tres`, field `airframe` of `AircraftDef`) holds what can be measured on an aircraft: spans, areas, arms, travel of the
surfaces, propeller, width of the stall. `FlightProfileDef` (§8) holds mass, inertia, polar and derivatives. `AirframeSizing` joins both: power is what holds the top
speed of the sheet against the drag. A change of a speed in the sheet therefore needs no change of an airframe, only a new run of the profiles.

`PowerPlant` (`src/flight/power_plant.gd`) is the engine with its propeller or turbine. State: revolutions, blade angle or spin, inflow, power, ignition.

| Part | Model |
|---|---|
| Lever | 0 to 100 % power. At 0 the engine is cut off, off the stop the starter turns it again (`follow_lever`); key I goes before the lever |
| Power | `power_loading`, `thrust_loading` of the profile; blades sized for cruising speed. At top speed coarse stop and limiter leave the thrust that holds it |
| Blades | lift and drag from their own angle of attack, with inflow of the disc; they stall like a wing |
| Governor | holds the revolutions that belong to the lever by turning the blades; a fixed propeller has none |
| Revolutions | torque of the engine minus torque of the blades and friction, over the moment of inertia of the shaft |
| Engine off | the compression stops the propeller at a coarse angle, then the blades fall back across the wind and brake; only a steep dive turns them again. With several engines the blades feather |
| Start | 0.3 s with the starter after the first turns (jet 1 s), then the power of the lever |
| Effects on the aircraft | torque on the body, gyroscopic moment, slipstream on tail and rudder, side force of the disc, more lift of the wing behind it, thrust line above the centre of gravity |

**On the screen** (`PropellerVisual`): blades as they are up to 120 rpm, above that arcs as an open shutter sees them. Their width follows the real revolutions, their
turning stays below 3.4 per second, so that 30 pictures a second never show it backwards. Standing blades can be seen.

Without power the airframes glide 5 to 15 m for a metre of height; a pilot by hand in the slim version 3.4 to 8.6 m (§4.6).

### 3.1 Air by height, top speeds and ceilings (M8-100, M8-101, owner decision 2026-12-31 06:00)

`HighAir.of(def)` (`src/flight/high_air.gd`) holds functions of the height for one type of aircraft, so replays and duels need no state for them. Every type has the top speed and the
ceiling of its own prototype, from `content/flight/figures/<id>.tres` ([20-aircraft-figures.md](20-aircraft-figures.md)).

| Height | Air and engine |
|---|---|
| to 400 m (`LOW`) | as accepted with M8-88, bit for bit |
| 400 to 1800 m | the thrust grows to `climb_boost` times (1.1 to 1.9, balance: time to the ceiling); the speeds begin to grow |
| to the height of the top speed | the same pressure needs `stretch()` times the speed, quickly at first (at most 0.05 per 100 m, else a climbing jet cannot finish a loop), until the aircraft flies the top speed of its prototype at the real height of that speed; above it `stretch()` stays |
| last 100 m to the ceiling | the engine loses 85 % of its thrust, the airframe shakes lightly while it still climbs (up to 0.8 of the stall buffet from 15 m/s, nothing below 2 m/s; M8-106: a steady shake in level flight was taken for a fault), the screen says "Ceiling reached" in place of the band, the speed falls and the aircraft sinks back gently |
| ceiling | nobody passes; a zoom is slowed over 2.5 s, without a hit against a lid |

The controls feel as low down because the pressure is the same. All speeds that belong to a pressure (stiff controls, corner speed, end of a dive, speed of the autopilot) are multiplied
by `stretch()`. The autopilot stores its speed without it and holds at most the height where the fading begins. **Near the ground the aircraft stay slower than the real ones** (La-5FN 331 km/h, not 570):
maps and missions are made for that. Verification: `test_high_air.gd` flies all 30 aircraft at the height of the top speed at full power; measured 2026-12-31 within 1.5 % of the prototype (limit 3 %).

Gusts near the ground are `Gusts` (`src/flight/gusts.gd`), a frozen field that the wind carries.

## 4. Levels of help

**Switched off for now (M8-85, owner decision 2026-12-29):** the slim version on computers flies without any helper, so that the owner can judge the
physics alone. `SlimBuild.has_flight_aids()` is the one switch (`offers_flight_aids = false`); the full version and phones are not concerned. While it is
off, whatever the settings, the training or the key E say:

- every person flies `by_hand`: the stick moves the elevator, the trim follows the speed since M8-92 (§4.2), no automatic feet, no limit of the angle of attack;
- no automatic pull-up, no autopilot at the edge of the area: the edge only warns and is a wall; no lid that levels the nose above the ceiling
  (`ZOOM_ROOM`), there the engine fades out and the aircraft falls back;
- the mouse does not call the assistant. It is a stick with a spring (M8-109, §5); a key takes over at once;
- the helpers come back one by one when the owner accepts the physics (decision 2026-12-29 22:04);
- the settings and pause menu hide the two rows without effect; duels between games with and without helpers are refused (bit `0x40`).

### 4.1 Autopilot (M8-89, owner decision 2026-12-30 10:50)

Not an assistant: it flies alone or not at all, and only the pilot switches it on. It takes the place of the switch "Assistant" (docs/06 §1).

| Contract | Where |
|---|---|
| `intent.autopilot` is set in every tick in which it flies (record bit 1024). `AutopilotSwitch` owns the switch: key, click, and off with the first movement of stick, pedals or lever. A key still held when it is switched on does not count | `src/input/autopilot_switch.gd`, `DeviceInputSource` |
| The first such tick takes over course (after levelling the wings), height (`anchor_height`, one second of the present climb ahead) and speed (1.2 x stalling speed to top speed) | `Autopilot.engage` |
| Turns to the course with at most 25 deg of bank, climbs to the height with at most 5 m/s | `wanted_turn`, `wanted_climb` |
| Flies them with aileron, elevator, rudder and lever, within the same travel and rates as the pilot, wing below the critical angle | `SegmentDynamics._hold_flight`, `_fly_automatically`, `_lever_for` |
| Speed goes before height: without enough power, or with the engine off, it glides and does not stall | `_climb_of_autopilot` |
| Looks up to 36 s ahead at the flight floor of the map and climbs early. Turns back at the edge of the area with at most 50 deg of bank and goes on with the new course | `lowest_ahead`, `_turn_at_edge` |
| The lever of the pilot follows the power, so that the engine goes on evenly when the pilot takes over. The lever of a flight stick cannot be moved: there the power goes to its position | `InputSource.follow_lever` |

Limits: it does not see buildings beyond the flight floor of the map, enemies or the target of the mission, and does not land. A lever at its idle stop is opened, which starts the engine; an
engine stopped with `I` stays off.

Course and speed are rounded to the steps of a snapshot (360/65536 deg, 0.6 m/s). While it flies, the three bytes of aileron, elevator and rudder in the snapshot carry
them, so a packet keeps its 200 bytes (docs/12 §4).

Verification: `tests/unit/flight/test_autopilot.gd` (all 30 aircraft: level, out of a banked climb, out of a dive, engine off; hill, edge, restored state) and
`tests/integration/input/test_autopilot_switch.gd`.

### 4.2 Trim that follows the speed (M8-92, owner decision 2026-12-30 13:18)

The tailplane suits one speed and one power. With full power or above the cruising speed the aircraft raised its nose as soon as the stick was let go, up to 70 deg of climb. That is
right for an aircraft whose pilot never touches the trim, but nobody flies so. Now the pilot keeps it trimmed while an engine runs (`SegmentDynamics._level_trim`). Since M8-103 this trim works while a control is moved; with everything
free §4.7 holds the attitude:

- **Stick near the middle:** the elevator gives the lift that keeps the path straight at the present speed and power. A path within 5 deg of level is brought level, one beyond 10 deg stays.
- **Bank:** up to about 35 deg the height is kept, beyond 60 deg the trim carries the weight only and the turn needs the pull of the pilot. The wings stay where the pilot leaves them.
- **Too slow:** never more than 0.6 of the critical angle. Without the power for level flight the nose falls; it does not stall.
- **Pull:** the trim fades out until half of the way, where a held key ends. A held pull and with it the loop are those of the airframe, as accepted. A push starts from the trim.
- **Engine off or lever at its stop:** no such trim, the accepted glide (M8-88). The trim wheel (PageUp, PageDown) adds to it.

It moves the elevator only, within its travel and rate; forces and moments are untouched. It follows from the state, so snapshots carry nothing new; duels between games with and without
it are refused (`SEGMENT_REVISION`). The test stand measures the bare airframe (`has_fixed_trim`). Verification: `tests/unit/flight/test_level_trim.gd`, all 30 aircraft.

### 4.3 Roll with the ailerons alone (M8-93, M8-95, owner decisions 2026-12-30 13:51 and 15:06)

A real pilot who rolls also works the stick and the pedals. With one aileron key they stayed neutral, the wing pulled towards the ground as soon as the aircraft was on its back, and
the roll ended 27 deg nose down. M8-93 led the path back to its old direction. That kept the height, but it pulled the nose 4 to 25 deg to the sides, most of all in the last quarter.
Since M8-95 nothing leads back to the old course: the aircraft turns around its own axis, may sink, and the nose does not move aside.

- **When:** from 15 % of the highest roll rate, entirely from 40 %, as long as an engine runs. Any pull or push beyond 10 % of the way belongs to the pilot at once, so barrel rolls and
  the loop are unchanged.
- **What:** `RollPath` remembers the direction of the nose before the roll and asks for the turn rates that keep it. `SegmentDynamics._hold_nose` measures the moment that air, engine and
  gyroscopic effects make at this moment, and `RollPath.hold` moves elevator and rudder by what is missing to the wanted one. Both controls therefore change places without a swing.
- **Sinking:** on its side only the rudder holds the nose up. When the path is more than 0.9 of the travel of the rudder below the nose, the nose follows it straight down.
- **Afterwards** §4.7 stops the rotation. A roll is no descent: who flew level before it, without pull or push during it, flies level after it, in the direction in which the aircraft then points.
- **Limit:** only elevator and rudder move, within travel and rate; forces and moments are the accepted ones. Speed and roll rate decide the height: a fighter loses about 20 m at full
  power and 40 m from 230 km/h, light aircraft at most 90 m, bombers 90 to 210 m, the Condor up to 290 m. A bomber at 120 m has no room for a roll from its cruising speed.
- **A bank left over** when the key is released turns the aircraft, as in any flight; it does not swing back.

| Sideways movement of the nose during a roll | before (M8-94) | now |
|---|---|---|
| Fighter T1, 230 km/h / full power | 9.2 / 4.6 deg | 0.9 / 0.2 deg |
| Kestrel | 16.6 / 8.1 deg | 4.0 / 2.4 deg |
| Bomber T2 | 13.3 / 13.6 deg | 2.2 / 0.9 deg |
| Condor | 23.5 / 25.5 deg | 1.9 / 2.2 deg |

The remembered direction is no part of a snapshot: both sides of a duel compute it from the same stick. Verification: `tests/unit/flight/test_straight_roll.gd`, all 30 aircraft.

### 4.4 Quiet nose and picture (M8-94, owner decision 2026-12-30 14:28)

The roll of M8-93 worked, but it looked bad: the nose swung up to 13 deg to the sides of the path, went on swinging for 3 s, and the camera behind the tail swung with it.

- **Feet:** while the pedals are free and an engine runs, the rudder follows the flight as the feet of a pilot do (`LevelTrim.feet`): it turns the nose at the rate of the path, takes away
  the slip and damps the rest, in turns and after rolls; during a roll §4.3 has the rudder. It fades out with a pull like the trim; pedals, the glide and a held pull are unchanged.
- **Picture:** from 35 deg/s of roll rate the view from behind looks along the flight path instead of the nose (`CameraRig._sight`) and returns to the nose in about a second.
  The horizon stands still and only the aircraft turns.

Verification: `test_straight_roll.gd` (slip, rest of the swing, 30 aircraft), `test_chase_camera.gd`.

### 4.5 The climb (M8-100, M8-101, owner decision 2026-12-31 06:00)

The owner's verdict on M8-100: with the nose pulled up at 1300 m the aircraft lost its speed (80 to 120 km/h), ignored the stick and fell to a side. The tests had raised the nose to 12 deg only. While an
engine runs:

- **A held pull asks only for what the speed can pay** (`LevelTrim.pull`). With the speed for it the aircraft loops as before. Without it (below about 1.65 times the stalling speed in level flight, less the
  steeper it already points) the pull fades between 4 and 14 deg of climb and becomes the steepest climb that lasts. On the back and beyond 80 deg the pull is the pilot's again.
- **Wings straight** (`LevelTrim.straight`). While ailerons and pedals are free and the nose points up or down steeply, ailerons of at most 0.45 take away a lean, also in the loop; meanwhile the pull gives way by up to 60 %,
  because an aileron at the critical angle stalls its own wing. A turn with a level nose stays the pilot's, and since M8-103 every bank beyond 8 deg (entirely from 14 deg) too, as long as the nose is less than
  33 to 49 deg up or down: a push or pull out of a banked climb does not level the wings. Such a levelling roll does not count as a roll of §4.3.
- **Nose down in time** (`LevelTrim.lasting_climb`). With the hands off the nose sinks to the steepest climb that the engine can keep up; the steeper and the slower, the quicker (up to 0.45 of the weight), so that
  the climbing speed is left when it gets there. From 400 m on (all of it at 900 m) this counts for flat climbs too.
- With everything free the wings stay as §4.7 says (M8-103, before: small ailerons took away up to 17 deg of bank).

Verification: `tools/climb_report.gd --slim` flies each aircraft from 500 m to its ceiling with four pilots and then stays 150 s: `GENTLE` (taps to 12 deg), `STEEP` (holds the key until the nose is up,
lets go), `RESTLESS` (pulls 2 of every 6 s all the way), `ASTRAY` (touches the ailerons in the pull). Limits: bank at most 30 deg, no change of its own after 9 s beyond 4 deg, never below the stalling speed, light aircraft 7 min, heavy ones 12.
**2026-12-31: 30 of 30 aircraft without a fault with all four pilots;** gently flown they needed 3.0 to 6.9 min before §4.6. Real aircraft need two to four times as long: the owner wants the height soon.

### 4.6 Help in a climb (M8-102, owner decision 2027-01-01 18:03; reworked in M8-104)

Owner: here the game must be playable before it is realistic. With a running engine and the nose up an aircraft always gains height, slowly at low power and quickly at high power, by a multiple that is not
shown. No extra key: the pull raises the nose, letting go keeps the climb, and the loop begins when the aircraft goes over the vertical onto its back. `ClimbAid`, slim version on computers only:

| Part | Effect | Little power to full power |
|---|---|---|
| Push | an unseen force along the path keeps 98 % of the climbing speed (up to 20 % more with full power); the trim (§4.5) takes this angle for the one that lasts | 17 to 55 deg |
| Scale of the climb | the height won is `climb * (1 + (n - 1) * up)`, `up` = part of the vertical along the axis up of the body | n = 1.3 to 2 |
| Scale of a glide | without an engine the height lost is 1.6 times that of the physics, for the first 15 m/s of sink (a dive is the pilot's) | 1.6 |

- **The scale follows from the path of the moment alone, never from the stick.** M8-102 and M8-103 multiplied by up to 6 and switched that off with every touch of the stick: height was won at 138 m/s, went
  down to 43 m/s with a pull and came back with up to 56 m/s² while the instruments showed 43 m/s all the time. That was the "climb in jumps". The steeper the nose, the faster the climb; it ends on the back, so a
  loop stays round. A change of the engine is followed in 0.6 s.
- **Push** with a free stick only: it fades out with the pull or push and needs the aircraft upright, the path more than 1 deg up and an engine that runs. Nose, speed and forces in turns, loops, rolls and
  level flight are those of the physics alone (test).
- **A pull with little power (M8-109):** in the owner's flight of 2027-01-02 11:59 a heavy bomber at 18 and 24 % power answered a held pull by getting slower and sinking at 7 m/s: too slow to begin a climb, and the
  push above waits for one. Now a pulled, upright aircraft with a running engine that falls below 95 % of its climbing speed is carried by up to 0.4 of its weight (all of it at 72 %), until its path
  points up by 12 to 24 deg, where the rules above take over. Same flight at 12 % power: 30 s of pull gave -98 m before, +428 m now. Nothing changes above that speed, on the back, with a free stick or without an engine.
- **Near the ground a touch stays a touch:** the scale grows from 150 to 700 m of height, and adds at most an eighth of the way to the ceiling per second. In the last 500 m
  the climb flattens, the push ends and §3.1 holds: shaking, loss of power and speed.
- **Instruments** show the climb rate that is flown (`ClimbAid.shown`), so climb rate and altimeter agree.
- **Glide:** the owner (2027-01-01 21:42) found 12 km from 2400 m too far. Real fighters with a standing propeller glide 8 to 13 m for a metre of height; ours glide 3.4 to 8.6 m, a choice for the game.
  One number changes it (`ClimbAid.GLIDE`, 1 = the physics).
- **State.** The extra climb is the 17th value of `SegmentDynamics.pack()`. In a duel it takes the byte that the target band had (both bands share one) in steps of 0.5 m/s, so a packet still has 200 bytes.
- Pilots of the computer fly their own climb (§10) without this help.

Verification: `tools/climb_report.gd --slim`: 30 aircraft, four pilots, 120 climbs without a fault, 1.3 to 4 min from 500 m to the ceiling, the two heaviest bombers up to 11 min.
`tests/unit/flight/test_climb_aid.gd`: height grows without jumps through pulls and releases, and a glide is steady and straight.

### 4.7 The aircraft stays where it is let go (M8-103, owner decision 2027-01-01 19:06)

Owner: every manoeuvre ended with a swing, up and down and diagonally, and the course changed a little; the aircraft has to obey the stick exactly and make no movement of its own. Measured on M8-102: at 5000 m
the nose went 22, 1, 11, 6, 8 deg after a pull. The trim set an elevator for the lift that was wanted and nothing watched the nose; the wings levelled themselves by a fixed aileron.

`AttitudeHold` works while stick and pedals are free, for a pilot who flies by hand, with and without a running engine (M8-104). A key moves the stick back to the middle over 0.35 s; it counts as let go from a quarter of the way
on (`is_let_go`), because the trim of §4.2 dropped the nose by 7 deg in the rest of that time. It stops the last rotation (at most 0.8 s), remembers the direction of the nose and of the top of the
aircraft and holds them. `SegmentDynamics._hold_attitude` measures the moments of air and engine and moves the three controls by what is missing, within their travel and rate; no force is added.

| Let go in | The aircraft then |
|---|---|
| a climb or a descent | keeps the angle of its nose. A climb steeper than the engine can keep up (§4.5, §4.6) sinks evenly to the one that lasts, one that ends goes over into level flight |
| a path within 3 deg of level | flies level at every speed and power |
| a bank above 8 deg | keeps the bank and turns with it, without slip; up to 2 g the nose stays on its height |
| a bank below 8 deg | takes the rest away, so that the course stays |
| a roll begun in level flight | flies level (§4.3) |

- **Gains** follow from what a control can change in a second, so that heavy aircraft with slow rudders do not swing either. The angle has a quarter of the gain of the rate: one way, no return.
- **Stall:** the wing stays below 0.6 of the critical angle (0.85 just after a pull, over 2 s), ailerons move less near the critical angle, and in a stall all of it fades out.
- **Trim wheel:** moves the held attitude by up to 6 deg. Pulls, pushes, turns with the stick and the loop are those of §4.1 to §4.5.
- **Glide:** without an engine bank and course stay and the nose comes down as far as the speed needs, once, without the slow swing of speed and height (M8-104). Before, a bank of 4 deg turned the aircraft by 140 deg in 3 min.
- **State:** the remembered attitude is no part of a snapshot; a restored flight remembers the attitude it has. Duels need the same build (`SEGMENT_REVISION`, 11 since M8-105).

Verification: `tests/unit/flight/test_attitude_hold.gd`: 30 aircraft after a pull, a push, a roll and both at once: nose, bank and course swing back by less than 0.7 deg, a bank stays within 1.5 deg;
while the movement still stops, from the moment in which the key is let go, the nose comes back by less than 2 deg (3 deg out of a bank).

The 530 cases of §9 are unchanged.

### 4.8 What the hand feels (M8-105, owner report 2027-01-02 00:03)

Owner: the aircraft shakes at some moments, and after a long climb a push is obeyed only at the second or third try. Both were true:

- **Held pull.** The wing went over the critical angle about every 1.5 s, stalled, the nose dropped by several degrees and jumped up again, and the camera shook with the stall (80 % of the time of a held pull).
- **Nod.** The relief of §4.5 took up to all of the pull within a second when the aircraft was short of speed: the nose dipped by 3 to 4 deg and came back. Found by the flight log (§11).
- **Push.** The elevator that holds an attitude (§4.7) can stand further down than the one of a light push. The first push raised the nose by a degree.

`HandFeel.elevator` corrects the elevator of the stick while the pedals are free, with the moments measured by `SegmentDynamics._felt`. It moves only the elevator, within its travel and rate; no force is added.

| Rule | Value |
|---|---|
| Edge: pull and push stop before the stall | 0.84 of the critical angle |
| Answer of a push: the nose goes down at least with | 0.5 rad/s times the square of the stick; ends between 0.35 and 0.6 of the critical angle |
| Answer of a pull: the nose rises at least with, below the edge | 0.07 rad/s times the stick |

- **Stall, snap roll and spin** are still there: stick and pedals together switch both rules off. The bare airframe (`has_fixed_trim`) and the 530 cases do not know them.
- **On its back** a push raises the nose towards the sky, as in every aircraft.
- The shaking of §3.1 in the last metres below the ceiling stays, but only while the aircraft climbs (M8-106).

Verification: `tests/unit/flight/test_hand_feel.gd`, 30 aircraft: 12 s of held pull at full power with a shake below 0.15 and without a swing of the nose; four pushes after a climb each lower the nose within 0.3 s;
pedals and pull still stall. 120 climbs of `tools/climb_report.gd` without a fault.

### 4.9 More liveliness than the real aircraft (M8-108, owner's decision 2027-01-02 02:28)

Owner, with pictures at 44 % power and 185 to 225 km/h: no roll is possible there. Measured on the same aircraft: 4 s and 45 m of height for a roll, no loop at all. Wish: medium power does what full power did,
full power more, the speeds on the instruments stay; artificial, but a more dynamic game. This relaxes the decision of 2026-12-29 against turns faster than the real ones, for aircraft with a running engine only.

`Vigor` lets wing, tail, fuselage and propeller feel a multiple of the density of the air. It follows from the power of the engine alone, never from the stick.

| Part | Rule |
|---|---|
| Forces of the air, thrust, friction of the engine | times 1 up to 20 % power, times 2.4 from 42 % power on, smooth between |
| Ailerons | times 1.6 (the roll rate does not depend on the density) |
| Drag | plus the induced drag that the denser air saves in level flight, so that level speed and revolutions stay |
| Engine too weak for level flight | the extra deceleration is taken away: it sinks as before |
| Answer to a push and a light pull (§4.8) | times the same multiple |

Hands off and full key, 1500 m (roll / loop, s):

| Aircraft | 45 % before | 45 % now | 54 % now | 100 % before | 100 % now |
|---|---|---|---|---|---|
| Fighter T1 | 4.0 / none | 2.5 / 15.0 | 1.8 / 11.8 | 2.2 / 20.3 | 1.4 / 8.1 |

- **Consequences:** a pull of the same length turns the nose 2.4 times as far; the load reaches 9 to 10 g at full power (no effect on pilot or airframe in this game); bombers can loop; engine off = the glide of §4.6.
- **Not concerned:** the bare airframe (`has_fixed_trim`) and the 530 cases of §9, AI pilots (they fly a point mass), the full and the Android version. Duels need the same build (`SEGMENT_REVISION` 12).
- `has_vigor = false` gives the real air for test flights.

Verification: `tests/unit/flight/test_vigor.gd` (level speed within 4 %, revolutions within 3 %, roll and loop against the old full power, loop on its axis, sink at little power), all tests of §4.5 to §4.8,
120 climbs of `tools/climb_report.gd`. Tests with a pull or a roll of fixed length use the length divided by the multiple.

Not a helper and still there: aim assist and automatic fire of the guns (own settings), the smoothing of keys, and the rule of the pull: the end of the way of every device
pulls 62 % of the elevator (`ControlIntent.PULL_BY_HAND`), with the pedals pressed all of it. No device pushes back as a real stick does; without the rule every loop ends in a stall.
Since M8-105 the stick alone does not stall the wing (§4.8).

The rest of this section describes the helpers for the time they are on.

One physics, three levels (`controls/flight_assist`; key E, pause menu, Settings).

| | Arcade (`on`) | Assisted (`manual`) | Simulation (`simulation`) |
|---|---|---|---|
| The stick asks for | turn and climb | angle of attack, roll rate | travel of the elevator, roll rate |
| Trim | automatic | automatic | trim wheel, PageUp / PageDown |
| Feet in a turn | automatic | automatic until the pilot uses the rudder | pilot |
| Torque of the engine | held | trimmed away in 2.5 s | tabs fit cruising power only |
| Over the critical angle | prevented | possible | possible |
| Scale (M8-86) | real | real | real |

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
both. Damaged values (not finite) count as zero. The mouse of the full version always flies with the assistant. Touch is not concerned.

**Mouse of the slim version (M8-109).** Until M8-108 the place of the pointer was the stick: it had to be taken hold of in the middle of the screen, where no pointer was to be seen, and it stayed where the hand
left it. In the owner's flight the pointer stood near the left edge: -0.95 of the ailerons for 7 s without a key down, one barrel roll after the other; after the next key the mouse was dead until somebody
crossed the middle by chance. Now the window holds the mouse and only movement counts (`MouseStick.springs`):

| Rule | Value |
|---|---|
| Takes the stick from any place | after 1.2 % of the screen height; 10 % while the autopilot flies, so that a touch of the desk does not end it |
| Full deflection | 36 % of the screen height (390 points at 1080), divided by the sensitivity; a movement back works at once |
| Hand at rest | the stick stays 0.3 s, then returns to the middle (time constant 0.12 s), each axis for itself |
| To hold a pull or a roll | keep moving the mouse a little that way (0.3 % of the height within 0.3 s), or use the key |
| Off | settings (Controls) or pause menu, **Fly with the mouse**, at once: no stick, wheel or buttons, normal pointer |

Invariant: a mouse that lies still moves no control of the aircraft (test).

Example of the specification for a single axis:
`d` 3 %, `e` 35 %, half way gives 35.5 %. Keys ramp up and return with the setting "smoothness of the controls". The end of the way pulls 50 % of
the elevator (§4); together with the rudder it pulls all the way, which stalls the wing and starts a spin. A third axis is taken for the twist of a flight stick once it was seen near its middle.

**Engine:** `+` and `-` (or the lever of a stick) set the power between 0 and 100 %, key `I` (`InputActions.ENGINE`, button 11 of a flight stick) stops and starts
the engines. A gamepad has no button left for it.

**Spin recovery:** release the stick, rudder against the rotation, pull out gently when the speed is back.

## 6. Failure modes

| Failure | Containment |
|---|---|
| Not a number in the state | restart in level flight, error in the log |
| Damaged packet of a duel | range checks in `AircraftNetState.read`, clamps in `set_motion` |
| Games with different physics meet | protocol version with bits `0x80`, `0x40` (no helpers) `0x20` (M8-87) and `0x10` (M8-88), number 10 instead of 9 below them (M8-89): they refuse each other (docs/12 §4) |
| Assistant stalls the wing | the angle it asks for ends at 88 % of the critical one; after a stall it lowers the nose first |
| New aircraft without an airframe | it keeps the flight of M8-78 |

## 7. Validation

`tools/flight_report.gd` flies every aircraft through the same tests and compares the results with ranges; exit code 1 when one is outside:

```
godot --headless --path . -s tools/flight_report.gd -- [--aircraft blue_fighter_t1,...] [--csv DIR] [--all]
```

| Test, all by hand | Requirement |
|---|---|
| Hands off, 20 s | height within 30 m, speed within 7 %, bank below 6 deg |
| Ailerons, elevator, rudder | roll, turn (5 to 45 deg/s), slip and the bank that follows; load factor 0.6 to 1.15 of the limit of the wing |
| Stick released | the roll ends |
| Loop from top speed, and from cruising speed after 8 s of full power; stick back, feet off the pedals | the circle closes; wing at the top within 12 deg, axis turned by less than 14 deg (19 of 30 types; bombers and the other heavy or slow ones have no power for a loop) |
| Lever at zero | 0 % power; held level 5 to 45 % of the speed are gone after 6 s; the propeller of a single engine stands or turns below 400 rpm after 12 s |
| Engine off | the propeller brakes; glide 4 to 25 m for a metre of height, above the stalling speed |
| Engine cut in cruising flight, hands off | after 5 s at most 93 % of the speed (feathered propellers and jets 98.5 %), later at most 2 % faster than before (those: 12 %), 100 to 900 m lost in 45 s |
| Full power out of a slow glide | thrust above 0.2 of the weight after 2 s (jet 4 s) |
| Engine on again | runs within 8 s, power of before within 5 % |
| Revolutions | full power above idle; without engine standing when slow, never slower when fast |
| Stall and spin | separated flow, rotation to the side of the rudder, recovery within 5 s and 700 m |
| Trim wheel, mass + 20 %, balance 5 % ahead, 1600 m of height | each moves the aircraft as it should |
| Half the time step | place after 6 s of figures within 8 m |

**Result of 2026-12-30 (M8-100):** 1127 values of 30 aircraft, 0 out of range.

`--csv` writes telemetry of every tick (`FlightValidation.COLUMNS`: time, step, mass, place, attitude, airspeed, angles, rates, raw stick, surfaces, load, power,
separated flow). The ranges check the model against the sheet of the game, **not** against measurements of real aircraft or of IL-2.
Unit tests: `tests/unit/flight/test_segment_dynamics.gd`, `test_power_plant.gd`, `test_flight_envelope.gd`, `test_real_scale.gd`, `tests/unit/data/test_airframe_def.gd`, `tests/unit/input/test_pilot_stick.gd`.

## 8. Real scale (M8-84, M8-86)

Owner's specification "FDM 6DoF" (TDD 1.0) with 30 balance profiles. Its open decision **D-FDM-01** asked whether the tight turns of the game (82 deg/s
at 64 m/s need 9.4 g) or turns that fit gravity are right. **Decided by the owner on 2026-12-29 22:04: only realistic turns.** The game scale is gone from this version.

`FlightProfileDef` (`content/flight/profiles/<aircraft>.tres`, field `flight_profile` of `AircraftDef`) holds span, aspect ratio, mass, moments of inertia, polar,
derivatives, travel and speed of the surfaces. Crewed aircraft have exactly one profile, drones have none.

A light fighter turns at about 13 deg/s at cruising speed. There is no air brake and no lowest speed that the engine holds: an aircraft that gets slow stalls.

Rules that are not obvious:

- **Calibration.** `tools/gen_flight_profiles.gd` takes the numbers of the specification and solves the three control derivatives from its own step cases F04 to F06, because
  the printed derivatives and the printed answers do not agree. Status `CALIBRATED`; `QUALIFIED` is left for the owner's decision. `-- --check` compares.
- **Gearing of the elevator** 0.4, with six heavy types 0.5: the answer to a quarter of the stick (F05) and enough elevator to stall (F03) do not fit on one straight line.
- **Moments of inertia** come from radii of gyration of built aircraft (Raymer), not from the specification: there the inertia in roll was 1.6 to 4 times that of a real aircraft
  of this size, so that a roll began late and went on for long. The yaw inertia stays below the sum of the other two, as in every real body.
- **Tabs.** Tailplane and rudder are trimmed for cruising power, so that the hands-off aircraft flies straight.
- **Critical angle.** `lift_max` belongs to the trimmed aircraft, therefore the wing alone stalls a little earlier than `lift_max / lift_slope`.
## 9. Qualification cases

```
python3 tools/flight_qualify.py --all-aircraft --all-cases --legacy-drones --out build/reports/fdm
python3 tools/flight_qualify.py --aircraft blue_biplane_t1 --case F07_BANK_TURN --telemetry
```

Runs the 530 cases of the specification (F01 to F16 for 30 aircraft, S01 to S10 by type, D01 to D04 for 5 drones) and writes `manifest.json` (hashes,
versions), `results.json`, `results.csv`, `junit.xml`. A case without a result is UNDECIDED, never passed. Exit code 0 all passed, 1 failed, 2 blocked or
undecided, 3 the tool failed. The reference numbers come from the specification; they are figures of the game, not measurements of real aircraft.

**Result of 2026-12-30:** 530 PASS, 0 FAIL, 0 BLOCKED, 0 UNDECIDED. Since M8-87 the test pilot of F03 and S07 keeps the engine off its idle stop and holds the stall for 8 s
instead of 4 s; the criteria are the same.

**Changed criterion (owner decision 2026-12-29):** F02 (top speed) flies 180 s instead of the 90 s of the specification. After 90 s six aircraft (Scout T3, Fighter T2 and T3 of both
clans) still gained speed, Blue Scout T3 114 of 126 m/s; it follows from mass and thrust in the specification itself. Range (5 %) and limit of the acceleration are unchanged.
`--full-speed-seconds 90` flies the original case.

## 10. Opponents and missions

`FlightEnvelope` gives every AI aircraft of this version the limits of its own wing and engine: fastest turn by the lift (at most 5.5 g), change of speed by thrust minus drag
with the drag of the turn, bank of a clean turn. A T1 fighter turns 27 deg/s at most and about 15 deg/s for long, where the sheet of the game says 82. The full version has no envelope.

**High up (M8-101).** Air combat of the war was fought between 1500 and 9000 m, mostly at 3000 to 7500 m, so a Dogfight and a duel begin at `SkirmishMapDef.meeting_height`: 3000 m over the Border Fields, 4500 m over the
Green Plateau, 6000 m over the Death Valley; every later life begins there too, and a destroyed enemy comes back at the player's height. `HighFlight` lifts an AI aircraft above the height bands of the missions (up to 300 m): it goes
on flying in its bands and adds `rise` metres and the speed of `HighAir`. Climb rate from the spare power, at most 0.6 of the speed; dive at most 0.5. An AI pilot stays as high as its enemy or leader, sees farther up there
(`pace` squared, as the circles grow) and patrols at `home_height`. In the missions the enemies follow a player who climbs. At `rise` 0 nothing changes.
Weapons: rounds meet heights as before; missiles above 600 m must be where the target is, climb with 0.7 of their speed and fly faster in thin air; a seeker or a gun on the ground ignores what is higher than 0.6 of its
range (`WeaponDef.reaches_up`), so the anti-aircraft guns of a Dogfight count only once the fight has come down. Verification: `test_high_flight.gd`, `test_wide_sandbox.gd`.

**The missions are not balanced for this.** `PROBE_ARGS="-- --slim" tools/run_mission_probes.sh`, 2026-12-29: the scripted pilot, made for the fast turns, wins 5 of the 23 probes that ran
within the time (M01, M05, M07, M11, M16). Most others end at the time limit or lose what they should protect. The table of M8-84 (22 of 24 won) belonged to the fast
turns and is void. Time limits, waves and the scripted pilot are to be set anew after the owner has accepted the physics; until then free flight, the training and Dogfight show the physics best.

## 11. Flight log (M8-105)

Owner 2027-01-02: a file is needed in which a fault of a flight can be found afterwards. `FlightRecorder` (child of `FlightSandbox`) writes one for every flight of the slim version on a computer; it only reads, so
flights, replays and duels are the same with and without it. Nothing is sent anywhere.

- **Place (M8-108):** `flight_log.csv.gz` in the folder of the game, where its binary lies: `~/.local/share/sky-clans-lite/` after `install.sh`, or the unpacked folder. When that folder cannot be written (Flatpak,
  system folder) and in runs from the editor: `user://flight_logs`. Pause menu, **Flight log (folder)**: ends the file, packs it and opens the folder; the flight goes on in `flight_log_2.csv.gz`. A file
  holds at most 10 minutes. About 0.2 MB for a minute of flight.
- **Only the last flight is kept:** a new flight (also a restart of the mission) deletes the logs of the one before, and those of the old place. Files with other names are never touched. `uninstall.sh` removes the logs, an upgrade keeps them.
- **Lines:** `#` facts (version, system, graphics card, quality, aircraft), `T` every tick (stick, controls, attitude, rates, angles, stall, load, speed, height, place), `F` every frame (time of the frame, shake of the
  camera, place of the aircraft on the screen), `E` what `FlightWatch` found, `K` a key of a flight action that went
  down or up, the keyboard itself lost or won by the window (`focus`; M8-106, no other key is written), and the `mouse` that takes the stick or lets go of it (M8-109). `# mouse_flight` tells whether it was on.
- **Found by itself:** `swing` (nose goes up and down under a stick that does not move), `no_answer` (nose goes against a held stick for 0.3 s; on its back a push does so rightly), `stall`, `hitch` (frame above 50 ms).
- **Failure modes:** a crash leaves the plain `.csv` with at most the last second missing; a disk that cannot be written gives one warning and no log. Long parts are packed on a worker thread.

```
python3 tools/flight_log.py flight_log.csv.gz                     # facts, frame times, everything found with height, speed, stick
python3 tools/flight_log.py flight_log.csv.gz --from 170 --to 176   # the ticks of a span
```
