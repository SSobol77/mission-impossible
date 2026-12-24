# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD recon camera (M4-01): viewfinder brackets while the scout holds the camera and a
## progress ring for the photo closest to done (hold time from the mission's ReconTargetsDef).
## A photo that resets before completion (left the range, released the camera, died) flashes the
## ring in the danger colour and emits `interrupted`; a finished photo flashes the objective colour
## and emits `photo_taken`. Presentation only; fed by MissionHud every frame.
class_name HudCameraRing
extends Control

signal photo_taken
signal interrupted

const RADIUS: float = 64.0
const BRACKET: float = 34.0
const FLASH_S: float = 0.45
const RING_WIDTH: float = 7.0

## Last values passed to `set_state` (tests).
var progress: float = 0.0
var holding: bool = false
## Remaining flash time and whether the flash is an interruption (else a completed photo).
var flash_left: float = 0.0
var flash_interrupted: bool = false

## Middle of the viewfinder; INF = middle of the screen. The view from behind puts it on the gunsight.
var centre: Vector2 = Vector2.INF

var _photos: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


## `ratio` 0..1 of the best running photo, `p_holding` = camera held, `photos` = photos taken so far.
func set_state(ratio: float, p_holding: bool, photos: int) -> void:
	var was: float = progress
	progress = clampf(ratio, 0.0, 1.0)
	holding = p_holding
	if _photos >= 0 and photos > _photos:
		_flash(false)
		photo_taken.emit()
	elif was > 0.0 and progress <= 0.0:
		_flash(true)
		interrupted.emit()
	_photos = photos
	_update_visibility()


## Progress 0..1 of the photo closest to done across active recon objectives (0 = none running).
static func progress_of(runtimes: Array[ObjectiveRuntime]) -> float:
	var best: float = 0.0
	for runtime: ObjectiveRuntime in runtimes:
		if not runtime.is_active() or not (runtime.def is ReconTargetsDef):
			continue
		var recon: ReconTargetsDef = runtime.def
		for marker: StringName in recon.target_markers:
			if not runtime.photographed.has(marker):
				var held: float = runtime.photo_timers.get(marker, 0.0)
				best = maxf(best, held / recon.photo_time_s)
	return clampf(best, 0.0, 1.0)


## Photos taken so far across all recon objectives.
static func photos_of(runtimes: Array[ObjectiveRuntime]) -> int:
	var count: int = 0
	for runtime: ObjectiveRuntime in runtimes:
		count += runtime.photographed.size()
	return count


func advance(delta: float) -> void:
	if flash_left > 0.0:
		flash_left = maxf(flash_left - delta, 0.0)
		_update_visibility()
	if visible:
		queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _flash(p_interrupted: bool) -> void:
	flash_left = FLASH_S
	flash_interrupted = p_interrupted


func _update_visibility() -> void:
	visible = holding or progress > 0.0 or flash_left > 0.0


func _draw() -> void:
	var middle: Vector2 = centre if centre.is_finite() else size * 0.5
	var bracket_color: Color = Color(UiTheme.TEXT, 0.85 if holding else 0.35)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at: Vector2 = middle + corner * (RADIUS + 18.0)
		draw_line(at, at - Vector2(corner.x * BRACKET, 0.0), bracket_color, 3.0)
		draw_line(at, at - Vector2(0.0, corner.y * BRACKET), bracket_color, 3.0)
	draw_arc(middle, RADIUS, 0.0, TAU, 64, Color(UiTheme.INK, 0.55), RING_WIDTH)
	if flash_left > 0.0:
		var alpha: float = flash_left / FLASH_S
		var color: Color = UiTheme.DANGER if flash_interrupted else UiTheme.OBJECTIVE
		draw_arc(middle, RADIUS, 0.0, TAU, 64, Color(color, alpha), RING_WIDTH)
	elif progress > 0.0:
		draw_arc(middle, RADIUS, -PI * 0.5, -PI * 0.5 + TAU * progress, 64, UiTheme.ACCENT, RING_WIDTH)
