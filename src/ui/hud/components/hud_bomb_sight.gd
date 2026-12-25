# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD bomb sight (M4-02, bomber special "Bomb sight"): the predicted ground impact point of a
## bomb released now (Aircraft.bomb_impact_preview, exact ballistic formula) drawn as a reticle
## with the blast radius. Outside the release bands (HIGH) the reticle turns grey and the caption
## "Bombs: LOW/MID only" shows; a refused release flashes it in the danger colour with
## SFX-UI-ERROR (`flash_band_warning`). Presentation only; redrawn every frame.
class_name HudBombSight
extends Control

const FLASH_S: float = 1.5
const MIN_RING: float = 14.0
const TICK: float = 10.0

var aircraft: Aircraft
var camera: Camera3D
## State of the last draw (tests): impact point on screen, whether it is on screen, release allowed.
var screen_point: Vector2 = Vector2.ZERO
var on_screen: bool = false
var release_allowed: bool = true
var flash_left: float = 0.0

var _caption: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption = Label.new()
	_caption.theme_type_variation = UiTheme.HUD
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.text = tr(&"HUD_BOMBS_BAND")
	_caption.visible = false
	add_child(_caption)


func bind(p_aircraft: Aircraft, p_camera: Camera3D) -> void:
	aircraft = p_aircraft
	camera = p_camera
	aircraft.bomb_rejected.connect(_on_bomb_rejected)


## Visible text (tests): the band caption when shown, else "".
func caption_text() -> String:
	return _caption.text if _caption.visible else ""


func flash_band_warning() -> void:
	flash_left = FLASH_S
	UiSounds.play(UiSounds.ERROR)


func advance(delta: float) -> void:
	flash_left = maxf(flash_left - delta, 0.0)
	_update_state()
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _on_bomb_rejected(reason: StringName) -> void:
	if reason == BombBay.REASON_BAND:
		flash_band_warning()


func _active() -> bool:
	return aircraft != null and camera != null and aircraft.bomb_bay != null and not aircraft.is_destroyed()


func _update_state() -> void:
	on_screen = false
	if not _active():
		_caption.visible = false
		return
	release_allowed = aircraft.bomb_bay.can_release(aircraft.flight.effective_band())
	var impact: Vector2 = aircraft.bomb_impact_preview()
	var world: Vector3 = Vector3(impact.x, _ground_at(impact), impact.y)
	if not camera.is_position_behind(world):
		screen_point = camera.unproject_position(world)
		on_screen = get_viewport_rect().has_point(screen_point)
	_caption.visible = not release_allowed or flash_left > 0.0
	if _caption.visible:
		var anchor: Vector2 = screen_point if on_screen else get_viewport_rect().size * 0.5
		_caption.position = anchor + Vector2(-_caption.size.x * 0.5, 48.0)
		var warn: bool = flash_left > 0.0 and fmod(flash_left, 0.3) > 0.15
		_caption.modulate = UiTheme.DANGER if warn else UiTheme.TEXT_DIM


func _ground_at(point: Vector2) -> float:
	var hills: TerrainFloorDef = aircraft.relief()
	return hills.height_at(point.x, point.y) if hills != null else 0.0


func _draw() -> void:
	if not _active() or not on_screen:
		return
	var impact: Vector2 = aircraft.bomb_impact_preview()
	var edge: Vector3 = Vector3(impact.x + aircraft.bomb_bay.weapon.blast_radius_m, _ground_at(impact), impact.y)
	var radius: float = MIN_RING
	if not camera.is_position_behind(edge):
		radius = maxf(screen_point.distance_to(camera.unproject_position(edge)), MIN_RING)
	var color: Color = UiTheme.OBJECTIVE if release_allowed else Color(UiTheme.TEXT_DIM, 0.6)
	draw_arc(screen_point, radius, 0.0, TAU, 40, color, 3.0)
	draw_circle(screen_point, 3.0, color)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(screen_point + dir * (radius - TICK * 0.5), screen_point + dir * (radius + TICK), color, 3.0)
	if not release_allowed:
		var d: float = radius * 0.5
		draw_line(screen_point + Vector2(-d, -d), screen_point + Vector2(d, d), color, 3.0)
		draw_line(screen_point + Vector2(-d, d), screen_point + Vector2(d, -d), color, 3.0)
