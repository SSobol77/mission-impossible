# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pre-allocated pool of free-fall bombs (M4-02, docs/04-aircraft-units.md §1, §6).
##
## Ballistics: a released bomb keeps the carrier's ground velocity (no drag) and falls from its
## release height with `weapon.fall_gravity`, so it lands after t = sqrt(2h / g) at
## origin + v·t. `predict_impact` uses the same formula; the HUD bomb sight shows it.
## Wind (M7-02): v is the carrier's ground velocity plus `weapon.wind_drift` × the wind at release
## (`release_velocity`, WeatherState); the bomb sight uses the same velocity, so it stays exact.
## Impact: every living ground target (CombatTarget.is_ground) hostile to the bomb's team within
## `weapon.blast_radius_m` of the impact point (measured to the target's edge) takes
## `weapon.damage × (1 − d / radius)` (linear falloff, at least Health.MIN_DAMAGE after armour).
## Friendly units are spared by Health's friendly-fire rule. Targets come from the bound
## ProjectilePool's registry. No nodes are created after `_ready`; one MultiMesh draws the bombs.
## Hills (M8-32): with the pool's `relief` a bomb lands where its path meets the slope (`landing_time`).
## Guided glide bombs (`weapon.guided`, Bomber T3, M4-08) add a sideways displacement on top of
## that path: each tick the carrier passes its turn input (`steer_guided`), which accelerates the
## bomb perpendicular to its release velocity (right = +1) by up to `steer_accel`, the sideways
## speed capped at `max_steer_speed`. Unguided bombs follow the closed-form path exactly.
class_name BombPool
extends Node3D

## `hits` = ground units damaged by this bomb.
signal bomb_impact(at: Vector2, weapon: WeaponDef, hits: int)
## The same impact for the aircraft that dropped the bomb (HUD message); null when it is gone.
signal bomb_landed(shooter: Node, hits: int)

const PHYSICS_PRIORITY: int = 100
const HIDDEN: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
## Longest step along the path when looking for the slope it meets.
const RELIEF_STEP_S: float = 0.1
const BODY_LENGTH: float = 1.8
const BODY_WIDTH: float = 0.45

@export_range(1, 256) var capacity: int = 24

## Registry of hit-test records (shared with guns and missiles).
var projectile_pool: ProjectilePool
var dropped_count: int = 0
var impacts_total: int = 0

var _origin: PackedVector2Array
var _vel: PackedVector2Array
var _height0: PackedFloat32Array
var _time: PackedFloat32Array
var _fall: PackedFloat32Array
var _team: PackedInt32Array
## Guided bombs: sideways displacement and velocity (XZ) and this tick's steer input.
var _steer_offset: PackedVector2Array
var _steer_vel: PackedVector2Array
var _steer_input: PackedFloat32Array
var _weapon: Array[WeaponDef] = []
var _shooter_ref: Array[WeakRef] = []
var _free: PackedInt32Array
var _active: PackedInt32Array
var _multimesh: MultiMesh
## Turns the in-flight mesh onto -Z (identity for the WP model, see `_ready`).
var _axis: Basis = Basis.IDENTITY


func _init() -> void:
	process_physics_priority = PHYSICS_PRIORITY


func _ready() -> void:
	if _origin.is_empty():
		_allocate()
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "Bombs"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	# WP-NEU-BOMB-250 (M4-12, nose along -Z) for every bomb in flight, one draw call; the capsule
	# fallback is built along +Y and turned onto -Z by `_axis`.
	var mesh: Mesh = WeaponModels.mesh_at(WeaponModels.BOMB_250)
	_axis = Basis.IDENTITY
	if mesh == null:
		var capsule: CapsuleMesh = CapsuleMesh.new()
		capsule.radius = BODY_WIDTH * 0.5
		capsule.height = BODY_LENGTH
		capsule.radial_segments = 6
		capsule.rings = 1
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = Color(0.22, 0.25, 0.2)
		capsule.material = material
		mesh = capsule
		_axis = Basis(Vector3.RIGHT, PI * 0.5)
	_multimesh.mesh = mesh
	_multimesh.instance_count = capacity
	for slot: int in capacity:
		_multimesh.set_instance_transform(slot, HIDDEN)
	mmi.multimesh = _multimesh
	add_child(mmi)


func _physics_process(delta: float) -> void:
	step(delta)
	if _multimesh != null:
		for i: int in _active.size():
			var slot: int = _active[i]
			_multimesh.set_instance_transform(slot, _transform_of(slot))


## Seconds a bomb released at `height` (m above ground) falls with `gravity`.
static func fall_time(height: float, gravity: float) -> float:
	if not (height > 0.0) or not (gravity > 0.0):
		return 0.0
	return sqrt(2.0 * height / gravity)


## Ground impact point of a bomb released at `origin` (XZ) moving with `velocity` (XZ) from `height`.
static func predict_impact(origin: Vector2, velocity: Vector2, height: float, gravity: float) -> Vector2:
	return origin + velocity * fall_time(height, gravity)


## Seconds until a bomb on the path of `predict_impact` meets the hills of `relief` (null = flat ground).
static func landing_time(
	origin: Vector2, velocity: Vector2, height: float, gravity: float, relief: TerrainFloorDef
) -> float:
	var flat: float = fall_time(height, gravity)
	if relief == null or flat <= 0.0:
		return flat
	var steps: int = ceili(flat / RELIEF_STEP_S)
	var before: float = maxf(height - relief.height_at(origin.x, origin.y), 0.0)
	for i: int in steps:
		var t: float = flat * (i + 1) / steps
		var at: Vector2 = origin + velocity * t
		var after: float = height - 0.5 * gravity * t * t - relief.height_at(at.x, at.y)
		if after <= 0.0:
			return flat * (i + (before / (before - after) if before > 0.0 else 0.0)) / steps
		before = after
	return flat


## Ground velocity of a bomb released by a carrier moving at `carrier_velocity` (XZ) in `wind`.
static func release_velocity(carrier_velocity: Vector2, weapon: WeaponDef, wind: Vector2) -> Vector2:
	return carrier_velocity + wind * weapon.wind_drift


## Damage at `distance` from the centre of a blast (linear falloff to 0 at `radius`).
static func falloff_damage(damage: float, distance: float, radius: float) -> float:
	if not (radius > 0.0) or distance >= radius:
		return 0.0
	return damage * (1.0 - maxf(distance, 0.0) / radius)


func active_count() -> int:
	return _active.size()


## Current XZ position of `slot`.
func position_of(slot: int) -> Vector2:
	return _origin[slot] + _vel[slot] * _time[slot] + _steer_offset[slot]


## Height above ground of `slot`.
func height_of(slot: int) -> float:
	var t: float = _time[slot]
	return maxf(_height0[slot] - 0.5 * _weapon[slot].fall_gravity * t * t, 0.0)


## Releases a bomb. Returns the slot or -1 when the pool is full.
func drop(weapon: WeaponDef, muzzle: MuzzleState, height: float) -> int:
	assert(weapon.kind == WeaponDef.Kind.BOMB, "BombPool.drop needs a bomb WeaponDef")
	if _origin.is_empty():
		_allocate()
	if _free.is_empty():
		dropped_count += 1
		return -1
	var slot: int = _free[_free.size() - 1]
	_free.resize(_free.size() - 1)
	_origin[slot] = muzzle.origin
	_vel[slot] = release_velocity(muzzle.velocity, weapon, WeatherState.wind_now())
	_height0[slot] = maxf(height, 0.0)
	_time[slot] = 0.0
	# A guided bomb leaves the predicted path, so `step` looks for its slope every tick.
	var hills: TerrainFloorDef = null if weapon.guided else _relief()
	_fall[slot] = landing_time(_origin[slot], _vel[slot], _height0[slot], weapon.fall_gravity, hills)
	_team[slot] = muzzle.team
	_steer_offset[slot] = Vector2.ZERO
	_steer_vel[slot] = Vector2.ZERO
	_steer_input[slot] = 0.0
	_weapon[slot] = weapon
	_shooter_ref[slot] = weakref(muzzle.shooter) if muzzle.shooter != null else null
	_active.append(slot)
	if _multimesh != null:
		_multimesh.set_instance_transform(slot, _transform_of(slot))
		_multimesh.reset_instance_physics_interpolation(slot)
	return slot


## Steer input (-1 left .. +1 right, relative to each bomb's release direction) for this tick of
## every guided bomb released by `shooter`. Call before the pool steps (carriers run first).
func steer_guided(shooter: Node, input: float) -> void:
	var value: float = clampf(input, -1.0, 1.0)
	for i: int in _active.size():
		var slot: int = _active[i]
		if not _weapon[slot].guided:
			continue
		var ref: WeakRef = _shooter_ref[slot]
		if ref != null and ref.get_ref() == shooter:
			_steer_input[slot] = value


## Number of guided bombs in flight released by `shooter`.
func guided_in_flight(shooter: Node) -> int:
	var count: int = 0
	for i: int in _active.size():
		var slot: int = _active[i]
		var ref: WeakRef = _shooter_ref[slot]
		if _weapon[slot].guided and ref != null and ref.get_ref() == shooter:
			count += 1
	return count


## Advances every falling bomb by `delta` and resolves impacts. Public for deterministic tests.
func step(delta: float) -> void:
	var i: int = 0
	while i < _active.size():
		var slot: int = _active[i]
		if _weapon[slot].guided:
			_steer(slot, minf(delta, _fall[slot] - _time[slot]))
		_time[slot] += delta
		if _weapon[slot].guided and _is_in_slope(slot):
			_fall[slot] = minf(_time[slot], _fall[slot])
		if _time[slot] >= _fall[slot]:
			# Land exactly at the ballistic impact point (sub-tick accurate).
			_time[slot] = _fall[slot]
			_impact(slot, position_of(slot))
			_release(i)
			continue
		i += 1


func _relief() -> TerrainFloorDef:
	return projectile_pool.relief if projectile_pool != null else null


func _is_in_slope(slot: int) -> bool:
	var hills: TerrainFloorDef = _relief()
	if hills == null:
		return false
	var at: Vector2 = position_of(slot)
	return height_of(slot) <= hills.height_at(at.x, at.y)


func _steer(slot: int, dt: float) -> void:
	var weapon: WeaponDef = _weapon[slot]
	var heading: Vector2 = _vel[slot]
	if heading.length_squared() < 1e-6 or dt <= 0.0:
		_steer_input[slot] = 0.0
		return
	# Right of the release direction in XZ: forward (0, -1) has right (1, 0), i.e. (-v.y, v.x).
	var right: Vector2 = Vector2(-heading.y, heading.x).normalized()
	var v: Vector2 = _steer_vel[slot] + right * (_steer_input[slot] * weapon.steer_accel * dt)
	v = v.limit_length(weapon.max_steer_speed)
	_steer_vel[slot] = v
	_steer_offset[slot] += v * dt
	# The input holds for one tick only: the carrier refreshes it every tick it keeps steering.
	_steer_input[slot] = 0.0


func _impact(slot: int, at: Vector2) -> void:
	var weapon: WeaponDef = _weapon[slot]
	var team: Team.Faction = _team[slot] as Team.Faction
	var shooter: Node = null
	var ref: WeakRef = _shooter_ref[slot]
	if ref != null:
		var obj: Object = ref.get_ref()
		if obj != null and is_instance_valid(obj):
			shooter = obj as Node
	var hits: int = 0
	if projectile_pool != null:
		# Copy: a death handler may unregister targets while we iterate.
		var targets: Array[CombatTarget] = projectile_pool.targets().duplicate()
		for target: CombatTarget in targets:
			if not target.is_alive() or not target.is_ground or not weapon.hits_ground:
				continue
			if not Team.is_hostile(team, target.team()):
				continue
			var distance: float = maxf(at.distance_to(target.ground_pos) - target.radius, 0.0)
			var amount: float = falloff_damage(weapon.damage, distance, weapon.blast_radius_m)
			if amount <= 0.0:
				continue
			var info: DamageInfo = DamageInfo.new(amount, DamageInfo.Type.EXPLOSIVE, team, shooter)
			info.is_bomb = true
			target.health.apply_damage(info)
			hits += 1
	impacts_total += 1
	bomb_impact.emit(at, weapon, hits)
	bomb_landed.emit(shooter, hits)


func _release(i: int) -> void:
	var slot: int = _active[i]
	var last: int = _active.size() - 1
	_active[i] = _active[last]
	_active.resize(last)
	_weapon[slot] = null
	_shooter_ref[slot] = null
	_free.append(slot)
	if _multimesh != null:
		_multimesh.set_instance_transform(slot, HIDDEN)
		_multimesh.reset_instance_physics_interpolation(slot)


func _allocate() -> void:
	_origin = PackedVector2Array()
	_origin.resize(capacity)
	_vel = PackedVector2Array()
	_vel.resize(capacity)
	_height0 = PackedFloat32Array()
	_height0.resize(capacity)
	_time = PackedFloat32Array()
	_time.resize(capacity)
	_fall = PackedFloat32Array()
	_fall.resize(capacity)
	_team = PackedInt32Array()
	_team.resize(capacity)
	_steer_offset = PackedVector2Array()
	_steer_offset.resize(capacity)
	_steer_vel = PackedVector2Array()
	_steer_vel.resize(capacity)
	_steer_input = PackedFloat32Array()
	_steer_input.resize(capacity)
	_weapon.resize(capacity)
	_shooter_ref.resize(capacity)
	_active = PackedInt32Array()
	_free = PackedInt32Array()
	for slot: int in range(capacity - 1, -1, -1):
		_free.append(slot)


func _transform_of(slot: int) -> Transform3D:
	var v: Vector2 = _vel[slot]
	var t: float = _time[slot]
	var g: float = _weapon[slot].fall_gravity
	# Nose follows the trajectory: horizontal speed vs falling speed.
	var forward: Vector3 = Vector3(v.x + _steer_vel[slot].x, -g * t, v.y + _steer_vel[slot].y)
	var basis: Basis = Basis.IDENTITY
	if forward.length_squared() > 1e-6:
		var up: Vector3 = Vector3.UP if absf(forward.normalized().y) < 0.99 else Vector3.FORWARD
		basis = Basis.looking_at(forward, up) * _axis
	var p: Vector2 = position_of(slot)
	return Transform3D(basis, Vector3(p.x, height_of(slot), p.y))
