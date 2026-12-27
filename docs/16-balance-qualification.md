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
| Q5 | Does the difficulty rise? | Share of the aircraft's hit points and firepower at which the pilot loses half of the flights, per mission | Up-down method, 12 flights; no pass mark yet |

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
```

## 4. Results of 2026-12-27

### 4.1 Missions (Q1, Q2): all 24 pass

Wins/flights; in brackets the worse end of the 95 % Wilson interval. "Alone" is the control run without weapons.

| Mission | Aircraft | Alone | With the pilot | Median time |
|---|---|---|---|---|
| M01 | `blue_scout_t1` | 0/10 (max 28 %) | 8/8 (min 68 %) | 31 s |
| M02 | `blue_fighter_t1` | 0/10 (max 28 %) | 8/8 (min 68 %) | 140 s |
| M03 | `blue_bomber_t1` | 1/14 (max 31 %) | 8/8 (min 68 %) | 213 s |
| M04 | `blue_bomber_t1` | 0/10 (max 28 %) | 8/8 (min 68 %) | 245 s |
| M05 | `blue_fighter_t1` | 1/14 (max 31 %) | 9/10 (min 60 %) | 86 s |
| M06 | `blue_fighter_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 65 s |
| M07 | `blue_scout_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 61 s |
| M08 | `blue_bomber_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 308 s |
| M09 | `blue_fighter_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 292 s |
| M10 | `blue_bomber_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 137 s |
| M11 | `blue_scout_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 65 s |
| M12 | `blue_fighter_t3` | 1/14 (max 31 %) | 8/8 (min 68 %) | 502 s |
| M13 | `blue_fighter_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 261 s |
| M14 | `blue_bomber_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 179 s |
| M15 | `blue_fighter_t3` | 0/10 (max 28 %) | 11/13 (min 58 %) | 96 s |
| M16 | `blue_scout_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 100 s |
| M17 | `blue_bomber_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 142 s |
| M18 | `blue_fighter_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 265 s |
| M19 | `blue_bomber_t3` | 0/10 (max 28 %) | 11/13 (min 58 %) | 348 s |
| M20 | `blue_bomber_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 318 s |
| M21 | `blue_bomber_t1` | 0/10 (max 28 %) | 8/8 (min 68 %) | 312 s |
| M22 | `blue_fighter_t2` | 1/14 (max 31 %) | 8/8 (min 68 %) | 159 s |
| M23 | `blue_bomber_t2` | 0/10 (max 28 %) | 8/8 (min 68 %) | 352 s |
| M24 | `blue_scout_t3` | 0/10 (max 28 %) | 8/8 (min 68 %) | 92 s |

The intervals are wide on purpose of the method: 0/10 decides between 10 % and 35 %, it does not prove 0 %. Longer series exist for the
two escort missions, flown with seeds that were not used for tuning:

| Mission | Alone | Recommended fighter |
|---|---|---|
| M05 | 0/40 (max 9 %) | 36/40 = 90 % (77-96 %) |
| M15 | 1/32 (max 16 %) | 28/32 = 88 % (72-95 %) |

What the first qualification found and what changed:

- **M03** was won 4 times of 9 without a shot: the front pushed itself across. A carrier in the Red wave stops it: 1/14, with help 8/8.
- **M05**: an earlier 0/12 without the player came from a fault. Hunting pilots looked for new targets at 1.25 times their detection range.
  With the plain range the bombers got through alone in 11 of 12 flights, so the interceptors were moved ahead of the bombers' route.
- **M15** was won 7 of 16 alone and 9 of 16 with the fighter; it now has the same escort rules as M05.

### 4.2 Roles (Q3)

| Mission | Role aircraft | Rival | Faster on | p | Verdict |
|---|---|---|---|---|---|
| M04 | bomber T1 | fighter T1 | 8 of 8 seeds | 0.004 | PASS |
| M08 | bomber T2 | fighter T2 | 10 of 10 seeds | 0.001 | PASS |
| M23 | bomber T2 | fighter T2 | 8 of 8 seeds | 0.004 | PASS |
| M19 | bomber T3 (won 8/10) | fighter T3 (won 1/10) | 7 of 8 decided seeds | 0.035 | PASS |

In M08 both aircraft win, the bomber sooner; with both flying the same default target order the difference is small (440 s against 466 s).

## 5. Open points

- **Beginners and experienced pilots.** The skill profiles of the scripted pilot do not separate (M05: recruit 24/24, ace 22/24), so they
  cannot stand for people. The owner's 60-75 % and 90-100 % need play tests.
- **Q4 and Q5** (clans with 2,400 fights a tier, difficulty curve) are not decided on this content yet.
- **Other aircraft in escort missions.** M05: biplane 11/16, scout 6/16, bomber 7/16; M15: fighter T2 5/16. The hangar recommends the
  fighter; the others are harder choices, not measured further.
- **Engine crash at start.** 2 of about 900 headless starts under full load ended with signal 11 inside the engine before a mission began.
  The tool repeats such a flight once and prints a warning. Not seen in a game with a window; cause unknown.
