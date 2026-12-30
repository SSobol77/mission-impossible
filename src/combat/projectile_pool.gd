# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pre-allocated pool of fast projectiles (docs/03-architecture.md §4.3, docs/04 §4).
##
## Simulation is data-only (struct of arrays, no node per round): firing never instantiates.
## Each tick every live projectile sweeps the segment it travels and is tested against every
## registered CombatTarget in the target's frame of reference (relative motion), so neither a
## fast round nor a fast target can tunnel through. Hits apply damage via Health.apply_damage.
## Tracers are drawn by one MultiMeshInstance3D allocated in `_ready` (FX-TRACER): faction-tinted
## stretched boxes, only every `TRACER_EVERY`-th round of the pool is visible.
##
## Tick order: units refresh their CombatTarget during their own physics step; this node runs
## after them (process_physics_priority = PHYSICS_PRIORITY).
class_name ProjectilePool
extends Node3D

## `at` is the XZ impact point.
signal projectile_hit(target: CombatTarget, applied: float, weapon: WeaponDef, at: Vector2)
## A flak round (WeaponDef.Kind.FLAK) reached the end of its range without a hit: time-fused burst.
signal flak_burst(at: Vector3)
## A round with a visible tracer went into the ground (dust; the rounds between them stay silent).
signal ground_struck(at: Vector2)

const PHYSICS_PRIORITY: int = 100
const TRACER_LENGTH: float = 8.0
const TRACER_WIDTH: float = 0.22
const TRACER_EVERY: int = 3
## Share of a round's life after which its tracer has joined the path from the muzzle (`MuzzleState.mount`).
const TRACER_JOIN: float = 0.3
const TRACER_COLORS: Dictionary[int, Color] = {
	Team.Faction.BLUE: Color(0.45, 0.95, 1.0),
	Team.Faction.RED: Color(1.0, 0.6, 0.15),
	Team.Faction.NEUTRAL: Color(1.0, 0.9, 0.6),
}
const HIDDEN: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

@export_range(1, 4096) var capacity: int = 512
## Heights for drawing tracers; null draws at y = 0 (tests, headless).
@export var band_heights: AltitudeBandsDef

## Hills of the map (M8-32), shared by everything that shoots over this pool; null = flat ground at 0.
var relief: TerrainFloorDef
## Rounds that could not be fired because every slot was busy (budget telemetry).
var dropped_count: int = 0

var _targets: Array[CombatTarget] = []
# Struct of arrays, indexed by slot.
var _pos: PackedVector2Array
var _vel: PackedVector2Array
var _life: PackedFloat32Array
var _band: PackedInt32Array
## Height of the round and its climb rate; NAN height = the height of its band.
var _height: PackedFloat32Array
var _climb: PackedFloat32Array
var _team: PackedInt32Array
var _shooter_id: PackedInt64Array
var _weapon: Array[WeaponDef] = []
var _shooter_ref: Array[WeakRef] = []
var _free: PackedInt32Array
var _active: PackedInt32Array
var _multimesh: MultiMesh
var _tracers: MultiMeshInstance3D
var _tracer_on: PackedByteArray
var _mount: PackedVector3Array
var _rounds_fired: int = 0


func _init() -> void:
	process_physics_priority = PHYSICS_PRIORITY


func _ready() -> void:
	_allocate()
	_tracers = MultiMeshInstance3D.new()
	_tracers.name = "Tracers"
	_tracers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = _tracer_mesh()
	_multimesh.instance_count = capacity
	# Instances are indexed by slot; free slots carry a zero-scale transform. This keeps physics
	# interpolation per round stable (a dense index would hand an instance to another round).
	for slot: int in capacity:
		_multimesh.set_instance_transform(slot, HIDDEN)
	_tracers.multimesh = _multimesh
	add_child(_tracers)


func _physics_process(delta: float) -> void:
	step(delta)
	_update_tracers()


func register_target(target: CombatTarget) -> void:
	if not _targets.has(target):
		_targets.append(target)


func unregister_target(target: CombatTarget) -> void:
	_targets.erase(target)


## Registered targets (shared array; callers must not modify it).
func targets() -> Array[CombatTarget]:
	return _targets


func target_count() -> int:
	return _targets.size()


func active_count() -> int:
	return _active.size()


## XZ position of the round in `slot` (debug overlay, tests). Undefined for free slots.
func position_of(slot: int) -> Vector2:
	return _pos[slot]


## Fires one round of a gun that stands or flies level: see `fire_from`.
func fire(
	weapon: WeaponDef,
	origin: Vector2,
	band: AltitudeBand.Band,
	direction: Vector2,
	inherited_velocity: Vector2,
	team: Team.Faction,
	shooter: Node,
	rng: RandomNumberGenerator,
) -> int:
	var muzzle: MuzzleState = MuzzleState.new()
	muzzle.origin = origin
	muzzle.band = band
	muzzle.velocity = inherited_velocity
	muzzle.team = team
	muzzle.shooter = shooter
	return fire_from(weapon, muzzle, direction, 0.0, rng)


## Fires one round from `muzzle` toward the unit XZ vector `direction`, `elevation` radians above the
## horizon. The round inherits velocity and climb of the shooter. Spread is drawn from `rng` (a seeded Rng
## stream). Returns the slot or -1 when full.
func fire_from(
	weapon: WeaponDef, muzzle: MuzzleState, direction: Vector2, elevation: float, rng: RandomNumberGenerator
) -> int:
	var team: Team.Faction = muzzle.team
	var shooter: Node = muzzle.shooter
	if _pos.is_empty():
		_allocate()
	if _free.is_empty():
		dropped_count += 1
		return -1
	var slot: int = _free[_free.size() - 1]
	_free.resize(_free.size() - 1)
	var half_spread: float = deg_to_rad(weapon.spread_deg) * 0.5
	var angle: float = rng.randf_range(-half_spread, half_spread) if half_spread > 0.0 else 0.0
	var dir: Vector2 = direction.normalized().rotated(angle)
	_pos[slot] = muzzle.origin
	_vel[slot] = dir * (weapon.projectile_speed * cos(elevation)) + muzzle.velocity
	_life[slot] = weapon.lifetime()
	_band[slot] = muzzle.band
	_height[slot] = muzzle.height
	_climb[slot] = weapon.projectile_speed * sin(elevation) + muzzle.climb
	_team[slot] = team
	_shooter_id[slot] = shooter.get_instance_id() if shooter != null else -1
	_weapon[slot] = weapon
	_shooter_ref[slot] = weakref(shooter) if shooter != null else null
	_mount[slot] = muzzle.mount
	_active.append(slot)
	_tracer_on[slot] = 1 if _rounds_fired % TRACER_EVERY == 0 else 0
	_rounds_fired += 1
	if _multimesh != null and _tracer_on[slot] == 1:
		_multimesh.set_instance_color(slot, tracer_color(team))
		_multimesh.set_instance_transform(slot, _tracer_transform(slot))
		_multimesh.reset_instance_physics_interpolation(slot)
	return slot


static func tracer_color(team: Team.Faction) -> Color:
	return TRACER_COLORS.get(HomeSide.shown(team), TRACER_COLORS[Team.Faction.NEUTRAL])


## True when the round in `slot` draws a tracer.
func has_tracer(slot: int) -> bool:
	return _tracer_on[slot] == 1


## Rounds whose tracer is drawn now.
func visible_tracer_count() -> int:
	var count: int = 0
	for i: int in _active.size():
		count += _tracer_on[_active[i]]
	return count


## Advances every live projectile by `delta` and resolves hits. Public for deterministic tests.
func step(delta: float) -> void:
	var i: int = 0
	while i < _active.size():
		var slot: int = _active[i]
		var p0: Vector2 = _pos[slot]
		var p1: Vector2 = p0 + _vel[slot] * delta
		var landing: float = _landing(slot, delta)
		var round_radius: float = _weapon[slot].projectile_radius
		var hit_index: int = -1
		var hit_s: float = INF
		for t: int in _targets.size():
			var target: CombatTarget = _targets[t]
			# The geometry comes first: nearly every pair of round and target ends here.
			var s: float = swept_circle_hit(
				p0 - target.previous_ground_pos, p1 - target.ground_pos, target.radius + round_radius
			)
			if s >= hit_s or s > landing:
				continue
			if _can_hit(slot, target) and _meets_height(slot, target, s, landing, delta):
				hit_s = s
				hit_index = t
		if hit_index >= 0:
			_resolve_hit(slot, _targets[hit_index], p0.lerp(p1, hit_s))
			_release(i)
			continue
		if landing <= 1.0:
			if _tracer_on[slot] == 1:
				ground_struck.emit(p0.lerp(p1, landing))
			_release(i)
			continue
		_pos[slot] = p1
		_height[slot] += _climb[slot] * delta
		_life[slot] -= delta
		if _life[slot] <= 0.0:
			if _weapon[slot].kind == WeaponDef.Kind.FLAK:
				flak_burst.emit(Vector3(p1.x, _drawn_height(slot), p1.y))
			_release(i)
			continue
		i += 1


## Earliest fraction s in [0, 1] at which the segment a→b (relative to a circle at the origin)
## is within `radius`, or INF. Starting inside counts as s = 0.
static func swept_circle_hit(a: Vector2, b: Vector2, radius: float) -> float:
	var r2: float = radius * radius
	if a.length_squared() <= r2:
		return 0.0
	var d: Vector2 = b - a
	var dd: float = d.length_squared()
	if dd <= 0.0:
		return INF
	# |a + s d|^2 = r^2  ->  dd s^2 + 2 (a.d) s + (|a|^2 - r^2) = 0
	var ad: float = a.dot(d)
	if ad >= 0.0:
		return INF
	var c: float = a.length_squared() - r2
	var disc: float = ad * ad - dd * c
	if disc < 0.0:
		return INF
	var s: float = (-ad - sqrt(disc)) / dd
	return s if s >= 0.0 and s <= 1.0 else INF


func _can_hit(slot: int, target: CombatTarget) -> bool:
	if not target.is_alive():
		return false
	var weapon: WeaponDef = _weapon[slot]
	if (target.is_ground and not weapon.hits_ground) or (not target.is_ground and not weapon.hits_air):
		return false
	if _shooter_id[slot] != -1 and target.owner_id() == _shooter_id[slot]:
		return false
	var team: int = _team[slot]
	if team == target.team() and team != Team.Faction.NEUTRAL and not target.health.friendly_fire:
		# Rounds pass through friendlies when friendly fire is off.
		return false
	if weapon.uses_height(_height[slot], target.aim_height()):
		return weapon.targets_band(target.band)
	return weapon.can_hit_band(_band[slot] as AltitudeBand.Band, target.band)


## Fraction of the tick at which the round reaches the ground, INF when it stays above it.
func _landing(slot: int, delta: float) -> float:
	if relief != null and relief.applies_at(_pos[slot].x, _pos[slot].y):
		return _landing_on_relief(slot, delta)
	var drop: float = -_climb[slot] * delta
	if is_nan(_height[slot]) or drop <= 0.0 or drop < _height[slot]:
		return INF
	return maxf(_height[slot], 0.0) / drop


func _landing_on_relief(slot: int, delta: float) -> float:
	if is_nan(_height[slot]):
		return INF
	var p0: Vector2 = _pos[slot]
	var p1: Vector2 = p0 + _vel[slot] * delta
	var after: float = _height[slot] + _climb[slot] * delta - relief.height_at(p1.x, p1.y)
	if after > 0.0:
		return INF
	var before: float = maxf(_height[slot] - relief.height_at(p0.x, p0.y), 0.0)
	return before / (before - after) if before > 0.0 else 0.0


## Vertical part of the hit test at fraction `s` of the tick; true for weapons that use band rules.
func _meets_height(slot: int, target: CombatTarget, s: float, landing: float, delta: float) -> bool:
	var weapon: WeaponDef = _weapon[slot]
	if not weapon.uses_height(_height[slot], target.aim_height()):
		return true
	var round_height: float = _height[slot] + _climb[slot] * delta * s
	if target.is_ground:
		if round_height - target.ground_height <= target.radius + weapon.hit_height_m:
			return true
		# A steep round that comes in over the target can still land on it within this tick.
		var end: Vector2 = _pos[slot] + _vel[slot] * delta * landing if landing <= 1.0 else Vector2.INF
		return end.distance_to(target.ground_pos) <= target.radius + weapon.projectile_radius
	var target_height: float = lerpf(target.previous_height, target.height, s)
	return absf(round_height - target_height) <= target.radius + weapon.hit_height_m


## Height for drawing: the round's own, not below the ground, or that of its band.
func _drawn_height(slot: int) -> float:
	if not is_nan(_height[slot]):
		return maxf(_height[slot], 0.0)
	return band_heights.height_of(_band[slot] as AltitudeBand.Band) if band_heights != null else 0.0


func _resolve_hit(slot: int, target: CombatTarget, at: Vector2) -> void:
	var weapon: WeaponDef = _weapon[slot]
	var ref: WeakRef = _shooter_ref[slot]
	var shooter: Node = null
	if ref != null:
		var obj: Object = ref.get_ref()
		if obj != null and is_instance_valid(obj):
			shooter = obj as Node
	var info: DamageInfo = DamageInfo.new(
		weapon.damage, weapon.damage_type as DamageInfo.Type, _team[slot] as Team.Faction, shooter
	)
	info.ignores_armor = weapon.ignores_armor
	var applied: float = target.health.apply_damage(info)
	projectile_hit.emit(target, applied, weapon, at)


## Removes active entry `i` (swap-remove, deterministic) and returns its slot to the free list.
func _release(i: int) -> void:
	var slot: int = _active[i]
	var last: int = _active.size() - 1
	_active[i] = _active[last]
	_active.resize(last)
	_weapon[slot] = null
	_shooter_ref[slot] = null
	_free.append(slot)
	if _multimesh != null and _tracer_on[slot] == 1:
		_multimesh.set_instance_transform(slot, HIDDEN)
		_multimesh.reset_instance_physics_interpolation(slot)
	_tracer_on[slot] = 0


func _allocate() -> void:
	_pos = PackedVector2Array()
	_pos.resize(capacity)
	_vel = PackedVector2Array()
	_vel.resize(capacity)
	_life = PackedFloat32Array()
	_life.resize(capacity)
	_band = PackedInt32Array()
	_band.resize(capacity)
	_height = PackedFloat32Array()
	_height.resize(capacity)
	_climb = PackedFloat32Array()
	_climb.resize(capacity)
	_team = PackedInt32Array()
	_team.resize(capacity)
	_shooter_id = PackedInt64Array()
	_shooter_id.resize(capacity)
	_tracer_on = PackedByteArray()
	_tracer_on.resize(capacity)
	_mount.resize(capacity)
	_weapon.resize(capacity)
	_shooter_ref.resize(capacity)
	_active = PackedInt32Array()
	_free = PackedInt32Array()
	# Highest slot on top so slot 0 is used first (stable, readable debugging).
	for slot: int in range(capacity - 1, -1, -1):
		_free.append(slot)


func _update_tracers() -> void:
	if _multimesh == null:
		return
	for i: int in _active.size():
		var slot: int = _active[i]
		if _tracer_on[slot] == 1:
			_multimesh.set_instance_transform(slot, _tracer_transform(slot))


func _tracer_transform(slot: int) -> Transform3D:
	var vel: Vector2 = _vel[slot]
	var forward: Vector3 = Vector3(vel.x, _climb[slot], vel.y).normalized()
	var origin: Vector3 = Vector3(_pos[slot].x, _drawn_height(slot), _pos[slot].y)
	var left: float = _life[slot] / _weapon[slot].lifetime()
	origin += _mount[slot] * clampf((left - 1.0 + TRACER_JOIN) / TRACER_JOIN, 0.0, 1.0)
	var basis: Basis = Basis.looking_at(forward, Vector3.UP) if forward != Vector3.ZERO else Basis.IDENTITY
	# Night and storms (M7-02): thicker, slightly longer tracers keep gunfire readable.
	var emphasis: float = WeatherState.tracer_emphasis_now()
	if emphasis > 1.0:
		basis = basis * Basis.from_scale(Vector3(emphasis, emphasis, 1.0 + 0.5 * (emphasis - 1.0)))
	return Transform3D(basis, origin)


func _tracer_mesh() -> Mesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = Vector3(TRACER_WIDTH, TRACER_WIDTH, TRACER_LENGTH)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	mesh.material = material
	return mesh
