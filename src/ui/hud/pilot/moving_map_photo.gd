# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Photographs of the ground around the aircraft for `MapScope` where the land has no end (M8-96). A new picture is
## drawn in one frame whenever the aircraft comes near the edge of the last one. Two pictures take turns and stay on the
## graphics card, so nothing is read back and the shown one never changes under the instrument.
class_name MovingMapPhoto
extends Node

signal taken(photo: Texture2D, area: Rect2)

const SIDE: int = 1024
const WIDTH_M: float = 8000.0
const HEIGHT_M: float = 3500.0
## Frames to wait before the first picture, until the land around the start is in place.
const SETTLE_FRAMES: int = 3

var aircraft: Aircraft
## Ground that the dial shows around the aircraft, metres.
var range_m: float = 1500.0

var _views: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _next: int = 0
var _middle: Vector2 = Vector2.INF
var _busy: bool = false


## True when the aircraft of this flight may leave its map.
static func is_needed(bounds: MissionBoundsDef) -> bool:
	return bounds != null and maxf(bounds.size.x, bounds.size.y) > WIDTH_M


func _ready() -> void:
	for i: int in 2:
		var view: SubViewport = SubViewport.new()
		view.size = Vector2i(SIDE, SIDE)
		view.world_3d = get_viewport().find_world_3d()
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.positional_shadow_atlas_size = 0
		var camera: Camera3D = Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = WIDTH_M
		camera.near = 1.0
		camera.far = HEIGHT_M + 500.0
		camera.cull_mask &= ~CloudSky.LAYER
		camera.environment = MapPhoto._daylight()
		camera.rotation.x = -PI * 0.5
		view.add_child(camera)
		add_child(view)
		camera.current = true
		_views.append(view)
		_cameras.append(camera)


func _process(_delta: float) -> void:
	if _busy or aircraft == null:
		return
	var at: Vector2 = Vector2(aircraft.flight.position.x, aircraft.flight.position.z)
	if _middle == Vector2.INF or at.distance_to(_middle) > WIDTH_M * 0.5 - range_m - 200.0:
		_take(at)


func _take(at: Vector2) -> void:
	_busy = true
	if _middle == Vector2.INF:
		for i: int in SETTLE_FRAMES:
			await get_tree().process_frame
	_middle = at
	_cameras[_next].position = Vector3(at.x, HEIGHT_M, at.y)
	# The renderer learns the new place of a camera only at the end of the frame.
	await get_tree().process_frame
	_views[_next].render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	taken.emit(_views[_next].get_texture(), Rect2(at - Vector2.ONE * WIDTH_M * 0.5, Vector2.ONE * WIDTH_M))
	_next = 1 - _next
	_busy = false
