# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pre-allocated pool of guided missiles (docs/04-aircraft-units.md §4).
##
## Guidance: proportional navigation on the ground plane at constant speed. Each tick the
## commanded turn rate is `navigation_constant` × line-of-sight rate, clamped to `max_turn_rate`.
## Height follows the target's band (missiles may engage ±`band_reach` bands); the hit test uses
## band rules plus a swept circle in the target's moving frame (same as ProjectilePool).
## A missile only ever damages the target it guides on; after a flare decoy or target loss it
## flies on unguided until the motor burns out (`fuel_time`).
## Flares: `deploy_flares` decoys every missile guiding on the target with probability
## 1 - `decoy_resistance`, rolled per missile on a seeded stream.
## No nodes are created after `_ready`; one MultiMeshInstance3D draws all missiles and one
## pre-allocated `TrailAdapter` per slot draws its smoke trail (FX-MSL-TRAIL).
class_name MissilePool
extends Node3D

signal missile_hit(target: CombatTarget, applied: float, weapon: WeaponDef, at: Vector2)
signal missile_expired(at: Vector2)
signal missile_decoyed(at: Vector2)
## A missile flew into a hillside (M8-32).
signal ground_struck(at: Vector2)

const PHYSICS_PRIORITY: int = 100
## Vertical speed used to follow a target into an adjacent band (presentation and band switch).
const CLIMB_RATE: float = 90.0
## Above the height bands (M8-101) a missile has to be where its target is, climbs with this share of its speed, and
## flies faster in the thin air. The bands and their rules end far below.
const BANDS_END_M: float = 600.0
const STEEPEST: float = 0.7
const BODY_LENGTH: float = 3.2
const BODY_WIDTH: float = 0.35
const HIDDEN: Transform3D = Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
const TRAIL_SECONDS: float = 2.5
const TRAIL_WIDTH_HEAD: float = 0.6
const TRAIL_WIDTH_TAIL: float = 2.5

@export_range(1, 512) var capacity: int = 32
@export var band_heights: AltitudeBandsDef
## Smoke trails per missile (off in pure-logic tests and probes that do not render).
@export var trails_enabled: bool = true
## Trails drawn at once (each one draw call; QualityProfile.max_missile_trails, set by CombatFx).
## A missile launched while the cap is full flies without a trail. 0 = unlimited.
@export_range(0, 512) var max_trails: int = 0

## Hills of the map (M8-32); null = missiles never meet the ground.
var relief: TerrainFloorDef
var dropped_count: int = 0

var _pos: PackedVector2Array
var _dir: PackedVector2Array
var _height: PackedFloat32Array
var _life: PackedFloat32Array
var _band: PackedInt32Array
var _team: PackedInt32Array
var _prev_los: PackedFloat32Array
var _has_prev_los: PackedByteArray
var _weapon: Array[WeaponDef] = []
var _target: Array[CombatTarget] = []
var _shooter_ref: Array[WeakRef] = []
var _free: PackedInt32Array
var _active: PackedInt32Array
var _multimesh: MultiMesh
var _trails: Array[TrailAdapter] = []
## Per slot: presentation time until which its trail is drawn (INF while emitting, -1 = none).
var _trail_until: PackedFloat64Array = PackedFloat64Array()
var _trail_clock: float = 0.0


func _init() -> void:
	process_physics_priority = PHYSICS_PRIORITY


func _ready() -> void:
	if _pos.is_empty():
		_allocate()
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "Missiles"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	# WP-BLU-MSL-IR (M4-12) for every missile in flight: one mesh keeps the pool at one draw call.
	var mesh: Mesh = WeaponModels.mesh_at(WeaponModels.IR_MISSILE_BLUE)
	if mesh == null:
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(BODY_WIDTH, BODY_WIDTH, BODY_LENGTH)
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = Color(0.92, 0.92, 0.88)
		box.material = material
		mesh = box
	_multimesh.mesh = mesh
	_multimesh.instance_count = capacity
	for slot: int in capacity:
		_multimesh.set_instance_transform(slot, HIDDEN)
	mmi.multimesh = _multimesh
	add_child(mmi)
	if trails_enabled:
		for slot: int in capacity:
			var trail: TrailAdapter = TrailAdapter.new()
			trail.name = "Trail%d" % slot
			trail.top_level = true
			trail.configure(
				TRAIL_WIDTH_HEAD, TRAIL_WIDTH_TAIL, TRAIL_SECONDS, Color(1, 1, 1, 0.9), Color(0.55, 0.55, 0.55, 0.0)
			)
			add_child(trail)
			_trails.append(trail)
		_trail_until.resize(capacity)
		_trail_until.fill(-1.0)


func _physics_process(delta: float) -> void:
	step(delta)
	_trail_clock += delta
	_expire_trails()
	if _multimesh != null:
		for i: int in _active.size():
			var slot: int = _active[i]
			var xform: Transform3D = _transform_of(slot)
			_multimesh.set_instance_transform(slot, xform)
			if not _trails.is_empty():
				_trails[slot].global_position = xform.origin


## Clears and hides trails whose fade-out has ended (a hidden trail costs no draw call).
func _expire_trails() -> void:
	for slot: int in _trail_until.size():
		var until: float = _trail_until[slot]
		if until >= 0.0 and until <= _trail_clock:
			_trail_until[slot] = -1.0
			_trails[slot].clear()


## Trails emitting or still fading out (each one draw call).
func trails_drawn() -> int:
	var count: int = 0
	for until: float in _trail_until:
		if until > _trail_clock:
			count += 1
	return count


## The smoke trail of `slot` (null when trails are disabled).
func trail_of(slot: int) -> TrailAdapter:
	return _trails[slot] if slot < _trails.size() else null


func active_count() -> int:
	return _active.size()


func position_of(slot: int) -> Vector2:
	return _pos[slot]


func target_of(slot: int) -> CombatTarget:
	return _target[slot]


## Launches a missile from `muzzle` guiding on `target`. Returns the slot or -1 when full.
func fire(weapon: WeaponDef, muzzle: MuzzleState, target: CombatTarget) -> int:
	assert(weapon.kind == WeaponDef.Kind.MISSILE, "MissilePool.fire needs a missile WeaponDef")
	if _pos.is_empty():
		_allocate()
	if _free.is_empty():
		dropped_count += 1
		return -1
	var slot: int = _free[_free.size() - 1]
	_free.resize(_free.size() - 1)
	_pos[slot] = muzzle.origin
	_dir[slot] = muzzle.forward.normalized()
	_height[slot] = _height_of(muzzle.band) if is_nan(muzzle.height) else muzzle.height
	_life[slot] = weapon.lifetime()
	_band[slot] = muzzle.band
	_team[slot] = muzzle.team
	_has_prev_los[slot] = 0
	_weapon[slot] = weapon
	_target[slot] = target
	_shooter_ref[slot] = weakref(muzzle.shooter) if muzzle.shooter != null else null
	if target != null:
		target.change_threat(0, 1)
	_active.append(slot)
	if _multimesh != null:
		_multimesh.set_instance_transform(slot, _transform_of(slot))
		_multimesh.reset_instance_physics_interpolation(slot)
	if not _trails.is_empty():
		var trail: TrailAdapter = _trails[slot]
		trail.clear()
		_trail_until[slot] = -1.0
		trail.global_position = _transform_of(slot).origin
		if max_trails <= 0 or trails_drawn() < max_trails:
			trail.start()
			_trail_until[slot] = INF
	return slot


## Flares released by the unit owning `target`. Returns the number of missiles decoyed.
func deploy_flares(target: CombatTarget, rng: RandomNumberGenerator) -> int:
	var decoyed: int = 0
	for i: int in _active.size():
		var slot: int = _active[i]
		if _target[slot] != target:
			continue
		if roll_decoy(_weapon[slot], rng):
			_drop_target(slot)
			decoyed += 1
			missile_decoyed.emit(_pos[slot])
	return decoyed


## Up to `count` missiles guiding on `target` lose it (the host of a network duel rolled the flares).
func drop_missiles_on(target: CombatTarget, count: int) -> void:
	var left: int = count
	for i: int in _active.size():
		var slot: int = _active[i]
		if left > 0 and _target[slot] == target:
			_drop_target(slot)
			left -= 1
			missile_decoyed.emit(_pos[slot])


## Decoy drone launched by the unit owning `from` (M4-11): each missile guiding on `from` switches
## to `decoy` with probability `chance` (one seeded roll per missile). Returns the number lured.
func lure_missiles(from: CombatTarget, decoy: CombatTarget, chance: float, rng: RandomNumberGenerator) -> int:
	var lured: int = 0
	for i: int in _active.size():
		var slot: int = _active[i]
		if _target[slot] != from or not roll_lure(chance, rng):
			continue
		_drop_target(slot)
		_target[slot] = decoy
		_has_prev_los[slot] = 0
		decoy.change_threat(0, 1)
		lured += 1
		missile_decoyed.emit(_pos[slot])
	return lured


## One seeded decoy-drone roll: true when the missile follows the decoy (probability `chance`).
static func roll_lure(chance: float, rng: RandomNumberGenerator) -> bool:
	return rng.randf() < chance


## One seeded flare roll: true when the missile is decoyed (probability 1 - decoy_resistance).
static func roll_decoy(weapon: WeaponDef, rng: RandomNumberGenerator) -> bool:
	return rng.randf() >= weapon.decoy_resistance


func step(delta: float) -> void:
	var i: int = 0
	while i < _active.size():
		var slot: int = _active[i]
		var weapon: WeaponDef = _weapon[slot]
		var target: CombatTarget = _target[slot]
		if target != null and not target.is_alive():
			_drop_target(slot)
			target = null
		if target != null:
			_guide(slot, target, weapon, delta)
		var p0: Vector2 = _pos[slot]
		var p1: Vector2 = p0 + _dir[slot] * speed_at(weapon, _height[slot]) * delta
		if target != null and _can_hit(slot, target, weapon):
			var radius: float = target.radius + weapon.projectile_radius
			var s: float = ProjectilePool.swept_circle_hit(
				p0 - target.previous_ground_pos, p1 - target.ground_pos, radius
			)
			if s != INF:
				_resolve_hit(slot, target, p0.lerp(p1, s))
				_release(i)
				continue
		if relief != null and relief.applies_at(p1.x, p1.y) and _height[slot] <= relief.height_at(p1.x, p1.y):
			ground_struck.emit(p1)
			_release(i)
			continue
		_pos[slot] = p1
		_life[slot] -= delta
		if _life[slot] <= 0.0:
			missile_expired.emit(p1)
			_release(i)
			continue
		i += 1


## Speed of a missile at `height`, m/s: with the same push it is as fast as the thin air lets it be.
static func speed_at(weapon: WeaponDef, height: float) -> float:
	return weapon.projectile_speed if height <= BANDS_END_M else weapon.projectile_speed * HighAir.haste(height)


func _can_hit(slot: int, target: CombatTarget, weapon: WeaponDef) -> bool:
	if not weapon.can_hit_band(_band[slot] as AltitudeBand.Band, target.band):
		return false
	if is_nan(target.height) or maxf(_height[slot], target.height) <= BANDS_END_M:
		return true
	return absf(target.height - _height[slot]) <= target.radius + weapon.projectile_radius


func _guide(slot: int, target: CombatTarget, weapon: WeaponDef, delta: float) -> void:
	var los: Vector2 = target.ground_pos - _pos[slot]
	if los == Vector2.ZERO:
		return
	var los_angle: float = los.angle()
	var turn: float = 0.0
	if _has_prev_los[slot] != 0:
		var los_rate: float = wrapf(los_angle - _prev_los[slot], -PI, PI) / delta
		var limit: float = deg_to_rad(weapon.max_turn_rate)
		turn = clampf(weapon.navigation_constant * los_rate, -limit, limit) * delta
	_prev_los[slot] = los_angle
	_has_prev_los[slot] = 1
	_dir[slot] = _dir[slot].rotated(turn)
	# Follow the target's band within reach (one band per CLIMB_RATE-limited transition).
	var want: float = _height_of(target.band) if is_nan(target.height) else target.height
	var climb: float = CLIMB_RATE
	if maxf(_height[slot], want) > BANDS_END_M:
		climb = speed_at(weapon, _height[slot]) * STEEPEST
	_height[slot] = move_toward(_height[slot], want, climb * delta)
	if target.band != _band[slot] and weapon.can_hit_band(_band[slot] as AltitudeBand.Band, target.band):
		if absf(_height[slot] - want) <= target.radius:
			_band[slot] = target.band


func _resolve_hit(slot: int, target: CombatTarget, at: Vector2) -> void:
	var weapon: WeaponDef = _weapon[slot]
	var shooter: Node = null
	var ref: WeakRef = _shooter_ref[slot]
	if ref != null:
		var obj: Object = ref.get_ref()
		if obj != null and is_instance_valid(obj):
			shooter = obj as Node
	var info: DamageInfo = DamageInfo.new(
		weapon.damage, weapon.damage_type as DamageInfo.Type, _team[slot] as Team.Faction, shooter
	)
	var applied: float = target.health.apply_damage(info)
	missile_hit.emit(target, applied, weapon, at)


func _drop_target(slot: int) -> void:
	var target: CombatTarget = _target[slot]
	if target != null:
		target.change_threat(0, -1)
	_target[slot] = null


func _release(i: int) -> void:
	var slot: int = _active[i]
	_drop_target(slot)
	var last: int = _active.size() - 1
	_active[i] = _active[last]
	_active.resize(last)
	_weapon[slot] = null
	_shooter_ref[slot] = null
	_free.append(slot)
	if _multimesh != null:
		_multimesh.set_instance_transform(slot, HIDDEN)
		_multimesh.reset_instance_physics_interpolation(slot)
	if not _trails.is_empty():
		_trails[slot].stop()
		if _trail_until[slot] == INF:
			_trail_until[slot] = _trail_clock + TRAIL_SECONDS


func _allocate() -> void:
	_pos = PackedVector2Array()
	_pos.resize(capacity)
	_dir = PackedVector2Array()
	_dir.resize(capacity)
	_height = PackedFloat32Array()
	_height.resize(capacity)
	_life = PackedFloat32Array()
	_life.resize(capacity)
	_band = PackedInt32Array()
	_band.resize(capacity)
	_team = PackedInt32Array()
	_team.resize(capacity)
	_prev_los = PackedFloat32Array()
	_prev_los.resize(capacity)
	_has_prev_los = PackedByteArray()
	_has_prev_los.resize(capacity)
	_weapon.resize(capacity)
	_target.resize(capacity)
	_shooter_ref.resize(capacity)
	_active = PackedInt32Array()
	_free = PackedInt32Array()
	for slot: int in range(capacity - 1, -1, -1):
		_free.append(slot)


func _height_of(band: int) -> float:
	return band_heights.height_of(band as AltitudeBand.Band) if band_heights != null else 0.0


func _transform_of(slot: int) -> Transform3D:
	var d: Vector2 = _dir[slot]
	var forward: Vector3 = Vector3(d.x, 0.0, d.y)
	var basis: Basis = Basis.looking_at(forward, Vector3.UP) if forward != Vector3.ZERO else Basis.IDENTITY
	return Transform3D(basis, Vector3(_pos[slot].x, _height[slot], _pos[slot].y))
