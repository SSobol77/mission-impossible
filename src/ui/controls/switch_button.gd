# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Framed row with a glowing switch at its right end (M8-17). `CheckButton` draws its icons at one texture
## pixel per unit, which blurs on phones: the theme only keeps their place and this control draws the picture.
class_name SwitchButton
extends CheckButton

## Capsule of the picture in units; the light around it reaches beyond.
const SWITCH: Vector2 = Vector2(74, 34)

var _on: Texture2D = UiScreenTheme.picture("switch_on")
var _off: Texture2D = UiScreenTheme.picture("switch_off")


static func make(key: String, variation: StringName) -> SwitchButton:
	var out: SwitchButton = SwitchButton.new()
	out.text = key
	out.theme_type_variation = variation
	out.focus_mode = Control.FOCUS_ALL
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.custom_minimum_size = Vector2(0, UiKit.TOUCH_TARGET)
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return out


## Middle of the switch inside the row.
func switch_center() -> Vector2:
	return Vector2(size.x - get_theme_stylebox(&"normal").content_margin_right - SWITCH.x * 0.5, size.y * 0.5)


func _draw() -> void:
	var picture: Texture2D = _on if button_pressed else _off
	var extent: Vector2 = picture.get_size() * UiDialogTheme.SCALE
	draw_texture_rect(picture, Rect2(switch_center() - extent * 0.5, extent), false)
