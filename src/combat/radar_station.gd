# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Radar station (M4-05, docs/04-aircraft-units.md §3): unarmed. While alive it
## - reveals hostile aircraft within `radar_range_m` to its team (`CombatTarget.change_radar_track`;
##   AI pilots of that team detect revealed targets at `radar_reveal_factor` × their range), and
## - lets SAM sites of its team within their `radar_link_range_m` lock in `lock_time_s` (SamSite).
## The scan runs every SCAN_INTERVAL_S; tracks are released on death and when parked in a pool.
## The antenna (`Turret` pivot) turns at `traverse_speed` (presentation).
class_name RadarStation
extends GroundSite

const GROUP: StringName = &"radar_stations"
## Seconds between radar sweeps (detection latency, not balance).
const SCAN_INTERVAL_S: float = 0.25

## Targets currently tracked (and counted in their `radar_tracks`).
var tracked: Array[CombatTarget] = []

var _scan_timer: float = 0.0


## Nearest operational radar station of `team` within `range_m` of `from`, or null.
static func nearest_operational(from: Node3D, team: Team.Faction, range_m: float) -> RadarStation:
	if from == null or not from.is_inside_tree():
		return null
	var best: RadarStation = null
	var best_d2: float = range_m * range_m
	for node: Node in from.get_tree().get_nodes_in_group(GROUP):
		var radar: RadarStation = node as RadarStation
		if radar == null or not radar.is_operational() or radar.definition.team != team:
			continue
		var d2: float = radar.global_position.distance_squared_to(from.global_position)
		if d2 <= best_d2:
			best_d2 = d2
			best = radar
	return best


func is_operational() -> bool:
	return active and is_inside_tree() and not health.is_dead()


func _configure() -> void:
	add_to_group(GROUP)


func _on_activated() -> void:
	_scan_timer = 0.0


func _on_deactivated() -> void:
	_release_tracks()


func _on_destroyed() -> void:
	_release_tracks()


func _exit_tree() -> void:
	_release_tracks()


func _physics_process(delta: float) -> void:
	if health.is_dead():
		return
	slew_towards(yaw + 179.0, delta)
	_scan_timer -= delta
	if _scan_timer > 0.0:
		return
	_scan_timer += SCAN_INTERVAL_S
	scan()


## One sweep: updates `tracked` to the hostile aircraft within range.
func scan() -> void:
	var now: Array[CombatTarget] = []
	if projectile_pool != null:
		var r: float = definition.radar_range_m * WeatherState.radar_factor()
		var r2: float = r * r
		for t: CombatTarget in projectile_pool.targets():
			if is_hostile_aircraft(t, null) and t.ground_pos.distance_squared_to(_muzzle.origin) <= r2:
				now.append(t)
	for t: CombatTarget in tracked:
		if not now.has(t):
			t.change_radar_track(definition.team, -1)
	for t: CombatTarget in now:
		if not tracked.has(t):
			t.change_radar_track(definition.team, 1)
	tracked = now


func _release_tracks() -> void:
	for t: CombatTarget in tracked:
		t.change_radar_track(definition.team, -1)
	tracked.clear()
