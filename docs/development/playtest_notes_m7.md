# M7-10 playtest notes: full campaign balance

Date: 2026-12-19. Difficulty: Pilot. Build: branch `m7/M7-10-balance` (Godot 4.8 stable, headless,
`--fixed-fps 60`). These runs use the autopilot in `tools/probe_mission_roles.tscn`
(`StrikeInputSource` plus the AI pilot for interception). The autopilot flies straight at its
target, does not use terrain masking and drops flares on a fixed rule, so a failed run means the
mission is hard for a script, not that it is unwinnable for a person. The human checks listed
at the end are still open, and issue #78 stays open until they are done.

## 1. Credit curve

Model: `src/campaign/economy_curve.gd` (`EconomyCurve`), report: `tools/economy_report.gd`,
test: `tests/integration/campaign/test_economy_curve.gd`. Inputs are the shipped campaign
(`content/campaign/blue_campaign.tres`, 21 missions M00 to M20) and `content/campaign/economy.tres`.

- Upgrade prices are now 70, 120 and 200 credits per level (were 100, 200 and 350). That is 390
  credits per track, 3 tracks (engine, armour, weapons), on the 9 Blue airframes the campaign
  gives the player (the 3 tier-1 aircraft plus the 6 reward unlocks): 10,530 credits in total.
- Income counts first completions only: base credits, stars times per-star credits, and kills at
  60 % of each mission's Red units (`expected_kill_fraction`). Replays pay 50 %
  (`replay_percent`). They are a catch-up for a player who is short, so they are not part of the
  curve.
- Result (`godot --headless --path . -s tools/economy_report.gd`):

| End of act | Missions | 50 % stars | 67 % | 70 % | 85 % | 100 % |
|------------|----------|------------|------|------|------|-------|
| I   | 6  | 1,858 | 2,077 | 2,116 | 2,310 | 2,503 |
| II  | 11 | 4,018 | 4,466 | 4,546 | 4,942 | 5,338 |
| III | 16 | 6,390 | 7,099 | 7,224 | 7,849 | 8,475 |
| IV  | 21 | 9,347 | 10,356 | 10,535 | 11,426 | 12,317 |

  Break-even star share: 0.70. At 70 % of the stars a player can buy every upgrade by the end of
  Act IV (10,535 ≥ 10,530); at 69 % they cannot (about 10,476). The test pins this: break-even
  within [0.69, 0.701], all upgrades affordable at 70 %, not at 67 %.
- Unit tests that assert exact credit totals after purchases changed with the prices
  (`test_campaign_service.gd`, `test_hangar.gd`).

## 2. Mission changes

- M19 Air Defence Grid: the two SAMs at the citadel gate are removed from the mission (the map
  keeps their markers). They guarded no M19 target and made all six SAM sites radar-linked over
  the whole grid. M19 now has 4 radars and 4 SAMs (one beside each radar), still 2 x 2 flak guns.
  Base credits 320 → 330 keep the curve at its 0.70 break-even with two fewer kills.
  A second change (flak 2 → 1 per site) did not change the autopilot result and was not kept.

## 3. Autopilot runs (informational)

`PROBE_MISSION=res://content/missions/<id>/mission.tres PROBE_ROLES=<role> PROBE_AIRCRAFT=<id>
godot --headless --fixed-fps 60 --path . res://tools/probe_mission_roles.tscn`

| Mission | Aircraft | Result | Stars | Kills | Lives lost | Time |
|---------|----------|--------|-------|-------|------------|------|
| M09 | fighter T2 | primary failed | 0 | 3 | 1 | 156 s |
| M09 | fighter T1 | primary failed | 0 | 1 | 0 | 133 s |
| M13 | fighter T3 | out of lives | 0 | 2 | 4 | 138 s |
| M13 | fighter T2 | out of lives | 0 | 1 | 4 | 147 s |
| M15 | fighter T3 | success | 3 | 8 | 0 | 92 s |
| M15 | fighter T2 | primary failed | 0 | 2 | 1 | 61 s |
| M15 | scout T3 | primary failed | 0 | 3 | 2 | 64 s |
| M18 | fighter T3 | primary failed | 0 | 1 | 0 | 82 s |
| M18 | fighter T2 | primary failed | 0 | 0 | 0 | 82 s |
| M19 (6 SAMs) | bomber T3 | out of lives | 0 | 3 | 4 | 183 s |
| M19 (6 SAMs) | fighter T3 | out of lives | 0 | 10 | 4 | 169 s |
| M19 (6 SAMs) | bomber T2 | out of lives | 0 | 4 | 4 | 170 s |
| M19 (4 SAMs) | bomber T3 | out of lives | 0 | 4 | 4 | 232 s |
| M19 (4 SAMs) | fighter T3 | out of lives | 0 | 8 | 4 | 175 s |
| M20 | bomber T3 | out of lives | 0 | 6 | 4 | 304 s |
| M20 | scout T3 | out of lives | 0 | 6 | 4 | 118 s |
| M20 | fighter T3 | success | 2 | 9 | 1 | 192 s |

What the traces show:

- M09 and M18 are interception missions. The probe has no interception logic for raids (it
  chases the nearest threat), so the raids reach their target. Same as M02 and M13 before.
- M19: the fighter T3 strafes at LOW and kills 8 of 12 ground units in about 150 s, but each
  life ends to the radar-linked SAMs or the flak on the next site. The two T3 night fighters
  (150 s) take its last life. With the gate SAMs gone the bomber survives longer (232 s, 6
  passes) but still loses all lives.
- M20: the fighter T3 can win the finale alone (2 stars). The bomber destroys the HQ and is then
  lost to the counter-attack, because the probe cannot use the hangar swap.

## 4. Human playtest checklist (open, issue #78)

| Mission | What to check | Change if it fails |
|---------|---------------|--------------------|
| M09 | Fighter T2 can stop the raid with 2 wingmen. | Fewer bombers in wave 2, or a later wave 2. |
| M13 | Fighter T3 can stop 9 storm bombers; at most 4 reach the beach. | Raise the allowed losses or remove a raid. |
| M15 | Fighter T2 and scout T3 can escort; bombers survive wave 2. | Ease wave 2. |
| M18 | The field survives the first raid with wingmen. | Ease the first raid. |
| M19 | Bomber T3 at night can kill the four radars; SAM warnings give time to react. | Move SAMs > 500 m from the radars, or raise the lock time without radar. |
| M20 | Whole finale with the hangar swaps: scout recon, bomber strike, fighter hold. | Shorter hold or a smaller counter-attack. |
| All | Stars earned over Acts I-IV, and credits left after buying the upgrades you want. | Re-run `economy_report.gd` after any reward change. |
