# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Behaviour tuning of an AI pilot (docs/04-aircraft-units.md §2). One resource per difficulty
## preset (`content/ai/*_recruit|pilot|ace.tres`); the flight itself comes from the AircraftDef.
class_name AiProfileDef
extends Resource

@export_group("Identity")
@export var id: StringName = &""
@export var difficulty: Difficulty.Level = Difficulty.Level.PILOT

@export_group("Perception")
## Delay between a decision and its execution (state switches, evasion start).
@export_range(0.0, 3.0, 0.01, "suffix:s") var reaction_time: float = 0.4
## Random heading error applied to gun aiming, re-rolled at every decision.
@export_range(0.0, 30.0, 0.1, "suffix:deg") var aim_error_deg: float = 3.0
## Detection range as a fraction of the aircraft radar range.
@export_range(0.1, 3.0, 0.05) var detection_factor: float = 1.0
## Detection range multiplier against targets revealed by a radar station of the pilot's team (M4-05).
@export_range(1.0, 5.0, 0.05) var radar_reveal_factor: float = 2.0

@export_group("Attack")
## Seconds the pilot has to be a dot on the player's radar before firing guns or missiles at the player (M8-43).
@export_range(0.0, 10.0, 0.1, "suffix:s") var radar_warning_s: float = 1.5
## 0 = cautious (prefers patrol/intercept), 1 = always presses the attack.
@export_range(0.0, 1.0, 0.01) var aggression: float = 0.6
## Fires the gun while the intercept direction is within this angle of the nose (plus aim error).
@export_range(0.5, 30.0, 0.1, "suffix:deg") var gun_fire_cone_deg: float = 6.0
## Uses missiles when the launcher has a lock.
@export var uses_missiles: bool = true
## Fraction of full stick used for manoeuvring (lower = smoother, slower turns).
@export_range(0.1, 1.0, 0.01) var turn_effort: float = 0.9

@export_group("Defence")
## Probability to release flares when a missile is incoming (rolled once per missile warning).
@export_range(0.0, 1.0, 0.01) var flare_chance: float = 0.6
## Seconds of hard break turn after a missile warning.
@export_range(0.0, 10.0, 0.1, "suffix:s") var evade_duration: float = 2.5
## Returns to base below this HP fraction.
@export_range(0.0, 1.0, 0.01) var break_off_hp_ratio: float = 0.25

@export_group("Navigation")
@export var preferred_band: AltitudeBand.Band = AltitudeBand.Band.MID
@export_range(50.0, 5000.0, 10.0, "suffix:m") var patrol_radius: float = 500.0

@export_group("Wingman")
## Lateral and trailing distance of a wingman's formation slot from its leader (M4-06).
@export_range(10.0, 300.0, 1.0, "suffix:m") var formation_spacing_m: float = 45.0
## Cover: hostile aircraft within this distance of the leader are engaged.
@export_range(100.0, 5000.0, 10.0, "suffix:m") var cover_radius_m: float = 1000.0
## Engage ground: hostile ground units within this distance of the leader are attacked.
@export_range(100.0, 5000.0, 10.0, "suffix:m") var ground_search_radius_m: float = 1500.0
## Formation keeping: speed correction (m/s) per metre of along-track slot error.
@export_range(0.0, 5.0, 0.01) var formation_speed_gain: float = 0.6


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if reaction_time < 0.0:
		errors.append("reaction_time must be >= 0")
	if radar_warning_s < 0.0:
		errors.append("radar_warning_s must be >= 0")
	if aim_error_deg < 0.0:
		errors.append("aim_error_deg must be >= 0")
	for value: float in [aggression, flare_chance, break_off_hp_ratio]:
		if value < 0.0 or value > 1.0:
			errors.append("aggression, flare_chance and break_off_hp_ratio must be within [0, 1]")
	if not (turn_effort > 0.0) or turn_effort > 1.0:
		errors.append("turn_effort must be within (0, 1]")
	if not (gun_fire_cone_deg > 0.0):
		errors.append("gun_fire_cone_deg must be > 0")
	if radar_reveal_factor < 1.0:
		errors.append("radar_reveal_factor must be >= 1")
	if not (patrol_radius > 0.0) or not (detection_factor > 0.0):
		errors.append("patrol_radius and detection_factor must be > 0")
	return errors
