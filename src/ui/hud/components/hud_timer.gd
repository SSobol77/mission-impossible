# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-TIMER (M3-12): stopwatch icon + mission clock and the star preview (three star icons).
## They stand on a strip of dark glass that ends at the edge of the screen (`bleed`, set by the HUD layout) and
## fades out towards the middle. A star that is won or lost pops (M8-19).
## The project fonts have no ⏱ glyph, so the clock symbol is an icon; `display_text()` keeps it as text.
class_name HudTimer
extends HBoxContainer

const STAR_SIZE: Vector2 = Vector2(34, 34)
const WATCH_SIZE: Vector2 = Vector2(30, 32)
## The strip reaches this far beyond the watch, and above and below the row.
const FADE: float = 90.0
const PAD: float = 1.0
## On a glass panel (M8-21): size of the watch and the stars, room around the row.
const GLASS_ICON: Vector2 = Vector2(27, 27)
const GLASS_PAD: Vector2 = Vector2(20.0, 11.0)
const POP_S: float = 0.4

var clock: String = "--:--"
var stars: int = 0
## Distance from the right end of the row to the edge of the screen, viewport units.
var bleed: float = 0.0:
	set(value):
		bleed = value
		queue_redraw()
## On a glass panel in the corner of the screen, `bleed_top` units below its edge, instead of the strip.
var glass: bool = false:
	set(value):
		glass = value
		_dress()
var bleed_top: float = 0.0:
	set(value):
		bleed_top = value
		queue_redraw()
## False: only the clock (training flights have no stars).
var with_stars: bool = true:
	set(value):
		with_stars = value
		for star: TextureRect in _stars:
			star.visible = value

var _watch: TextureRect

var _label: Label
var _stars: Array[TextureRect] = []
var _full: Texture2D
var _empty: Texture2D
var _strip: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	_full = UiFlightTheme.picture("star")
	_empty = UiFlightTheme.picture("star_empty")
	_strip = UiFlightTheme.picture("strip")
	theme_type_variation = UiTheme.MENU_ROW
	var watch: TextureRect = TextureRect.new()
	watch.texture = UiFlightTheme.picture("watch")
	watch.custom_minimum_size = WATCH_SIZE
	watch.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	watch.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(watch)
	_watch = watch
	_label = Label.new()
	_label.theme_type_variation = UiFlightTheme.CLOCK
	add_child(_label)
	for i: int in 3:
		var star: TextureRect = TextureRect.new()
		star.custom_minimum_size = STAR_SIZE
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.pivot_offset = STAR_SIZE * 0.5
		add_child(star)
		_stars.append(star)
	set_state(clock, stars)
	_dress()


func _dress() -> void:
	if _label == null:
		return
	_label.theme_type_variation = UiFlightTheme.PILOT_CLOCK if glass else UiFlightTheme.CLOCK
	_watch.custom_minimum_size = GLASS_ICON if glass else WATCH_SIZE
	for star: TextureRect in _stars:
		star.custom_minimum_size = GLASS_ICON if glass else STAR_SIZE
		star.pivot_offset = star.custom_minimum_size * 0.5
		star.visible = with_stars
	queue_redraw()


## Panel around the clock on glass, own coordinates; it ends at the edges of the screen.
func panel_rect() -> Rect2:
	var left: float = _row_left() - GLASS_PAD.x
	return Rect2(left, -bleed_top, size.x + bleed - left, size.y + bleed_top + GLASS_PAD.y)


func set_state(p_clock: String, p_stars: int) -> void:
	var before: int = stars
	clock = p_clock
	stars = clampi(p_stars, 0, 3)
	if _label.text != clock:
		_label.text = clock
	for i: int in _stars.size():
		_stars[i].texture = _full if i < stars else _empty
		if (i < stars) != (i < before):
			_pop(_stars[i])


## "⏱ mm:ss   ★★☆" (tests, accessibility text).
func display_text() -> String:
	return "⏱ %s   %s" % [clock, MissionHud.stars_text(stars)]


func _pop(star: TextureRect) -> void:
	if not is_inside_tree():
		return
	var tween: Tween = star.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_property(star, ^"scale", Vector2.ONE, POP_S).from(Vector2.ONE * 1.7)


## Clock and stars with the strip, canvas coordinates.
func text_rect() -> Rect2:
	if glass:
		var panel: Rect2 = panel_rect()
		return Rect2(global_position + panel.position, panel.size)
	return get_global_rect().merge(get_global_transform() * Rect2(_row_left(), 0.0, 1.0, size.y))


func _row_left() -> float:
	return size.x - get_combined_minimum_size().x


func _draw() -> void:
	if glass:
		draw_style_box(get_theme_stylebox(&"panel", UiFlightTheme.GLASS_TOP_RIGHT), panel_rect())
		return
	var left: float = maxf(_row_left() - FADE, 0.0)
	# The picture fades to the right; here it is turned around.
	draw_set_transform(Vector2(size.x + bleed, 0.0), 0.0, Vector2(-1.0, 1.0))
	var strip: Rect2 = Rect2(0.0, -PAD, size.x + bleed - left, size.y + PAD * 2.0)
	var source: Rect2 = Rect2(Vector2(12.0, 0.0), _strip.get_size() - Vector2(12.0, 0.0))
	draw_texture_rect_region(_strip, strip, source)
