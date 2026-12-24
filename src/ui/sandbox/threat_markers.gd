# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Placeholder enemy markers (final UI-HUD-OFFSCREEN: docs/assets/14-ui.md, M3-07).
##
## Every live enemy aircraft gets a marker computed from its ground position at the player's
## height, so aircraft in another band (e.g. HIGH, above the camera) are still placed correctly
## on the ground plane. On-screen: a ring with the band letter; off-screen: an edge arrow with the
## band letter and distance in metres. Colour: Red accent. Read-only, redrawn every frame.
class_name ThreatMarkers
extends Control

const EDGE_MARGIN: float = 48.0
const ARROW_SIZE: float = 22.0
const RING_RADIUS: float = 26.0
const COLOR: Color = Color(1.0, 0.54, 0.24)
const BAND_LETTERS: PackedStringArray = ["L", "M", "H"]

var player: Aircraft
var enemies: Array[Aircraft] = []
var camera: Camera3D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


## Screen-space placement of `enemy`: [position, on_screen]. Off-screen positions are clamped to
## the screen rectangle inset by EDGE_MARGIN along the direction from the screen centre.
static func place(cam: Camera3D, viewport_size: Vector2, ground_height: float, enemy_pos: Vector3) -> Array:
	var anchor: Vector3 = Vector3(enemy_pos.x, ground_height, enemy_pos.z)
	var center: Vector2 = viewport_size * 0.5
	var behind: bool = cam.is_position_behind(anchor)
	var screen: Vector2 = cam.unproject_position(anchor)
	if behind:
		screen = center - (screen - center)
	var inset: Rect2 = Rect2(Vector2.ONE * EDGE_MARGIN, viewport_size - Vector2.ONE * EDGE_MARGIN * 2.0)
	if not behind and inset.has_point(screen):
		return [screen, true]
	var dir: Vector2 = (screen - center).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.UP
	var half: Vector2 = inset.size * 0.5
	var scale_x: float = half.x / absf(dir.x) if dir.x != 0.0 else INF
	var scale_y: float = half.y / absf(dir.y) if dir.y != 0.0 else INF
	return [center + dir * minf(scale_x, scale_y), false]


func _draw() -> void:
	if player == null or camera == null or player.is_destroyed():
		return
	var size_px: Vector2 = get_viewport_rect().size
	var font: Font = get_theme_default_font()
	for enemy: Aircraft in enemies:
		if enemy.is_destroyed():
			continue
		var placed: Array = place(camera, size_px, player.flight.position.y, enemy.flight.position)
		var at: Vector2 = placed[0]
		var on_screen: bool = placed[1]
		var letter: String = BAND_LETTERS[enemy.combat_target.band]
		if on_screen:
			draw_arc(at, RING_RADIUS, 0.0, TAU, 24, COLOR, 3.0)
			draw_string(font, at + Vector2(RING_RADIUS + 4.0, 8.0), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, COLOR)
			continue
		var dir: Vector2 = (at - size_px * 0.5).normalized()
		var tip: Vector2 = at + dir * ARROW_SIZE * 0.5
		var side: Vector2 = dir.orthogonal() * ARROW_SIZE * 0.6
		var base: Vector2 = at - dir * ARROW_SIZE
		draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), COLOR)
		var dist: int = roundi(player.flight.position.distance_to(enemy.flight.position))
		var label_pos: Vector2 = at - dir * (ARROW_SIZE + 26.0) + Vector2(-24.0, 8.0)
		draw_string(font, label_pos, "%s %dm" % [letter, dist], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, COLOR)
