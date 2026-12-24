# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-TIMER (M3-12): stopwatch icon + mission clock and the star preview (three star icons).
## The project fonts have no ⏱ glyph, so the clock symbol is an icon; `display_text()` keeps it as text.
class_name HudTimer
extends HBoxContainer

const STAR_SIZE: Vector2 = Vector2(30, 30)

var clock: String = "--:--"
var stars: int = 0

var _label: Label
var _stars: Array[TextureRect] = []
var _full: Texture2D
var _empty: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	_full = IconSet.texture(&"icon_star_full")
	_empty = IconSet.texture(&"icon_star_empty")
	var watch: TextureRect = TextureRect.new()
	watch.texture = IconSet.texture(&"objective_survive")
	watch.custom_minimum_size = STAR_SIZE
	watch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	watch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(watch)
	_label = Label.new()
	_label.theme_type_variation = UiTheme.HUD
	add_child(_label)
	for i: int in 3:
		var star: TextureRect = TextureRect.new()
		star.custom_minimum_size = STAR_SIZE
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.modulate = UiTheme.OBJECTIVE
		add_child(star)
		_stars.append(star)
	set_state(clock, stars)


func set_state(p_clock: String, p_stars: int) -> void:
	clock = p_clock
	stars = clampi(p_stars, 0, 3)
	if _label.text != clock:
		_label.text = clock
	for i: int in _stars.size():
		_stars[i].texture = _full if i < stars else _empty


## "⏱ mm:ss   ★★☆" (tests, accessibility text).
func display_text() -> String:
	return "⏱ %s   %s" % [clock, MissionHud.stars_text(stars)]
