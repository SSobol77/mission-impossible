# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Takes one photograph of the loaded map from above for `MapScope` (M8-21), in the same world and light but without
## fog, then frees itself. Nothing is drawn without a renderer (headless runs): `taken` never comes there.
class_name MapPhoto
extends SubViewport

signal taken(photo: Texture2D, area: Rect2)

const SIDE: int = 2048
const HEIGHT_M: float = 3000.0
## Ground shown beyond the edge of the mission area.
const MARGIN_M: float = 900.0
const UNBOUNDED: Rect2 = Rect2(-3000.0, -3000.0, 6000.0, 6000.0)
## Frames to wait for the map to be in place, and for the picture to be drawn.
const SETTLE_FRAMES: int = 3

var area: Rect2 = Rect2()


## Starts a photograph of the area around `bounds` in the world that `parent` shows.
static func start(parent: Node, bounds: MissionBoundsDef) -> MapPhoto:
	if DisplayServer.get_name() == "headless":
		return null
	var photo: MapPhoto = MapPhoto.new()
	photo.name = "MapPhoto"
	photo.area = area_of(bounds)
	photo.world_3d = parent.get_viewport().find_world_3d()
	parent.add_child(photo)
	return photo


## Square ground rectangle (x, z) of the photograph.
static func area_of(bounds: MissionBoundsDef) -> Rect2:
	var ground: Rect2 = UNBOUNDED if bounds == null else bounds.rect().grow(MARGIN_M)
	var side: float = maxf(ground.size.x, ground.size.y)
	return Rect2(ground.get_center() - Vector2.ONE * side * 0.5, Vector2.ONE * side)


func _ready() -> void:
	size = Vector2i(SIDE, SIDE)
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	positional_shadow_atlas_size = 0
	var camera: Camera3D = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = area.size.y
	camera.near = 1.0
	camera.far = HEIGHT_M + 1000.0
	camera.cull_mask &= ~CloudSky.LAYER
	camera.environment = _daylight()
	add_child(camera)
	var middle: Vector2 = area.get_center()
	camera.look_at_from_position(
		Vector3(middle.x, HEIGHT_M, middle.y), Vector3(middle.x, 0.0, middle.y), Vector3.FORWARD
	)
	camera.current = true
	_take()


static func _daylight() -> Environment:
	var light: Environment = Environment.new()
	light.background_mode = Environment.BG_COLOR
	light.background_color = Color(0.2, 0.28, 0.3)
	light.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	light.ambient_light_color = Color(0.85, 0.92, 1.0)
	light.ambient_light_energy = 0.55
	return light


func _take() -> void:
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame
	render_target_update_mode = SubViewport.UPDATE_ONCE
	for i: int in 2:
		await RenderingServer.frame_post_draw
	var image: Image = get_texture().get_image()
	image.generate_mipmaps()
	taken.emit(ImageTexture.create_from_image(image), area)
	queue_free()
