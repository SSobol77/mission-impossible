# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Framed button with a pictogram at its left end and an optional one at its right end (M8-17). A `Button` icon
## would move the text and has only one place; the content margins of the theme variation keep the text clear.
class_name DialogButton
extends Button

## Distance of the pictogram centres from the ends of the button, in units.
const ICON_X: float = 49.0

var left_icon: Texture2D
var right_icon: Texture2D
var left_x: float = ICON_X
var right_x: float = ICON_X
## Units per picture pixel of the pictograms.
var icon_scale: float = UiDialogTheme.SCALE


## `left` and `right` are names of pictograms (`ui_neu_icon_*.png`) or "".
static func make(
	key: String, on_pressed: Callable, sound: StringName, variation: StringName, left: String = "", right: String = ""
) -> DialogButton:
	var out: DialogButton = DialogButton.new()
	out.text = key
	out.theme_type_variation = variation
	out.custom_minimum_size = Vector2(0, UiKit.TOUCH_TARGET)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.focus_mode = Control.FOCUS_ALL
	out.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if left != "":
		out.left_icon = UiScreenTheme.picture("icon_" + left)
	if right != "":
		out.right_icon = UiScreenTheme.picture("icon_" + right)
	out.pressed.connect(UiSounds.play.bind(sound))
	out.pressed.connect(on_pressed)
	return out


func _draw() -> void:
	var tint: Color = Color(0.75, 0.75, 0.75, 1.0) if get_draw_mode() == DRAW_PRESSED else Color.WHITE
	if left_icon != null:
		var extent: Vector2 = left_icon.get_size() * icon_scale
		draw_texture_rect(left_icon, Rect2(Vector2(left_x, size.y * 0.5) - extent * 0.5, extent), false, tint)
	if right_icon != null:
		var extent: Vector2 = right_icon.get_size() * icon_scale
		var center: Vector2 = Vector2(size.x - right_x, size.y * 0.5)
		draw_texture_rect(right_icon, Rect2(center - extent * 0.5, extent), false, tint)
