# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Instruments of the view behind the aircraft (M8-21, after the owner's picture): compass band, thrust gauge, round
## map, ladder and label at the gunsight, status panel. The mission HUD and the HUD of the training flights own one
## each and add their own texts (objectives, clock, radio) on glass panels of the same kind.
## With touch controls on the screen (`compact`) the stick holds the radar and the lever shows the throttle: then only
## the compass and the ladder are shown.
class_name PilotHud
extends Control

## Place of the panels on a screen 1080 units high.
const MAP_FROM_RIGHT: float = 214.0
const MAP_MIDDLE: float = 0.447
const GAUGE_MIDDLE: float = 0.5
const STATUS_FROM_RIGHT: float = 256.0
const EDGE_GAP: float = 14.0
## Smaller ladder and narrower compass on a phone.
const COMPACT_LINES: float = 0.6
const COMPACT_COMPASS: float = 300.0
## Distance ahead at which the gunsight is drawn in the view from behind (m): above the aircraft, below the horizon.
const SIGHT_DISTANCE: float = 42.0

var compass: CompassBand = CompassBand.new()
var gauge: ThrustGauge = ThrustGauge.new()
var map: MapScope = MapScope.new()
var sight_label: SightLabel = SightLabel.new()
var status: PilotStatus = PilotStatus.new()
var compact: bool = false:
	set(value):
		compact = value
		for part: Control in [gauge, map, status]:
			part.visible = not compact
		sight_label.lines_scale = COMPACT_LINES if compact else 1.0

var _photo: MapPhoto


func _init() -> void:
	name = "PilotHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part: Control in [compass, gauge, map, sight_label, status]:
		add_child(part)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(_photograph)


func bind(aircraft: Aircraft, contacts: HudContacts, camera: Camera3D, gunsight: HudGunsight) -> void:
	compass.contacts = contacts
	gauge.aircraft = aircraft
	map.contacts = contacts
	map.camera = camera
	sight_label.contacts = contacts
	sight_label.gunsight = gunsight
	status.aircraft = aircraft
	gauge.refresh()
	status.refresh()
	_photograph()


## Lays the instruments out. `insets` = safe margins (left, top, right, bottom); the compass takes the room between
## `left_end` and `right_start`, the panels at the top edge, and is hidden when they leave too little: then the
## arrows at the edges of the screen show the directions (`has_compass`).
func place(insets: Vector4, left_end: float, right_start: float) -> void:
	var middle: float = size.x * 0.5
	var room: float = (minf(middle - left_end, right_start - middle) - EDGE_GAP) * 2.0
	var small: bool = compact and UiScreenTheme.is_compact(size)
	sight_label.text_size = SightLabel.SMALL_FONT_SIZE if small else SightLabel.FONT_SIZE
	var narrowest: float = COMPACT_COMPASS if compact else CompassBand.NARROWEST
	compass.visible = room >= narrowest - EDGE_GAP
	var width: float = clampf(room, narrowest, CompassBand.WIDEST)
	compass.size = Vector2(width, CompassBand.HEIGHT)
	compass.position = Vector2(middle - width * 0.5, insets.y)
	gauge.size = gauge.custom_minimum_size
	gauge.position = Vector2(insets.x, size.y * GAUGE_MIDDLE - ThrustGauge.PLATE.y * 0.5)
	map.size = map.custom_minimum_size
	map.position = Vector2(size.x - insets.z - MAP_FROM_RIGHT, size.y * MAP_MIDDLE) - map.size * 0.5
	status.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	status.offset_right = -insets.z - STATUS_FROM_RIGHT
	status.offset_left = status.offset_right - PilotStatus.WIDTH
	status.offset_bottom = -insets.w
	status.offset_top = status.offset_bottom


func has_compass() -> bool:
	return visible and compass.visible


## The compass with the distances under its marks.
func compass_rect() -> Rect2:
	return Rect2(compass.global_position, compass.size + Vector2(0.0, 22.0)) if has_compass() else Rect2()


## CPU time of all instruments since the last call (HUD budget accounting).
func take_draw_usec() -> int:
	return compass.take_draw_usec() + gauge.take_draw_usec() + map.take_draw_usec() + sight_label.take_draw_usec()


## The terrain is photographed once, when the map is first shown.
func _photograph() -> void:
	if _photo != null or map.photo != null or compact or not is_visible_in_tree() or gauge.aircraft == null:
		return
	_photo = MapPhoto.start(self, gauge.aircraft.flight.bounds)
	if _photo != null:
		_photo.taken.connect(_on_photo_taken)


func _on_photo_taken(photo: Texture2D, area: Rect2) -> void:
	map.photo = photo
	map.photo_area = area
	_photo = null
