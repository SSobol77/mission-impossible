# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Smoke and fire behind a damaged aircraft, drawn by one shader (M8-66). The particles of `DamageFx` stay in the
## air where the aircraft was; this strip belongs to the aircraft and stays closed at any speed. One draw call.
class_name DamagePlume
extends MeshInstance3D

const SHADER: Shader = preload("res://src/fx/damage_plume.gdshader")
const NOISE: Texture2D = preload("res://assets/ui/screens/ui_neu_menu_fire_noise.png")
## Metres of the plume with the first smoke and just before the end.
const SHORT_M: float = 16.0
const LONG_M: float = 46.0
## Opacity of the first haze and of the thickest smoke.
const THIN: float = 0.3
const THICK: float = 0.95
## Metres of flames at the first fire and just before the end.
const FIRST_FLAMES_M: float = 5.0
const LAST_FLAMES_M: float = 15.0
const SEGMENTS: int = 10

static var _strip: PlaneMesh

var _material: ShaderMaterial = ShaderMaterial.new()


func _init() -> void:
	name = "Plume"
	if _strip == null:
		_strip = PlaneMesh.new()
		_strip.size = Vector2.ONE
		_strip.subdivide_depth = SEGMENTS
	mesh = _strip
	_material.shader = SHADER
	_material.set_shader_parameter(&"noise", NOISE)
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-4.0, -4.0, 0.0), Vector3(8.0, 8.0, LONG_M))
	visible = false


## Shows the damage of an aircraft with this share of its hit points; nothing above `DamageFx.HAZE_RATIO`.
func show_damage(ratio: float, steady: bool) -> void:
	visible = ratio < DamageFx.HAZE_RATIO
	if not visible:
		return
	var reach: float = length_at(ratio)
	_material.set_shader_parameter(&"plume_length", reach)
	_material.set_shader_parameter(&"density", density_at(ratio))
	_material.set_shader_parameter(&"flames", flames_at(ratio) / reach)
	_material.set_shader_parameter(&"flicker", 0.0 if steady else 1.0)


static func density_at(ratio: float) -> float:
	return clampf(remap(ratio, DamageFx.HAZE_RATIO, DamageFx.FIRE_RATIO, THIN, THICK), 0.0, THICK)


static func length_at(ratio: float) -> float:
	return clampf(remap(ratio, DamageFx.HAZE_RATIO, DamageFx.BLAZE_RATIO, SHORT_M, LONG_M), SHORT_M, LONG_M)


## Metres of flames; none before `DamageFx.FIRE_RATIO`.
static func flames_at(ratio: float) -> float:
	if ratio >= DamageFx.FIRE_RATIO:
		return 0.0
	return clampf(remap(ratio, DamageFx.FIRE_RATIO, 0.0, FIRST_FLAMES_M, LAST_FLAMES_M), FIRST_FLAMES_M, LAST_FLAMES_M)
