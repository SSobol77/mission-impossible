# 16. Balance qualification

What "balanced" means in numbers, how it is measured and what the last measurement says. Tool: `tools/balance_qualify.py`, criteria:
`tools/balance_criteria.json`. A change of a balance number is qualified only when the affected criteria are measured again; a missing
measurement is an unfinished qualification, never a pass.

## 1. Criteria

| Id | Question | Criterion | Method |
|----|----------|-----------|--------|
| Q1 | Does the mission need the player? | Control run (same flight, no weapons; in recon missions no steering) wins at most 10 % | Sequential test, 10 % against 35 % |
| Q2 | Can an average pilot win it? | The aircraft of the mission's role wins at least 75 % | Sequential test, 75 % against 50 % |
| Q3 | Is it the job of that role? | The role's aircraft wins faster than its rival (a lost mission counts as slower than any won one) | Exact one-sided sign test, same seeds for both, p <= 0.05 |
| Q4 | Are the clans equal? | Points of Blue (win 1, draw 0.5) within 47-53 %, for every tier | Two one-sided tests: the 90 % interval lies inside the zone |
| Q5 | Does the difficulty rise? | Strength (share of the aircraft's hit points and firepower) at which the pilot loses half of the flights, inside the band of the act: I 30-65 %, II 40-75 %, III 50-85 %, IV 60-95 % | Up-down method, 12 flights; PASS when the estimate lies in the band, FAIL when the whole 90 % interval lies outside |
| Q6 | Is every type useful? | Effect of scout, fighter and bomber per kind of mission; the role's type leads its kind | Matrix, no pass mark: a description |

Owner's targets for M05 (2026-12-27): no active player 0-10 %, beginner 60-75 %, average 75-90 %, experienced 90-100 %. The first and
third are Q1 and Q2; beginner and experienced need people, see §5.

## 2. Method

- **Sequential test (Wald).** After every flight the likelihood ratio of the two shares decides: pass, fail or fly on (both error rates 5 %,
  at most 40 flights, then `UNDECIDED`). Clear cases need 8 to 10 flights, so the whole campaign can be qualified in about an hour.
  Shares between the two values may end either way; the Wilson interval beside each result shows what is known about the share itself.
- **Independent flights.** Seeds lie 7,919 apart and also move the start by up to 150 m and 15 degrees (`PROBE_JITTER=1`): neighbouring
  seeds gave correlated and often identical flights. A setting that was chosen by comparing variants is confirmed with seeds that were
  not used for the choice.
- **Same strategy for both sides of Q3.** Each aircraft flies the target order that suits it (`order`, `rival_order` in the criteria).
- **Difficulty (Q5).** `PROBE_HANDICAP` makes the player's aircraft weaker or stronger. After a won flight the next one is weaker, after a
  lost one stronger; a logistic curve (common slope 6 in the logarithm of the strength) through the 12 flights gives the level won half of
  the time. 100 % minus that level is the margin of an average pilot: at 60 % the mission forgives the loss of 40 % of the aircraft's value.
  The bands overlap on purpose: the acts rise, single missions vary. The common slope is an assumption, so intervals are a little too narrow.
- **Effect (Q6).** Mean over the flights of (time of the fastest type / own time), a lost flight counts 0. Kinds have equal weight.
- **Several tests at once.** With some 50 decisions at 5 % one or two wrong ones are expected; a single surprising verdict is flown again
  with new seeds before anything is changed.
- **Changing the yardstick and the game together is not allowed.** When the scripted pilot changes, old and new pilot fly the old and the
  new content (2 x 2). Example M12, fighter T3, 4 flights each:

  | | Shoots trucks first (old pilot) | Shoots what guns can stop (new pilot) |
  |---|---|---|
  | Old wave (2 heavy tanks, truck) | 1/4 | 1/4 |
  | New wave (heavy tank, 2 carriers, truck) | 0/4 | 4/4 |

  The new units help only a player who shoots the carriers; with the nearest unit first 1/4. So the briefing and the first radio message
  now say "carriers first", which the old text did not.

## 3. Commands

```bash
python3 tools/balance_qualify.py missions [--only m05,m15] [--csv out.csv]   # Q1, Q2
python3 tools/balance_qualify.py roles --seeds 10                            # Q3
python3 tools/balance_qualify.py duels --fights 2400                         # Q4
python3 tools/balance_qualify.py difficulty                                  # Q5
python3 tools/balance_qualify.py matrix --flights 6                          # Q6
# --fresh 100 skips the first 100 seeds: confirm a tuned setting with flights that were not used for tuning
```

## 4. Results of 2026-12-27

### 4.1 Missions (Q1, Q2): all 24 pass

Wins/flights; in brackets the worse end of the 95 % Wilson interval. "Alone" is the control run without weapons.

| Mission | Aircraft | Alone | With the pilot | Median time |
|---|---|---|---|---|
| M01 | `blue_scout_t1` | 0/10 (max 28 %) | 8/8 (min 68 %) | 31 s |
| M02 | `blue_fighter_t1` | 0/10 (max 28 %) | 8/8 (min 68 %) | 112 s |
| M03 | `blue_bomber_t1` | 1/14 (max 31 %) | 8/8 (min 68 %) | 213 s |
| M04 | `blue_bomber_t1` | 0/10 (max 28 %) | 8/8 (min 68 %) | 241 s |
| M05 | `blue_fighter_t1` | 1/14 (max 31 %) | 9/10 (min 60 %) | 86 s |
| M06 | `blue_fighter_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 197 s |
| M07 | `blue_scout_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 61 s |
| M08 | `blue_bomber_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 308 s |
| M09 | `blue_fighter_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 233 s |
| M10 | `blue_bomber_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 143 s |
| M11 | `blue_scout_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 65 s |
| M12 | `blue_fighter_t3` | 1/14 (max 31 %) | 8/8 (min 68 %) | 502 s |
| M13 | `blue_fighter_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 261 s |
| M14 | `blue_bomber_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 286 s |
| M15 | `blue_fighter_t3` | 0/10 (max 28 %) | 9/10 (min 60 %) | 89 s |
| M16 | `blue_scout_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 100 s |
| M17 | `blue_bomber_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 186 s |
| M18 | `blue_fighter_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 265 s |
| M19 (corrected) | `blue_bomber_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 156 s |
| M20 | `blue_bomber_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 318 s |
| M21 | `blue_bomber_t1` | 0/10 (max 28 %) | 8/8 (min 68 %) | 310 s |
| M22 | `blue_fighter_t2` | 1/14 (max 31 %) | 8/8 (min 68 %) | 159 s |
| M23 | `blue_bomber_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 358 s |
| M24 | `blue_scout_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 92 s |

The intervals are wide on purpose of the method: 0/10 decides between 10 % and 35 %, it does not prove 0 %. Longer series exist for the
two escort missions, flown with seeds that were not used for tuning:

| Mission | Alone | Recommended fighter |
|---|---|---|
| M05 | 0/40 (max 9 %) | 36/40 = 90 % (77-96 %) |
| M15, fighters 6 s apart (10 s since the difficulty curve, table above) | 1/32 (max 16 %) | 28/32 = 88 % (72-95 %) |

What the first qualification found and what changed:

- **M03** was won 4 times of 9 without a shot: the front pushed itself across. A carrier in the Red wave stops it: 1/14, with help 8/8.
- **M05**: an earlier 0/12 without the player came from a fault. Hunting pilots looked for new targets at 1.25 times their detection range.
  With the plain range the bombers got through alone in 11 of 12 flights, so the interceptors were moved ahead of the bombers' route.
- **M15** was won 7 of 16 alone and 9 of 16 with the fighter; it now has the same escort rules as M05.

### 4.2 Roles (Q3)

| Mission | Role aircraft | Rival | Faster on | p | Verdict |
|---|---|---|---|---|---|
| M04 (measured again after the change of the tanks) | bomber T1 | fighter T1 | 8 of 8 seeds | 0.004 | PASS |
| M08 | bomber T2 | fighter T2 | 10 of 10 seeds | 0.001 | PASS |
| M23 (again, new timing) | bomber T2 | fighter T2 | 8 of 8 seeds | 0.004 | PASS |
| M19 (corrected) | bomber T3 (won 8/8) | fighter T3 (won 4/8) | 8 of 8 seeds | 0.004 | PASS |
| M19, fighter also radars first | bomber T3 (won 8/8) | fighter T3 (won 0/8) | 8 of 8 seeds | 0.004 | PASS |

**M19 had passed by luck.** The first series said bomber 8/10, fighter 1/10. The matrix (§4.5) contradicted it, and 10 more seeds gave bomber
5/10, fighter 6/10 and the fighter faster on 5 of 6 decided seeds. Two things changed. In the game, guns do 10 % to radars instead of 30 %, and one
night fighter comes instead of two. In the measurement, the scripted bomber now goes for the radars first, as the briefing says ("Radars first,
then the SAMs"); before it took whatever was nearest. The tactic matters more than the numbers: with radars first the bomber won 8/8 in the
old content too, but the fighter was still faster on 2 of 8 seeds (p 0.145). With the default order and an intermediate value of 18 % the bomber
won 9/10 and the fighter 6/10, the fighter still faster on 6 of 9. So a bomber pilot who does not go for the radars has no advantage in time. The
two rows above come from seeds that were not used for tuning.

In M08 both aircraft win, the bomber sooner; with both flying the same default target order the difference is small (440 s against 466 s).

### 4.3 Clans (Q4): all three tiers pass

| Tier | Blue - Red, draws (2,400 fights) | Points of Blue | 90 % interval | Verdict |
|---|---|---|---|---|
| T1 | 680 - 636, 1084 | 50.9 % | 49.7-52.2 % | PASS |
| T2 | 723 - 792, 885 | 48.6 % | 47.2-49.9 % | PASS |
| T3 | 1115 - 1086, 199 | 50.6 % | 49.0-52.2 % | PASS |

### 4.4 Difficulty curve (Q5)

Strength at which the pilot loses half of the flights; a high number means a hard mission. "Before" is the content of PR 349.

| Act | Mission | Before | Now | 90 % interval | Verdict |
|---|---|---|---|---|---|
| I (30-65 %) | M02 | 72 % | 60 % | 52-72 % | PASS |
| | M03 | 34 % | 33 % | 27-40 % | PASS |
| | M04 | 88 % | 64 % | 53-74 % | PASS |
| | M05 | 50 % | 43 % | 36-52 % | PASS |
| II (40-75 %) | M06 | 21 % | 56 % | 47-67 % | PASS |
| | M08 | 62 % | 56 % | 47-65 % | PASS |
| | M09 | 88 % | 65 % | 56-78 % | PASS |
| | M10 | 29 % | 45 % | 37-53 % | PASS |
| | M21 (side) | 62 % | 64 % | 53-74 % | PASS |
| | M22 (side) | 62 % | 56 % | 47-65 % | PASS |
| | M23 (side) | 85 % | 72 % | 60-83 % | PASS |
| III (50-85 %) | M12 | 65 % | 76 % | 65-88 % | PASS |
| | M13 | 85 % | 76 % | 65-91 % | PASS |
| | M14 | 43 % | 56 % | 47-65 % | PASS |
| | M15 | 99 % | 83 % | 69-99 % | PASS |
| IV (60-95 %) | M17 | 38 % | 65 % | 56-78 % | PASS |
| | M18 | 88 % | 83 % | 69-99 % | PASS |
| | M19 (corrected, radars first) | 93 % | 88 % | 76-105 % | PASS |
| | M20 | 76 % | 67 % | 58-80 % | PASS |

Mean of the acts without the side missions: before 61, 50, 73 and 74 %, now 50, 56, 73 and 76 %: the dip in Act II is gone. "Now" was
measured with seeds that were not used for tuning; differences of missions that did not change (M03, M05, M08, M12, M13, M18, M20, M22)
show the noise of the method, about 10 points.

**Breaks and their causes.** M04 and M23 had no time for a second load of bombs, so one missed bomb decided them. M02, M09 and M15 wore the
player down faster than the mission lasted. M06 and M10 were over before the Red fighters arrived. M14 and M17 had too little defence.

**Side effects that the second measurement caught.** Softer fuel tanks made the fighter as fast as the bomber in M04 (3 of 8 seeds): guns now
do 16 % to them instead of 20 %, the bomber is faster on 8 of 8 again. A fourth life in M19 let the fighter win 9 of 10 and finish first on 9 of 10
seeds; it was taken back; the remedy that worked is in §4.2. T2 fighters in M06 let the fighter win only 23 of 32; they are T1 again.

### 4.5 Types and kinds of missions (Q6)

Effect of a flight between 0 and 1 (lost = 0, won = higher the sooner it ends), mean of the flights; wins in brackets. Best aircraft of
each type for the tier of the mission, 6 flights per cell. Six flights describe a tendency, they are not a test like Q1 to Q5.

| Mission | Kind | Scout | Fighter | Bomber | Recommended |
|---|---|---|---|---|---|
| M01 | recon | 0.99 (6/6) | 0.86 (6/6) | 0.66 (6/6) | scout |
| M02 | intercept | 0.00 (0/6) | 0.97 (6/6) | 0.00 (0/6) | fighter |
| M03 | support | 0.72 (5/6) | 0.90 (6/6) | 0.98 (6/6) | bomber |
| M04 | strike | 0.34 (5/6) | 0.92 (6/6) | 1.00 (6/6) | bomber |
| M05 | escort | 0.31 (2/6) | 0.50 (3/6) | 0.33 (2/6) | fighter |
| M06 | convoy | 0.48 (3/6) | 0.76 (6/6) | 0.30 (6/6) | fighter |
| M07 | recon | 1.00 (6/6) | 0.86 (6/6) | 0.65 (6/6) | scout |
| M08 | strike | 0.55 (6/6) | 0.66 (6/6) | 0.98 (6/6) | bomber |
| M09 | defend | 0.29 (2/6) | 1.00 (6/6) | 0.00 (0/6) | fighter |
| M10 | strike | 0.08 (1/6) | 0.45 (5/6) | 0.94 (6/6) | bomber |
| M11 | recon | 1.00 (6/6) | 0.87 (6/6) | 0.67 (6/6) | scout |
| M12 | support | 0.17 (1/6) | 0.70 (5/6) | 0.87 (6/6) | fighter |
| M13 | intercept | 0.00 (0/6) | 0.99 (6/6) | 0.68 (5/6) | fighter |
| M14 | strike | 0.87 (6/6) | 0.82 (6/6) | 1.00 (6/6) | bomber |
| M15 | escort | 0.14 (1/6) | 0.92 (6/6) | 1.00 (6/6) | fighter |
| M16 | recon | 1.00 (6/6) | 0.86 (6/6) | 0.66 (6/6) | scout |
| M17 | convoy | 0.00 (0/6) | 0.45 (3/6) | 1.00 (6/6) | bomber |
| M18 | defend | 0.00 (0/6) | 0.96 (6/6) | 0.00 (0/6) | fighter |
| M19 (corrected, 12 flights) | strike | 0.00 (0/12) | 0.05 (1/12) | 0.98 (12/12) | bomber |
| M20 | strike | 0.00 (0/6) | 0.33 (2/6) | 0.95 (6/6) | bomber |
| M21 | strike | 0.30 (3/6) | 0.10 (1/6) | 1.00 (6/6) | bomber |
| M22 | intercept | 0.59 (4/6) | 0.99 (6/6) | 0.00 (0/6) | fighter |
| M23 | convoy | 0.00 (0/6) | 0.75 (6/6) | 0.99 (6/6) | bomber |
| M24 | recon | 1.00 (6/6) | 0.86 (6/6) | 0.67 (6/6) | scout |

| Kind | Scout | Fighter | Bomber |
|---|---|---|---|
| Recon | **1.00** | 0.86 | 0.66 |
| Intercept | 0.20 | **0.98** | 0.23 |
| Front support | 0.44 | 0.80 | **0.92** |
| Strike | 0.31 | 0.48 | **0.98** |
| Escort | 0.23 | **0.71** | 0.67 |
| Convoy | 0.16 | 0.65 | **0.76** |
| Defence | 0.14 | **0.98** | 0.00 |
| All kinds, equal weights | 0.35 | 0.78 | 0.60 |

No type leads everywhere and every type leads in at least one kind. Two missions break the pattern, both in favour of the bomber:

- **M12** bomber 0.87, fighter 0.70 (recommended: fighter).
- **M15** bomber 1.00, fighter 0.92 (recommended: fighter). 16 more flights each: bomber 0.86 (14/16), fighter 0.72 (12/16), scout 0.06 (1/16).
  The T3 bomber is unlocked by the first success of M15, so this concerns only repeated flights.

**Guns against tanks (M8-75).** Median mission time of scripted flights with the same seeds before and after, all flights won where nothing else is said:

| Mission | Aircraft | Before | After | Flights |
|---|---|---|---|---|
| M03 | bomber T1 (recommended) | 215 s | 186 s | 4 / 4 |
| M03 | fighter T1 | 247 s | 200 s | 4 / 4 |
| M03 | biplane T1 | not measured | 271 s (won 10 of 11) | - / 11 |
| M12 | fighter T3 (recommended) | 481 s | 458 s | 4 / 4 |
| M12 | bomber T2 | 360 s | 457 s | 4 / 4 |

M03: the bomber was faster on every seed; without the player's weapons 0 of 8 flights were won. The rows of M03 and M12 in the matrix above were flown before this change.

The scout is useful for recon and little else (0.35 over all kinds). The rows of M08, M14 and M15 were flown before the radars became harder
for guns (§4.2); there radars are not a primary target, and their qualification was repeated afterwards (all PASS).

M05 won only 3 of 6 here; 8 more flights with fresh seeds were won 8 of 8.

## 5. Open points

- **Beginners and experienced pilots.** The skill profiles of the scripted pilot do not separate (M05: recruit 24/24, ace 22/24), so they
  cannot stand for people. The owner's 60-75 % and 90-100 % need play tests.
- **M12 and M15**: the bomber did at least as well as the recommended fighter (§4.5). In M12 both are equally fast since M8-75; four flights
  each are a tendency, not a test with an error rate.
- **M15 and the radars.** The CI flight with seed 2 was lost after the change of the radars (§4.2). 16 seeds flown with both contents: 13 won
  before, 12 after, so chance and not a step back. All 32 flights with the present content: 27 won = 84 % (68-93 %). CI now flies seed 3; that
  step checks that the mission can be won, not how often.
- **Scout**: weak outside recon (§4.5). Whether it needs another strength is a design decision.
- **Recon missions have no difficulty number.** M01, M07, M11, M16 and M24 are won by a pilot who knows the way with 10 % of the strength in
  8 of 8 flights: at high altitude nothing hits the scout. What is hard there is to find the targets, which a script cannot show.
- **Other aircraft in escort missions.** M05: biplane 11/16, scout 6/16, bomber 7/16; M15: fighter T2 5/16. The hangar recommends the
  fighter; the others are harder choices, not measured further.
- **Engine crash.** About 1 in 400 headless flights ends with signal 11. All recorded crashes have the same frames in the audio thread, where
  the engine copies the bus list of a playing sound. Reading of the machine code, not proven: the main thread frees that list a few frames
  after a change, and a probe computes hundreds of frames while the audio thread mixes one block. At 60 frames a second the audio thread
  would have to stand still for more than 30 ms. The tool repeats such a flight once and prints a warning.
