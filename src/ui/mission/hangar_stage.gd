# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The aircraft on the turntable of the hangar picture (M8-14): a transparent 3D view placed over the
## backdrop (`UiScreenTheme.backdrop("hangar_room")`, which covers the screen). The model stands on its wheels like
## on an apron (M8-47): extended gear, nose up with a tail wheel, the wheels on the painted turntable, and it
## throws its shadow on the floor. Dragging turns the model, `zoom_by()` brings it
## closer, `toggle_spin()` lets it turn by itself. The view covers the whole screen behind the panels, and the
## largest zoom depends on the model, so that no edge ever cuts the aircraft off (M8-23).
class_name HangarStage
extends SubViewportContainer

const SHOWN_LINEAR: Shader = preload("res://src/ui/shown_linear.gdshader")
const PICTURE: Vector2 = Vector2(2736, 1408)
## Part of the picture that the model fills at zoom 1, and the middle of the painted turntable in the picture.
const AREA: Rect2 = Rect2(0.17, 0.2, 0.6, 0.56)
const GROUND: Vector2 = Vector2(0.4485, 0.648)
## Height of the camera over the floor in degrees; a little lower than the picture's, so the wings are seen
## from the side.
const ELEVATION_DEG: float = 9.0
## Distance of the floor point under the model from the panel below it.
const FLOOR_GAP: float = 72.0
const FOV_DEG: float = 26.0
## Width of the model turned once around, as a part of the view's width.
const FILL: float = 1.06
## The model may reach this far behind the panels beside it.
const OVERLAP: float = 1.25
## Same when the model has to stay clear of the panels (`confined`).
const OVERLAP_CONFINED: float = 0.9
## Part of the gap beside the panels that a confined model may use.
const CONFINED_GAP: float = 18.0
## The Compatibility renderer adds up light in sRGB values and looks brighter with the same lamps.
const EXPOSURE: float = 1.05
const EXPOSURE_LINEAR: float = 1.9
const START_YAW_DEG: float = 150.0
const PROPELLER: String = "Propeller*"
## Propellers rest with their blades across, clear of the floor.
const PROPELLER_REST_DEG: float = 52.0
const SPIN_DEG_S: float = 24.0
const DRAG_DEG_PER_UNIT: float = 0.4
const ZOOM_STEP: float = 1.2
const ZOOM_MIN: float = 0.7
const ZOOM_MAX: float = 1.75
## Steps in which `zoom_limit()` looks for the largest zoom, and points on the circle a model turns in.
const ZOOM_SEARCH: float = 0.025
const CIRCLE_POINTS: int = 24

var model: Node3D
var zoom: float = 1.0
var spinning: bool = false
## The picture behind the model; it is shifted so that the turntable stands in the free space.
var backdrop: TextureRect
## Keeps the model inside the space between the panels at every zoom (phones, M8-25).
var confined: bool = false

## Space between the panels of the screen, and where the model touches the floor (both on the screen).
var _free: Rect2 = Rect2()
var _ground: Vector2 = Vector2.ZERO
## AREA of the shown picture, in units of the screen.
var _stand: Vector2 = Vector2.ZERO

var _pivot: Node3D = Node3D.new()
var _camera: Camera3D = Camera3D.new()
var _shadow: ParkedShadow = ParkedShadow.new()
var _sun: DirectionalLight3D
## Largest distance of a point of the model from the axis it turns around; tighter than the corners of `_bounds`.
var _span: float = 0.0
var _bounds: AABB = AABB(Vector3.ONE * -1.0, Vector3.ONE * 2.0)


func _init() -> void:
	stretch = true
	var viewport: SubViewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	if RenderingServer.get_current_rendering_method() == "mobile":
		# Its normal picture has two bits of alpha: the soft shadow would fall into four steps (M8-50).
		viewport.use_hdr_2d = true
		var shown: ShaderMaterial = ShaderMaterial.new()
		shown.shader = SHOWN_LINEAR
		material = shown
	add_child(viewport)
	var environment: WorldEnvironment = WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color(0.72, 0.78, 0.86)
	environment.environment.ambient_light_energy = 0.42
	environment.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.environment.tonemap_exposure = EXPOSURE_LINEAR if viewport.use_hdr_2d else EXPOSURE
	viewport.add_child(environment)
	# Daylight from the roof windows and the open gate on the right.
	for sun: Array in [
		[Vector3(-62.0, 20.0, 0.0), Color(1.0, 0.95, 0.86), 0.95],
		[Vector3(-12.0, 75.0, 0.0), Color(0.8, 0.9, 1.0), 0.4]
	]:
		var light: DirectionalLight3D = DirectionalLight3D.new()
		light.rotation_degrees = sun[0]
		light.light_color = sun[1]
		light.light_energy = sun[2]
		viewport.add_child(light)
		if _sun == null:
			_sun = light
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.6
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_pivot.name = "Turntable"
	_pivot.rotation_degrees.y = START_YAW_DEG
	viewport.add_child(_pivot)
	_pivot.add_child(_shadow)
	_camera.fov = FOV_DEG
	viewport.add_child(_camera)


func _ready() -> void:
	get_parent_control().resized.connect(_place)
	resized.connect(_frame)
	_place()


func _process(delta: float) -> void:
	if spinning:
		_pivot.rotate_y(deg_to_rad(SPIN_DEG_S) * delta)


func _gui_input(event: InputEvent) -> void:
	# Touch drags arrive as emulated mouse motion.
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT:
		turn((event as InputEventMouseMotion).relative.x)
	elif event is InputEventMouseButton and event.is_pressed():
		var button: MouseButton = (event as InputEventMouseButton).button_index
		if button == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(ZOOM_STEP)
		elif button == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / ZOOM_STEP)


## Turns the model as if it was dragged `units` to the right.
func turn(units: float) -> void:
	spinning = false
	_pivot.rotate_y(deg_to_rad(units * DRAG_DEG_PER_UNIT))


func zoom_by(factor: float) -> void:
	zoom = zoom * factor
	_frame()


func toggle_spin() -> void:
	spinning = not spinning


func yaw() -> float:
	return _pivot.rotation.y


## Parks an aircraft: `gear` = its retractable wheels (null: they belong to the model), `pitch_deg` = nose-up angle.
func show_model(scene: PackedScene, gear: PackedScene = null, pitch_deg: float = 0.0) -> void:
	if model != null:
		_pivot.remove_child(model)
		model.queue_free()
	model = scene.instantiate() as Node3D
	HomeSide.paint(model)
	if gear != null:
		AircraftVisual.attach_gear(model, gear)
	model.rotation_degrees.x = pitch_deg
	_pivot.add_child(model)
	for propeller: Node in model.find_children(PROPELLER, "Node3D", true, false):
		(propeller as Node3D).rotate_object_local(Vector3.BACK, deg_to_rad(PROPELLER_REST_DEG))
	var low: Vector3 = Vector3.INF
	var high: Vector3 = -Vector3.INF
	_span = 0.0
	for child: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = child as MeshInstance3D
		if String(part.name).match(PROPELLER):
			continue
		var to_pivot: Transform3D = _pivot.global_transform.affine_inverse() * part.global_transform
		if part.mesh == null:
			continue
		# The corners of the box of a pitched aircraft lie below its wheels: measure the points.
		for point: Vector3 in part.mesh.get_faces():
			var at: Vector3 = to_pivot * point
			_span = maxf(_span, Vector2(at.x, at.z).length())
			low = low.min(at)
			high = high.max(at)
	_bounds = AABB(low, high - low) if low.x < high.x else AABB(Vector3.ONE * -1.0, Vector3.ONE * 2.0)
	_shadow.cast(_bounds)
	_sun.directional_shadow_max_distance = _distance(ZOOM_MIN) + _reach() * 2.0
	_frame()


## Keeps the model in `free`, the space between the panels in screen coordinates.
func arrange(free: Rect2) -> void:
	_free = free
	_place()


## Where the picture lies on a screen that it covers, with the turntable as near to `wanted` as its edges allow.
static func picture_rect(screen: Vector2, wanted: Vector2) -> Rect2:
	var picture: Vector2 = PICTURE * maxf(screen.x / PICTURE.x, screen.y / PICTURE.y)
	return Rect2((wanted - GROUND * picture).clamp(screen - picture, Vector2.ZERO), picture)


func _place() -> void:
	var screen: Vector2 = get_parent_control().size
	var wanted: Vector2 = GROUND * screen
	if _free.has_area():
		wanted = Vector2(_free.get_center().x, _free.end.y - FLOOR_GAP)
	var picture: Rect2 = picture_rect(screen, wanted)
	if backdrop != null:
		backdrop.set_anchors_preset(Control.PRESET_TOP_LEFT)
		backdrop.position = picture.position
		backdrop.size = picture.size
	_ground = picture.position + GROUND * picture.size
	var lift: float = maxf(_ground.y - _free.end.y + FLOOR_GAP * 0.4, 0.0) if _free.has_area() else 0.0
	_ground.y -= lift
	_stand = AREA.size * picture.size
	position = Vector2.ZERO
	size = screen
	_frame()


## Largest zoom at which the model stays on the screen while it turns once around.
func zoom_limit() -> float:
	var limit: float = ZOOM_MAX
	while limit > ZOOM_MIN and not _fits(limit):
		limit -= ZOOM_SEARCH
	return maxf(limit, ZOOM_MIN)


## Puts the camera where the floor under the model meets the painted turntable.
func _frame() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or _stand.x <= 0.0:
		return
	zoom = clampf(zoom, ZOOM_MIN, zoom_limit())
	var distance: float = _distance(zoom)
	_camera.transform = _view(zoom)
	_camera.fov = rad_to_deg(2.0 * atan(_units(zoom) * size.y * 0.5 / distance))
	_camera.near = distance * 0.05
	_camera.far = distance * 4.0


## Radius of the circle the model turns in.
func _reach() -> float:
	if confined and _span > 0.0:
		return _span
	var reach: float = 0.5
	for corner: int in 4:
		var x: float = _bounds.position.x + (_bounds.size.x if corner & 1 else 0.0)
		var z: float = _bounds.position.z + (_bounds.size.z if corner & 2 else 0.0)
		reach = maxf(reach, Vector2(x, z).length())
	return reach


## Metres per unit of the screen at the middle of the turntable.
func _units(at_zoom: float) -> float:
	var overlap: float = OVERLAP_CONFINED if confined else OVERLAP
	var fill: float = FILL if _free.size.x <= 0.0 else minf(FILL, _free.size.x * overlap / _stand.x)
	return _reach() * 2.0 / fill / at_zoom / _stand.x


func _distance(at_zoom: float) -> float:
	return _units(at_zoom) * _stand.y * 0.5 / tan(deg_to_rad(FOV_DEG * 0.5))


func _view(at_zoom: float) -> Transform3D:
	var tilt: float = deg_to_rad(ELEVATION_DEG)
	var back: Vector3 = Vector3(0.0, sin(tilt), cos(tilt))
	var up: Vector3 = Vector3(0.0, cos(tilt), -sin(tilt))
	var middle: Vector2 = (_ground - Vector2(0.0, _lift(at_zoom)) - size * 0.5) * _units(at_zoom)
	var target: Vector3 = Vector3(0.0, _bounds.position.y, 0.0) + up * middle.y + Vector3.LEFT * middle.x
	return Transform3D(Basis(Vector3.RIGHT, up, back), target + back * _distance(at_zoom))


## How far the turning model moves up so that the part nearest to the camera stays above the panel under it.
func _lift(at_zoom: float) -> float:
	if not _free.has_area():
		return 0.0
	var tilt: float = deg_to_rad(ELEVATION_DEG)
	var near: float = _reach() / _units(at_zoom)
	var distance: float = _stand.y * 0.5 / tan(deg_to_rad(FOV_DEG * 0.5))
	var below: float = near * sin(tilt) * distance / (distance - near * cos(tilt))
	return maxf(_ground.y + below - _free.end.y, 0.0)


## Whether the drum around the turning model lies between the left, right and upper edge of the screen, or of the
## free space when it is confined.
func _fits(at_zoom: float) -> bool:
	var to_camera: Transform3D = _view(at_zoom).affine_inverse()
	var scaling: float = _distance(at_zoom) / _units(at_zoom)
	var reach: float = _reach()
	var room: Rect2 = Rect2(Vector2.ZERO, size)
	if confined and _free.has_area():
		room = _free.grow_individual(CONFINED_GAP, 0.0, CONFINED_GAP, 0.0)
	for i: int in CIRCLE_POINTS:
		var side: Vector2 = Vector2.from_angle(TAU * float(i) / float(CIRCLE_POINTS)) * reach
		for height: float in [_bounds.position.y, _bounds.end.y]:
			var point: Vector3 = to_camera * Vector3(side.x, height, side.y)
			if point.z >= 0.0:
				return false
			var x: float = size.x * 0.5 + point.x * scaling / -point.z
			var y: float = size.y * 0.5 - point.y * scaling / -point.z
			if x < room.position.x or x > room.end.x or y < room.position.y:
				return false
	return true
