# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What one sees and hears of a GroundBattle (M8-69): muzzle blasts, glowing shells that fly to their target, hits and
## misses, explosions and burning wrecks. It listens to the battle and never changes it; when a shell lands the damage
## has long been done. Shells are one MultiMesh, everything else comes from the pools of `CombatFx`.
class_name BattleFx
extends MultiMeshInstance3D

const SHELLS_MAX: int = 32
const SHELL_SPEED: float = 260.0
const SHELL_SIZE: Vector3 = Vector3(0.28, 0.28, 7.0)
const SHELL_COLOR: Color = Color(1.0, 0.72, 0.3)
## Shell and blast start here, relative to the vehicle (x to the right, forward = -z).
const MUZZLE: Vector3 = Vector3(0.0, 2.2, -5.6)
const TARGET_HEIGHT: float = 1.6
const MUZZLE_SCALE: float = 1.7
const IMPACT_SCALE: float = 1.8
## A miss lands this far beside or behind its target (m).
const MISS_MIN_M: float = 7.0
const MISS_MAX_M: float = 22.0
## Beyond this distance from the listener shells still fly, but small effects and shots are left out.
const NEAR_M: float = 1100.0
const SHOT_SOUND_INTERVAL_S: float = 0.12
const SHOT_VOLUME_DB: float = -5.0
## Seconds of flight are at least this, so that a close shot is seen at all.
const MIN_FLIGHT_S: float = 0.12


class Shell:
	extends RefCounted
	var from: Vector3
	var to: Vector3
	var left_s: float
	var total_s: float
	var hits: bool


var shots: int = 0
var impacts: int = 0

var _battle: GroundBattle
var _view: GroundBattleView
var _fx: CombatFx
var _shells: Array[Shell] = []
var _clock: float = 0.0
var _last_shot_sound: float = -INF
var _fires: Array[int] = []


func _init() -> void:
	name = "BattleFx"
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = SHELL_COLOR
	var streak: BoxMesh = BoxMesh.new()
	streak.size = SHELL_SIZE
	streak.material = material
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = streak
	instances.instance_count = SHELLS_MAX
	instances.visible_instance_count = 0
	multimesh = instances
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func bind(battle: GroundBattle, view: GroundBattleView, fx: CombatFx) -> void:
	_battle = battle
	_view = view
	_fx = fx
	battle.shot_fired.connect(_on_shot_fired)
	view.vehicle_wrecked.connect(_on_vehicle_wrecked)
	view.wreck_removed.connect(_on_wreck_removed)


func _process(delta: float) -> void:
	advance(delta)


func advance(delta: float) -> void:
	_clock += delta
	var i: int = _shells.size() - 1
	while i >= 0:
		var shell: Shell = _shells[i]
		shell.left_s -= delta
		if shell.left_s <= 0.0:
			_shells.remove_at(i)
			_land(shell)
		i -= 1
	multimesh.visible_instance_count = _shells.size()
	for k: int in _shells.size():
		var shell: Shell = _shells[k]
		var way: Vector3 = shell.to - shell.from
		var at: Vector3 = shell.to - way * (shell.left_s / shell.total_s)
		multimesh.set_instance_transform(k, Transform3D(Basis.looking_at(way), at))


func shells_in_flight() -> int:
	return _shells.size()


func _on_shot_fired(slot: int, enemy: int, hits: bool) -> void:
	shots += 1
	var from: Vector3 = _battle.slot_pose(slot) * MUZZLE
	var to: Vector3 = _battle.slot_pose(enemy).origin + Vector3.UP * TARGET_HEIGHT
	if not hits:
		var turn: float = _spread(0.618034) * TAU
		var gap: float = lerpf(MISS_MIN_M, MISS_MAX_M, _spread(0.754878))
		to += Vector3(cos(turn) * gap, -TARGET_HEIGHT, sin(turn) * gap)
	if _shells.size() < SHELLS_MAX and from.distance_squared_to(to) > 1.0:
		var shell: Shell = Shell.new()
		shell.from = from
		shell.to = to
		shell.hits = hits
		shell.total_s = maxf(from.distance_to(to) / SHELL_SPEED, MIN_FLIGHT_S)
		shell.left_s = shell.total_s
		_shells.append(shell)
	if not _is_near(from):
		return
	_fx.play(FxCatalog.MUZZLE_CANNON, from, MUZZLE_SCALE)
	if _clock - _last_shot_sound >= SHOT_SOUND_INTERVAL_S:
		_last_shot_sound = _clock
		_fx.sound(SfxBank.AA_FLAK_SHOT, from, SHOT_VOLUME_DB)


func _land(shell: Shell) -> void:
	impacts += 1
	if not _is_near(shell.to):
		return
	if shell.hits:
		_fx.play(FxCatalog.HIT_METAL, shell.to, IMPACT_SCALE)
	else:
		_fx.play(FxCatalog.HIT_GROUND, shell.to, IMPACT_SCALE * 1.6)


func _on_vehicle_wrecked(at: Vector3, stays: bool) -> void:
	_fx.play(FxCatalog.EXP_GND_S, at)
	_fx.sound(SfxBank.EXP_GND_S, at)
	if stays:
		_fires.append(_fx.fires.light(at))


## Wrecks leave in the order in which they came.
func _on_wreck_removed() -> void:
	if not _fires.is_empty():
		var oldest: int = _fires[0]
		_fires.remove_at(0)
		_fx.fires.put_out(oldest)


func _is_near(at: Vector3) -> bool:
	var listener: Node3D = _fx.pool.listener
	if listener == null or not listener.is_inside_tree():
		return true
	return listener.global_position.distance_squared_to(at) <= NEAR_M * NEAR_M


## Evenly spread numbers in [0, 1) without a random stream: nothing here may touch the ones of the game.
func _spread(ratio: float) -> float:
	return fmod(shots * ratio, 1.0)
