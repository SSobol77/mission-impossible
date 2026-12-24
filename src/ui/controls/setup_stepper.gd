# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Square metal button with an arrow and cyan brackets towards the value beside it (M8-20).
class_name SetupStepper
extends Button

## The picture without its rim is 114 x 112 pixels; the rim holds the light of the brackets.
const RIM: float = 10.0
const EXTENT: Vector2 = Vector2(84, 83)

var _picture: Texture2D = UiScreenTheme.picture("setup_step")
var _forward: bool


func _init(forward: bool, on_pressed: Callable) -> void:
	_forward = forward
	theme_type_variation = UiReportTheme.STEPPER
	custom_minimum_size = EXTENT
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_ALL
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pressed.connect(UiSounds.play.bind(UiSounds.TAP))
	pressed.connect(on_pressed)


func _draw() -> void:
	var tint: Color = Color.WHITE
	match get_draw_mode():
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			tint = UiScreenTheme.BUTTON_TINTS[&"pressed"]
		DRAW_HOVER:
			tint = UiScreenTheme.BUTTON_TINTS[&"hover"]
		DRAW_DISABLED:
			tint = UiScreenTheme.BUTTON_TINTS[&"disabled"]
	var scaling: float = size.x / (_picture.get_width() - 2.0 * RIM)
	var area: Rect2 = Rect2(Vector2.ZERO, size).grow(RIM * scaling)
	# A negative width mirrors the picture.
	if _forward:
		area.size.x = -area.size.x
	draw_texture_rect(_picture, area, false, tint)
