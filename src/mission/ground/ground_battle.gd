# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Lane ground battle (M4-04, docs/04-aircraft-units.md §3): tanks and trucks follow lanes between
## capture points, fight with simple rock-paper-scissors rules and capture points by presence.
##
## Low fidelity by design: a fixed-rate simulation (`GroundBattleDef.tick_hz`, 20 Hz) over a pooled
## struct-of-arrays; targets are re-acquired on a staggered interval, not every tick. Each unit owns
## a Health child and a CombatTarget (LOW band, `is_ground`) so aircraft guns, missiles and bombs hit
## it through the regular combat pipeline when `projectile_pool` is set.
##
## Invariants:
## - Deterministic for a given definition, layout and seed (own RNG stream, fixed tick order,
##   damage of one tick is applied after all units have chosen their shots).
## - Living units per side never exceed `max_units_per_side`; slots are reused, never freed mid-battle.
## - Point control stays within [-100, 100] (+100 = Blue owns, -100 = Red owns); a contested point
##   (both sides present) does not change.
## Lanes: Blue moves from distance 0 towards the lane end, Red from the end towards 0.
class_name GroundBattle
extends Node

signal unit_spawned(slot: int)
## A shot of `slot` at `enemy`; `hits` is what the accuracy roll said. For the picture and the sound only (M8-69).
signal shot_fired(slot: int, enemy: int, hits: bool)
signal unit_destroyed(slot: int, team: Team.Faction, kind: GroundUnitDef.Kind)
## `team` is the new owner; NEUTRAL when the previous owner lost the point.
signal point_owner_changed(index: int, team: Team.Faction)

const CONTROL_FULL: float = 100.0
## Runs after aircraft (100) and projectiles so hits of this tick are already applied.
const PHYSICS_PRIORITY: int = 120
## Static seed derivation of the Rng service (preloaded: usable without the autoload, e.g. tools).
const RNG_SERVICE := preload("res://src/core/rng.gd")

## Calls `step(delta)` from `_physics_process` (missions); tests step manually.
var autostep: bool = false
## When set, unit CombatTargets are registered here while alive (aircraft weapons hit them).
var projectile_pool: ProjectilePool
var definition: GroundBattleDef
## Simulated seconds since `start()`.
var elapsed_s: float = 0.0
## Number of simulation ticks run.
var ticks: int = 0

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _accum: float = 0.0
var _started: bool = false
var _waves: bool = true

# Lanes: polyline + cumulative distances.
var _lane_points: Array[PackedVector3Array] = []
var _lane_cum: Array[PackedFloat32Array] = []

# Capture points.
var _cp_pos: PackedVector3Array = PackedVector3Array()
var _cp_lane: PackedInt32Array = PackedInt32Array()
## Ground under each lane, for the picture only.
var _beds: Array[LaneBed] = []
var _cp_dist: PackedFloat32Array = PackedFloat32Array()
var _cp_radius: PackedFloat32Array = PackedFloat32Array()
var _cp_time: PackedFloat32Array = PackedFloat32Array()
var _cp_control: PackedFloat32Array = PackedFloat32Array()
var _cp_owner: PackedInt32Array = PackedInt32Array()
## Map marker id of each point (&"" for points added without a marker).
var _cp_marker: Array[StringName] = []

# Unit pool (struct of arrays). `_active` lists the slots in use, in spawn order.
var _def: Array[GroundUnitDef] = []
var _health: Array[Health] = []
var _target: Array[CombatTarget] = []
var _team: PackedInt32Array = PackedInt32Array()
var _lane: PackedInt32Array = PackedInt32Array()
var _dist: PackedFloat32Array = PackedFloat32Array()
var _prev_dist: PackedFloat32Array = PackedFloat32Array()
var _pos: PackedVector3Array = PackedVector3Array()
var _prev_pos: PackedVector3Array = PackedVector3Array()
var _reload: PackedFloat32Array = PackedFloat32Array()
var _retarget: PackedFloat32Array = PackedFloat32Array()
var _enemy: PackedInt32Array = PackedInt32Array()
var _in_use: PackedByteArray = PackedByteArray()
var _active: PackedInt32Array = PackedInt32Array()
var _free: PackedInt32Array = PackedInt32Array()
var _alive_count: PackedInt32Array = PackedInt32Array([0, 0])
var _next_wave_s: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])

# Damage queued during one tick: target slot, amount, shooter team.
var _hit_slot: PackedInt32Array = PackedInt32Array()
var _hit_amount: PackedFloat32Array = PackedFloat32Array()
var _hit_team: PackedInt32Array = PackedInt32Array()


func _init() -> void:
	process_physics_priority = PHYSICS_PRIORITY


func _physics_process(delta: float) -> void:
	if autostep:
		step(delta)


## Allocates the unit pool. Call once, before lanes are added.
func setup(p_definition: GroundBattleDef, battle_seed: int) -> void:
	assert(p_definition != null, "GroundBattle.setup needs a definition")
	assert(_health.is_empty(), "GroundBattle.setup called twice")
	var errors: PackedStringArray = p_definition.validate()
	if not errors.is_empty():
		push_error("GroundBattle %s: invalid definition: %s" % [p_definition.id, ", ".join(errors)])
	definition = p_definition
	_rng.seed = RNG_SERVICE.derive_seed(battle_seed, &"ground_battle")
	var size: int = definition.max_units_per_side * 2
	_def.resize(size)
	_target.resize(size)
	_team.resize(size)
	_lane.resize(size)
	_enemy.resize(size)
	_dist.resize(size)
	_prev_dist.resize(size)
	_reload.resize(size)
	_retarget.resize(size)
	_pos.resize(size)
	_prev_pos.resize(size)
	_in_use.resize(size)
	for slot: int in range(size - 1, -1, -1):
		var health: Health = Health.new()
		health.name = "Unit%d" % slot
		add_child(health)
		_health.append(health)
		_free.append(slot)
	_health.reverse()


## Adds a lane from world points (Blue start first); returns its index.
func add_lane(points: PackedVector3Array) -> int:
	assert(points.size() >= 2, "GroundBattle lane needs at least 2 points")
	var cum: PackedFloat32Array = PackedFloat32Array([0.0])
	for i: int in range(1, points.size()):
		cum.append(cum[i - 1] + points[i - 1].distance_to(points[i]))
	_lane_points.append(points)
	_lane_cum.append(cum)
	return _lane_points.size() - 1


## Adds a capture point on the nearest lane (or `lane` when >= 0); returns its index.
func add_capture_point(at: Vector3, radius: float, capture_time_s: float, owner: Team.Faction, lane: int = -1) -> int:
	assert(not _lane_points.is_empty(), "GroundBattle: add lanes before capture points")
	var best_lane: int = lane
	var best_dist: float = 0.0
	var best_gap: float = INF
	for l: int in _lane_points.size():
		if lane >= 0 and l != lane:
			continue
		var proj: Vector2 = _project(l, at)
		if proj.y < best_gap:
			best_gap = proj.y
			best_lane = l
			best_dist = proj.x
	_cp_pos.append(at)
	_cp_lane.append(best_lane)
	_cp_dist.append(best_dist)
	_cp_radius.append(radius)
	_cp_time.append(maxf(capture_time_s, 0.1))
	var control: float = 0.0
	if owner == Team.Faction.BLUE:
		control = CONTROL_FULL
	elif owner == Team.Faction.RED:
		control = -CONTROL_FULL
	_cp_control.append(control)
	_cp_owner.append(owner)
	_cp_marker.append(&"")
	return _cp_pos.size() - 1


## Builds lanes and capture points from map markers under `root`. Lanes: LanePath3D whose
## `marker_id` is in `lane_ids` (all lanes when empty). Capture points: every CapturePoint3D within
## `radius` of a lane. Returns the number of lanes added.
func bind_markers(root: Node, lane_ids: Array[StringName]) -> int:
	var added: int = 0
	for node: Node in MapMarkers.collect(root):
		var lane_node: LanePath3D = node as LanePath3D
		if lane_node != null and (lane_ids.is_empty() or lane_ids.has(lane_node.marker_id)):
			if lane_node.world_points().size() >= 2:
				add_lane(lane_node.world_points())
				added += 1
	if added == 0:
		return 0
	for node: Node in MapMarkers.collect(root):
		var cp: CapturePoint3D = node as CapturePoint3D
		if cp == null:
			continue
		var gap: float = INF
		for l: int in _lane_points.size():
			gap = minf(gap, _project(l, cp.global_position).y)
		if gap <= cp.radius:
			var index: int = add_capture_point(cp.global_position, cp.radius, cp.capture_time_s, cp.team)
			_cp_marker[index] = cp.marker_id
	return added


## Starts the battle: spawns the initial waves and schedules the next ones. With `waves` false the
## battle runs without automatic waves (scripted battles, tests: units come from `spawn_unit`).
func start(waves: bool = true) -> void:
	assert(definition != null and not _lane_points.is_empty(), "GroundBattle.start needs setup and lanes")
	_started = true
	_waves = waves
	if not waves:
		return
	for _w: int in definition.initial_waves:
		_spawn_wave(Team.Faction.BLUE)
		_spawn_wave(Team.Faction.RED)
	_next_wave_s[Team.Faction.BLUE] = definition.wave_interval_s
	_next_wave_s[Team.Faction.RED] = definition.wave_interval_s


## Advances the battle by `delta` seconds of game time (runs whole ticks only).
func step(delta: float) -> void:
	if not _started:
		return
	var dt: float = 1.0 / float(definition.tick_hz)
	_accum += delta
	while _accum >= dt - 1e-6:
		_accum -= dt
		_tick(dt)


func lane_count() -> int:
	return _lane_points.size()


func point_count() -> int:
	return _cp_pos.size()


## Index of the capture point bound from the map marker `marker_id` (`bind_markers`), or -1.
func point_index(marker_id: StringName) -> int:
	return _cp_marker.find(marker_id) if marker_id != &"" else -1


## Point control in [-100, 100] (+ = Blue).
func control(index: int) -> float:
	return _cp_control[index]


## Ownership of `team` at a point, 0..100.
func ownership(index: int, team: Team.Faction) -> float:
	var c: float = _cp_control[index]
	return maxf(c, 0.0) if team == Team.Faction.BLUE else maxf(-c, 0.0)


func owner_of(index: int) -> Team.Faction:
	return _cp_owner[index] as Team.Faction


## Blue share of the front over all points, 0..1 (0.5 = even).
func front_balance() -> float:
	if _cp_control.is_empty():
		return 0.5
	var sum: float = 0.0
	for c: float in _cp_control:
		sum += (c + CONTROL_FULL) / (2.0 * CONTROL_FULL)
	return sum / float(_cp_control.size())


func unit_count(team: Team.Faction) -> int:
	return _alive_count[team] if team != Team.Faction.NEUTRAL else 0


## Slots of living units, in spawn order (presentation, tests). Do not modify.
func active_slots() -> PackedInt32Array:
	return _active


## Type of the unit that `health` belongs to; null when it is none of this battle.
func def_of(health: Health) -> GroundUnitDef:
	var slot: int = _health.find(health)
	return _def[slot] if slot >= 0 else null


## Unit state of a slot: def, team, position now and at the previous tick, heading direction.
func slot_def(slot: int) -> GroundUnitDef:
	return _def[slot]


func slot_team(slot: int) -> Team.Faction:
	return _team[slot] as Team.Faction


func slot_position(slot: int, fraction: float = 1.0) -> Vector3:
	return _prev_pos[slot].lerp(_pos[slot], clampf(fraction, 0.0, 1.0))


func slot_forward(slot: int) -> Vector3:
	var lane: int = _lane[slot]
	var ahead: float = _dist[slot] + (4.0 if _team[slot] == Team.Faction.BLUE else -4.0)
	var dir: Vector3 = _lane_position(lane, ahead) - _lane_position(lane, _dist[slot])
	dir.y = 0.0
	if dir.length_squared() < 1e-6:
		return Vector3.FORWARD
	return dir.normalized()


## How the unit stands (M8-65): on the ground of the lane when the map is known (`lay_beds`), else at its height.
func slot_pose(slot: int, fraction: float = 1.0) -> Transform3D:
	var at: Vector3 = slot_position(slot, fraction)
	var forward: Vector3 = slot_forward(slot)
	var lane: int = _lane[slot]
	if lane >= _beds.size() or _beds[lane] == null:
		return Transform3D(Basis.looking_at(forward), at)
	return _beds[lane].pose(at, lerpf(_prev_dist[slot], _dist[slot], clampf(fraction, 0.0, 1.0)), forward)


## Reads the ground under every lane (load time). Presentation only: rules and replays do not depend on it.
func lay_beds(surface: GroundSurface) -> void:
	_beds.clear()
	for points: PackedVector3Array in _lane_points:
		_beds.append(LaneBed.along(points, surface))


func slot_health(slot: int) -> Health:
	return _health[slot]


func slot_combat_target(slot: int) -> CombatTarget:
	return _target[slot]


## Spawns one unit of `def` for `team` on `lane` at `distance` (tests, scripted reinforcements).
## Returns the slot or -1 when the side is at its cap.
func spawn_unit(def: GroundUnitDef, team: Team.Faction, lane: int, distance: float) -> int:
	if _free.is_empty() or _alive_count[team] >= definition.max_units_per_side:
		return -1
	var slot: int = _free[_free.size() - 1]
	_free.remove_at(_free.size() - 1)
	_def[slot] = def
	_team[slot] = team
	_lane[slot] = lane
	_dist[slot] = distance
	_prev_dist[slot] = distance
	_pos[slot] = _lane_position(lane, distance)
	_prev_pos[slot] = _pos[slot]
	_reload[slot] = def.reaction_time + def.ground_fire_interval_s * _rng.randf()
	_retarget[slot] = definition.retarget_interval_s * float(slot % 8) / 8.0
	_enemy[slot] = -1
	_in_use[slot] = 1
	var health: Health = _health[slot]
	health.configure(float(def.max_hp), float(def.armor), team, def.bullet_factor, float(def.bullet_armor()))
	health.bomb_factor = def.bomb_factor
	var ground: Vector2 = Vector2(_pos[slot].x, _pos[slot].z)
	var target: CombatTarget = CombatTarget.new(health, def.collision_radius, AltitudeBand.Band.LOW, ground)
	target.is_ground = true
	_target[slot] = target
	target.stand_at(_pos[slot].y, projectile_pool)
	if projectile_pool != null:
		projectile_pool.register_target(target)
	_active.append(slot)
	_alive_count[team] += 1
	unit_spawned.emit(slot)
	return slot


func lane_length(lane: int) -> float:
	var cum: PackedFloat32Array = _lane_cum[lane]
	return cum[cum.size() - 1]


func _tick(dt: float) -> void:
	ticks += 1
	elapsed_s += dt
	# External deaths precede decisions. Same-tick hits remain simultaneous.
	_reap_dead()
	_hit_slot.clear()
	_hit_amount.clear()
	_hit_team.clear()
	for slot: int in _active:
		_prev_pos[slot] = _pos[slot]
		_prev_dist[slot] = _dist[slot]
		_update_unit(slot, dt)
	_apply_hits()
	_reap_dead()
	_update_capture(dt)
	if _waves:
		_update_waves()
	for slot: int in _active:
		var p: Vector3 = _pos[slot]
		var v: Vector3 = (p - _prev_pos[slot]) / dt
		_target[slot].stand_at(p.y, projectile_pool)
		_target[slot].update(Vector2(p.x, p.z), AltitudeBand.Band.LOW, Vector2(v.x, v.z))


func _update_unit(slot: int, dt: float) -> void:
	var def: GroundUnitDef = _def[slot]
	var enemy: int = _enemy[slot]
	if enemy >= 0 and not _in_range(slot, enemy, def.ground_range_m):
		enemy = -1
		_retarget[slot] = 0.0
	_retarget[slot] -= dt
	if enemy < 0 and _retarget[slot] <= 0.0:
		_retarget[slot] = definition.retarget_interval_s
		enemy = _find_enemy(slot, def.ground_range_m)
	_enemy[slot] = enemy
	if enemy >= 0:
		_fire(slot, enemy, def, dt)
		return
	if _holding_point(slot):
		return
	var dir: float = 1.0 if _team[slot] == Team.Faction.BLUE else -1.0
	var d: float = clampf(_dist[slot] + dir * def.move_speed * dt, -1000.0, lane_length(_lane[slot]) + 1000.0)
	if dir > 0.0:
		d = minf(d, lane_length(_lane[slot]))
	else:
		d = maxf(d, 0.0)
	# A grazing intersection can be narrower than one simulation step.
	var full: float = CONTROL_FULL if dir > 0.0 else -CONTROL_FULL
	for i: int in _cp_dist.size():
		if _cp_lane[i] != _lane[slot] or is_equal_approx(_cp_control[i], full):
			continue
		if (_cp_dist[i] - _dist[slot]) * dir > 0.0 and (d - _cp_dist[i]) * dir >= 0.0:
			d = _cp_dist[i]
	_dist[slot] = d
	_pos[slot] = _lane_position(_lane[slot], d)


func _fire(slot: int, enemy: int, def: GroundUnitDef, dt: float) -> void:
	if not (def.ground_damage > 0.0):
		return
	_reload[slot] -= dt
	if _reload[slot] > 0.0:
		return
	_reload[slot] += def.ground_fire_interval_s
	var hit_roll: float = _rng.randf()
	var spread_roll: float = _rng.randf()
	shot_fired.emit(slot, enemy, hit_roll <= def.ground_accuracy)
	if hit_roll > def.ground_accuracy:
		return
	var multiplier: float = 1.0
	var target_kind: GroundUnitDef.Kind = _def[enemy].kind
	if target_kind == GroundUnitDef.Kind.TRUCK and def.kind == GroundUnitDef.Kind.TANK:
		multiplier = definition.tank_vs_truck_multiplier
	elif target_kind == GroundUnitDef.Kind.TANK:
		multiplier = definition.vs_tank_multiplier
	var spread: float = 1.0 + definition.damage_spread * (2.0 * spread_roll - 1.0)
	_hit_slot.append(enemy)
	_hit_amount.append(def.ground_damage * multiplier * spread)
	_hit_team.append(_team[slot])


## True while the unit stands inside a point of its lane that its side does not fully own.
func _holding_point(slot: int) -> bool:
	var team: int = _team[slot]
	var full: float = CONTROL_FULL if team == Team.Faction.BLUE else -CONTROL_FULL
	for i: int in _cp_pos.size():
		if _cp_lane[i] != _lane[slot] or is_equal_approx(_cp_control[i], full):
			continue
		if _inside_point(slot, i):
			return true
	return false


func _inside_point(slot: int, point: int) -> bool:
	var offset: Vector3 = _pos[slot] - _cp_pos[point]
	return offset.x * offset.x + offset.z * offset.z <= _cp_radius[point] * _cp_radius[point]


func _in_range(slot: int, other: int, range_m: float) -> bool:
	if _in_use[other] == 0 or _health[other].is_dead():
		return false
	var a: Vector3 = _pos[slot]
	var b: Vector3 = _pos[other]
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return dx * dx + dz * dz <= range_m * range_m


## Nearest living enemy within range (ties: lower slot), or -1.
func _find_enemy(slot: int, range_m: float) -> int:
	var team: int = _team[slot]
	var a: Vector3 = _pos[slot]
	var best: int = -1
	var best_d2: float = range_m * range_m
	for other: int in _active:
		if _team[other] == team:
			continue
		var b: Vector3 = _pos[other]
		var dx: float = a.x - b.x
		var dz: float = a.z - b.z
		var d2: float = dx * dx + dz * dz
		if d2 <= best_d2 and not _health[other].is_dead():
			best_d2 = d2
			best = other
	return best


func _apply_hits() -> void:
	for i: int in _hit_slot.size():
		var info: DamageInfo = DamageInfo.new(_hit_amount[i], DamageInfo.Type.EXPLOSIVE, _hit_team[i] as Team.Faction)
		_health[_hit_slot[i]].apply_damage(info)


## Releases every unit whose Health died (ground fire this tick or aircraft weapons since the last tick).
func _reap_dead() -> void:
	var i: int = _active.size() - 1
	while i >= 0:
		var slot: int = _active[i]
		if _health[slot].is_dead():
			_release(i, slot)
		i -= 1


func _release(active_index: int, slot: int) -> void:
	var team: Team.Faction = _team[slot] as Team.Faction
	var kind: GroundUnitDef.Kind = _def[slot].kind
	_active.remove_at(active_index)
	_in_use[slot] = 0
	_alive_count[team] -= 1
	if projectile_pool != null and _target[slot] != null:
		projectile_pool.unregister_target(_target[slot])
	_target[slot] = null
	_free.append(slot)
	if kind == GroundUnitDef.Kind.TRUCK:
		_next_wave_s[team] += definition.truck_loss_delay_s
	unit_destroyed.emit(slot, team, kind)


func _update_capture(dt: float) -> void:
	for i: int in _cp_pos.size():
		var blue: float = 0.0
		var red: float = 0.0
		for slot: int in _active:
			if not _inside_point(slot, i):
				continue
			if _team[slot] == Team.Faction.BLUE:
				blue += _def[slot].capture_weight
			else:
				red += _def[slot].capture_weight
		if (blue > 0.0) == (red > 0.0):
			continue
		var weight: float = minf(maxf(blue, red), definition.max_capture_weight)
		var rate: float = CONTROL_FULL / _cp_time[i] * weight * dt
		var before: float = _cp_control[i]
		var after: float = clampf(before + (rate if blue > 0.0 else -rate), -CONTROL_FULL, CONTROL_FULL)
		_cp_control[i] = after
		_update_owner(i, before, after)


func _update_owner(i: int, before: float, after: float) -> void:
	var owner: int = _cp_owner[i]
	var new_owner: int = owner
	if after >= CONTROL_FULL:
		new_owner = Team.Faction.BLUE
	elif after <= -CONTROL_FULL:
		new_owner = Team.Faction.RED
	elif owner == Team.Faction.BLUE and after <= 0.0 and before > 0.0:
		new_owner = Team.Faction.NEUTRAL
	elif owner == Team.Faction.RED and after >= 0.0 and before < 0.0:
		new_owner = Team.Faction.NEUTRAL
	if new_owner != owner:
		_cp_owner[i] = new_owner
		point_owner_changed.emit(i, new_owner as Team.Faction)


func _update_waves() -> void:
	for team: Team.Faction in [Team.Faction.BLUE, Team.Faction.RED]:
		if elapsed_s + 1e-6 >= _next_wave_s[team]:
			_next_wave_s[team] += definition.wave_interval_s
			_spawn_wave(team)


func _spawn_wave(team: Team.Faction) -> void:
	var wave: Array[GroundUnitDef] = definition.wave_for(team)
	for lane: int in _lane_points.size():
		var length: float = lane_length(lane)
		for i: int in wave.size():
			var behind: float = float(i) * definition.spawn_spacing_m
			var d: float = -behind if team == Team.Faction.BLUE else length + behind
			if spawn_unit(wave[i], team, lane, d) < 0:
				return


## World position at `distance` along a lane; beyond the ends the position stays at the end point
## (spawn columns queue up behind the start).
func _lane_position(lane: int, distance: float) -> Vector3:
	var points: PackedVector3Array = _lane_points[lane]
	var cum: PackedFloat32Array = _lane_cum[lane]
	if distance <= 0.0:
		return points[0]
	var last: int = points.size() - 1
	if distance >= cum[last]:
		return points[last]
	var hi: int = cum.bsearch(distance)
	var lo: int = maxi(hi - 1, 0)
	var seg: float = cum[hi] - cum[lo]
	var t: float = (distance - cum[lo]) / seg if seg > 0.0 else 0.0
	return points[lo].lerp(points[hi], t)


## (distance along lane, ground gap) of the closest lane point to `at` (XZ).
func _project(lane: int, at: Vector3) -> Vector2:
	var points: PackedVector3Array = _lane_points[lane]
	var cum: PackedFloat32Array = _lane_cum[lane]
	var p: Vector2 = Vector2(at.x, at.z)
	var best: Vector2 = Vector2(0.0, INF)
	for i: int in points.size() - 1:
		var a: Vector2 = Vector2(points[i].x, points[i].z)
		var b: Vector2 = Vector2(points[i + 1].x, points[i + 1].z)
		var ab: Vector2 = b - a
		var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0) if ab.length_squared() > 0.0 else 0.0
		var gap: float = p.distance_to(a + ab * t)
		if gap < best.y:
			best = Vector2(cum[i] + (cum[i + 1] - cum[i]) * t, gap)
	return best
