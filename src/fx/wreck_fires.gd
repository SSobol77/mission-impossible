# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Fires on knocked-out vehicles and buildings (M8-69): flames that burn down to a smoulder and a column of black smoke
## that marks the place for the rest of the mission. All fires of a map are one MultiMesh with one shader: one draw
## call, no particles, nothing created in combat. The oldest fire goes out when every slot is taken.
class_name WreckFires
extends MultiMeshInstance3D

const SHADER: Shader = preload("res://src/fx/wreck_smoke.gdshader")
const NOISE: Texture2D = preload("res://assets/ui/screens/ui_neu_menu_fire_noise.png")
const CAPACITY: int = 40
const SEGMENTS: int = 8
## Seconds from the first flames to the smoulder, and what is left then.
const BURN_S: float = 100.0
const SMOKE_FRESH: float = 1.0
const SMOKE_LEFT: float = 0.75
const FLAMES_FRESH: float = 0.2
const FLAMES_LEFT: float = 0.08
## Fires change slowly: their state is written this often (s).
const REFRESH_S: float = 0.5
const NONE: int = -1

var _material: ShaderMaterial = ShaderMaterial.new()
var _born: PackedFloat32Array = PackedFloat32Array()
var _lit: PackedByteArray = PackedByteArray()
var _next: int = 0
var _clock: float = 0.0
var _since_refresh: float = 0.0


func _init() -> void:
	name = "WreckFires"
	var strip: PlaneMesh = PlaneMesh.new()
	strip.size = Vector2.ONE
	strip.subdivide_depth = SEGMENTS
	_material.shader = SHADER
	_material.set_shader_parameter(&"noise", NOISE)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	# The strips are built by the shader far away from the instance origins.
	custom_aabb = AABB(Vector3(-2.0e4, -1.0e3, -2.0e4), Vector3(4.0e4, 4.0e3, 4.0e4))
	var instances: MultiMesh = MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = strip
	instances.instance_count = CAPACITY
	instances.visible_instance_count = 0
	multimesh = instances
	_born.resize(CAPACITY)
	_lit.resize(CAPACITY)


## Lights a fire at `at` (world position on the ground); `size` 1 suits a tank. Returns its slot for `put_out`.
func light(at: Vector3, size: float = 1.0) -> int:
	var slot: int = _next
	for i: int in CAPACITY:
		var candidate: int = (_next + i) % CAPACITY
		if _lit[candidate] == 0:
			slot = candidate
			break
	_next = (slot + 1) % CAPACITY
	_lit[slot] = 1
	_born[slot] = _clock
	multimesh.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	_write(slot)
	multimesh.visible_instance_count = maxi(multimesh.visible_instance_count, slot + 1)
	return slot


## Takes a fire away, e.g. when its unit goes back to a pool.
func put_out(slot: int) -> void:
	if slot < 0 or slot >= CAPACITY or _lit[slot] == 0:
		return
	_lit[slot] = 0
	multimesh.set_instance_transform(slot, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.DOWN * 900.0))


func advance(delta: float) -> void:
	_clock += delta
	_since_refresh += delta
	if _since_refresh < REFRESH_S:
		return
	_since_refresh = 0.0
	for slot: int in multimesh.visible_instance_count:
		if _lit[slot] == 1 and _clock - _born[slot] <= BURN_S + REFRESH_S * 2.0:
			_write(slot)


func set_steady(steady: bool) -> void:
	_material.set_shader_parameter(&"flicker", 0.0 if steady else 1.0)


## Fires that are burning or smouldering.
func burning() -> int:
	return _lit.count(1)


## (thickness of the smoke, height of the flames as a share of the column) after `age` seconds.
static func state_at(age: float) -> Vector2:
	var spent: float = clampf(age / BURN_S, 0.0, 1.0)
	return Vector2(lerpf(SMOKE_FRESH, SMOKE_LEFT, spent), lerpf(FLAMES_FRESH, FLAMES_LEFT, sqrt(spent)))


func _write(slot: int) -> void:
	var state: Vector2 = state_at(_clock - _born[slot])
	multimesh.set_instance_custom_data(slot, Color(state.x, state.y, fmod(slot * 0.381966, 1.0), 0.0))
