# 20 — Figures of the aircraft

Owner decision of 2026-12-31 06:00 (M8-101): every aircraft has the top speed and the ceiling of its own prototype, and the hangar tells concrete figures and the armament instead of a vague line. Slim version on computers
only; the full version and phones are unchanged.

## 1. Contract

`AircraftFiguresDef` (`src/data/aircraft_figures_def.gd`), one file per aircraft in `content/flight/figures/<id>.tres`.

- `top_speed_kmh`, `top_speed_height`, `ceiling`, `climb_boost`: **flown** (`HighAir`, docs/17 §3.1). An upgraded engine makes the aircraft faster than its prototype; the ceiling stays.
- `range_km`, `engine*`, `front_guns`, `turret_guns`, `bomb_load`, `rockets`: **shown only**. There is no fuel in the model.
- `climb_boost` is balance, not history.

The hangar (`FiguresList`) shows them, the top speed near the ground, and under "Fires in game" the weapons that the chosen loadout really fires. **The two lists differ:** the game gives one gun type per aircraft and guided missiles
(M8-53: as many barrels on the model as fire); the historic guns are the prototype's.

## 2. Table

Speed in km/h, heights in m, range in km, calibres in mm, load in kg.

| Aircraft | Prototype | Top speed | Ceiling | Range | Engines | Guns ahead | Gunners | Bombs / rockets |
|---|---|---|---|---|---|---|---|---|
| `blue_biplane_t1`, `red_biplane_t1` | Gloster Gladiator Mk II | 414 at 4450 | 10210 | 708 | 1 x Bristol Mercury, 840 PS | 4 x 7.7 | - | 0 / 0 |
| `blue_bomber_t1`, `red_bomber_t1` | Heinkel He 111 H | 440 at 6000 | 7000 | 2225 | 2 x Jumo 211, 1400 PS | 1 x 20 | 1 x 13 + 5 x 7.92 | 3307 / 0 |
| `blue_bomber_t2`, `red_bomber_t2` | Junkers Ju 88 A-4 | 510 at 5300 | 8200 | 2730 | 2 x Jumo 211, 1400 PS | 1 x 7.92 | 3 x 7.92 | 3000 / 0 |
| `blue_bomber_t3`, `red_bomber_t3` | Arado Ar 234 B-2 | 742 at 6000 | 10000 | 1556 | 2 x Jumo 004B, 8.8 kN | - | 2 x 20 | 1500 / 0 |
| `blue_condor_t1`, `red_condor_t1` | Boeing B-17G Flying Fortress | 523 at 7600 | 11430 | 5470 | 4 x Wright R-1820, 1200 PS | 4 x 12.7 | 9 x 12.7 | 3629 / 0 |
| `blue_falcon_t1`, `red_falcon_t1` | North American P-51D Mustang | 703 at 7600 | 12500 | 1528 | 1 x Packard V-1650 Merlin, 1695 PS | 6 x 12.7 | - | 907 / 10 |
| `blue_fighter_t1` | Lavochkin La-5FN | 648 at 6100 | 11000 | 1000 | 1 x ASh-82FN, 1700 PS | 2 x 20 | - | 200 / 8 |
| `blue_fighter_t2`, `red_fighter_t2` | Messerschmitt Me 262 A | 869 at 6000 | 11582 | 1046 | 2 x Jumo 004B, 8.8 kN | 4 x 30 | - | 500 / 24 |
| `blue_fighter_t3`, `red_fighter_t3` | Gloster Meteor F.8 | 962 at 3000 | 13100 | 965 | 2 x Rolls-Royce Derwent 8, 15.6 kN | 4 x 20 | - | 907 / 16 |
| `blue_goshawk_t1`, `red_goshawk_t1` | Supermarine Spitfire Mk IX | 670 at 7000 | 13000 | 700 | 1 x Rolls-Royce Merlin, 1720 PS | 2 x 20 + 2 x 12.7 | - | 454 / 0 |
| `blue_kestrel_t1`, `red_kestrel_t1` | Junkers Ju 87 D | 410 at 3800 | 7300 | 1500 | 1 x Jumo 211, 1400 PS | 2 x 7.92 | 2 x 7.92 | 1800 / 0 |
| `blue_scout_t1` | Grumman TBF Avenger | 444 at 5000 | 9174 | 1955 | 1 x Wright R-2600, 1700 PS | 1 x 12.7 | 1 x 12.7 | 907 / 0 |
| `blue_scout_t2` | Republic P-47D Thunderbolt | 704 at 9100 | 12801 | 1488 | 1 x Pratt & Whitney R-2800, 2430 PS | 8 x 12.7 | - | 680 / 10 |
| `blue_scout_t3`, `red_scout_t3` | Arado Ar 234 B-1 | 742 at 6000 | 10000 | 1556 | 2 x Jumo 004B, 8.8 kN | - | - | 0 / 0 |
| `blue_stork_t1`, `red_stork_t1` | Westland Lysander Mk III | 341 at 1525 | 6550 | 966 | 1 x Bristol Mercury, 870 PS | 2 x 7.7 | 2 x 7.7 | 227 / 0 |
| `red_fighter_t1` | Focke-Wulf Fw 190 D-9 | 704 at 6600 | 12192 | 800 | 1 x Jumo 213, 2240 PS | 4 x 20 + 2 x 7.92 | - | 500 / 0 |
| `red_scout_t1` | Lockheed P-38F Lightning | 636 at 6100 | 11900 | 2250 | 2 x Allison V-1710, 1325 PS | 4 x 12.7 + 1 x 20 | - | 907 / 0 |
| `red_scout_t2` | Lockheed P-38L Lightning | 760 at 7600 | 13410 | 4184 | 2 x Allison V-1710, 1600 PS | 4 x 12.7 + 1 x 20 | - | 1451 / 10 |

## 3. Sources

The owner's table of 2026-12-31 gives the figures of La-5FN, Fw 190 D-9, P-51, Spitfire IX (670 km/h and 13 000 m as in the owner's text), Me 262, He 111, Ju 88, Ju 87, B-17, TBF, P-47 and P-38. **Not from the owner:** the heights of
all top speeds, and all figures of Gloster Meteor F.8, Arado Ar 234, Gloster Gladiator, Westland Lysander and P-38F: types that the models resemble and the table does not name. They come from general knowledge and are open to correction.
Types of the table without a model in the game: Bf 109, Hurricane, A6M Zero, Ki-43, Yak-3, D.520, Il-2, B-24, Lancaster.

## 4. Verification

`tests/unit/flight/test_high_air.gd` (valid files, top speeds in flight within 3 %, ceilings), `tools/climb_report.gd --slim` (30 aircraft, 4 pilots), `tests/integration/ui/test_hangar.gd` (list).
