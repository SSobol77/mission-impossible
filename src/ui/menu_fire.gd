# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Fire and rising sparks over the background picture of the menus (M8-46), drawn by one shader.
## Fewer sheets of sparks on low graphics quality; steady light with "reduce flashes".
class_name MenuFire
extends ColorRect

const SHADER: Shader = preload("res://src/ui/menu_fire.gdshader")
const NOISE: Texture2D = preload("res://assets/ui/screens/ui_neu_menu_fire_noise.png")
## Sheets of sparks per quality tier (LOW, MEDIUM, HIGH).
const SHEETS: PackedInt32Array = [3, 4, 5]

var _fire: ShaderMaterial = ShaderMaterial.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_fire.shader = SHADER
	_fire.set_shader_parameter(&"noise", NOISE)
	material = _fire


func _ready() -> void:
	resized.connect(_fit)
	Quality.tier_changed.connect(func(_tier: QualityProfile.Tier) -> void: _apply())
	Settings.settings_changed.connect(_on_setting)
	_fit()
	_apply()


func _fit() -> void:
	_fire.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))


func _on_setting(section: StringName, _key: StringName, _value: Variant) -> void:
	if section == &"accessibility":
		_apply()


func _apply() -> void:
	_fire.set_shader_parameter(&"sheets", SHEETS[Quality.current_tier()])
	var steady: bool = Settings.get_value(&"accessibility", &"reduce_flashes")
	_fire.set_shader_parameter(&"flicker", 0.0 if steady else 1.0)
