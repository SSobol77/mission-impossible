# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Slider with a scale of ticks above and below its groove and a glowing knob (M8-17). The groove and the light
## come from the theme variation; ticks and knob are drawn here at the resolution of the screen.
class_name TickSlider
extends HSlider

const TICK: Color = Color(0.45, 0.58, 0.66, 0.8)
## Distance of the ticks from the middle of the groove, and their lengths.
const TICK_GAP: float = 13.0
const TICK_LENGTH: float = 8.0
const MAJOR_LENGTH: float = 14.0
const KNOB: float = 26.0

## Number of ticks between the ends of the groove; every `major_every`-th one is longer.
var ticks: int = 12
var major_every: int = 6

var _knob: Texture2D = UiScreenTheme.picture("slider_knob")


func _init() -> void:
	theme_type_variation = UiDialogTheme.SLIDER
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(160, UiKit.TOUCH_TARGET)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Middle of the knob; the engine keeps half of the grabber icon free at both ends.
func knob_center() -> Vector2:
	var margin: float = get_theme_icon(&"grabber").get_width() * 0.5
	return Vector2(margin + (size.x - 2.0 * margin) * get_as_ratio(), size.y * 0.5)


func _draw() -> void:
	var middle: float = size.y * 0.5
	for i: int in ticks:
		var x: float = roundf(size.x * (float(i) + 1.0) / float(ticks + 1))
		var length: float = MAJOR_LENGTH if i % major_every == major_every - 1 else TICK_LENGTH
		draw_line(Vector2(x, middle - TICK_GAP - length), Vector2(x, middle - TICK_GAP), TICK, 2.0)
		draw_line(Vector2(x, middle + TICK_GAP), Vector2(x, middle + TICK_GAP + length), TICK, 2.0)
	var center: Vector2 = knob_center()
	for ring: int in 4:
		draw_circle(center, KNOB * 0.5 + 2.0 * float(ring + 1), Color(UiDialogTheme.CYAN, 0.1), true, -1.0, true)
	draw_texture_rect(_knob, Rect2(center - Vector2.ONE * KNOB * 0.5, Vector2.ONE * KNOB), false)
