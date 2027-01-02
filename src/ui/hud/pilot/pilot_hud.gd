# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Instruments of a flight on a computer (M8-21, M8-41, after the owner's pictures): compass band, artificial horizon,
## altimeter, engine power (a third dial with segment physics, M8-110), round map, ladder and label at the gunsight,
## status panel, switches for view and weapon.
## The mission HUD and the HUD of the training flights own one each and add their own texts (objectives, clock, radio)
## on glass panels of the same kind.
## With touch controls on the screen (`compact`) the stick holds the radar and the lever shows the throttle: then only
## the compass and the ladder are shown.
class_name PilotHud
extends Control

## Place of the panels on a screen 1080 units high.
const MAP_FROM_RIGHT: float = 214.0
const MAP_MIDDLE: float = 0.447
## Dials at the left edge, one above the other (M8-41): distance from the edge, middle of the pair, gap.
const DIAL_LEFT: float = 12.0
const DIALS_MIDDLE: float = 0.52
const DIAL_GAP: float = 14.0
## The column of three dials: distance from the lower edge, gap, height that stays free above it for the objectives.
const COLUMN_FOOT: float = 10.0
const COLUMN_GAP: float = 8.0
const COLUMN_TOP: float = 300.0
const STATUS_FROM_RIGHT: float = 256.0
const CORNER_GAP: float = 12.0
const EDGE_GAP: float = 14.0
## Column under the radar in the slim version (M8-111): its width, and how much of the map the letters leave empty.
const COLUMN_WIDTH: float = 384.0
const MAP_EMPTY: float = 6.0
const SCALE_STEP: float = 0.05
## Smaller ladder and narrower compass on a phone.
const COMPACT_LINES: float = 0.6
const COMPACT_COMPASS: float = 300.0

var compass: CompassBand = CompassBand.new()
var gauge: ThrustGauge = ThrustGauge.new()
var horizon: HorizonDial = HorizonDial.new()
var altimeter: AltimeterDial = AltimeterDial.new()
var engine: EngineDial = EngineDial.new()
var switches: PilotSwitches = PilotSwitches.new()
var map: MapScope = MapScope.new()
var sight_label: SightLabel = SightLabel.new()
var status: PilotStatus = PilotStatus.new()
var compact: bool = false:
	set(value):
		compact = value
		for part: Control in [horizon, altimeter, switches, map, status]:
			part.visible = not compact
		_choose_engine()
		sight_label.lines_scale = COMPACT_LINES if compact else 1.0

var _photo: MapPhoto
var _moving: MovingMapPhoto
var _insets: Vector4 = Vector4.ZERO
var _left_end: float = 0.0
var _right_start: float = 0.0


func _init() -> void:
	name = "PilotHud"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part: Control in [compass, horizon, altimeter, engine, gauge, map, sight_label, status, switches]:
		add_child(part)


## The engine has a dial of its own with segment physics, and the bar at the lower edge without.
func _choose_engine() -> void:
	var has_dial: bool = EngineDial.plant_of(engine.aircraft) != null
	engine.visible = has_dial and not compact
	gauge.visible = not has_dial and not compact
	altimeter.with_climb = has_dial
	if has_dial and switches.arms == null and status.is_node_ready():
		switches.hold_arms(status.become_slim(COLUMN_WIDTH))
		status.minimum_size_changed.connect(func() -> void: _place_corner(_insets))


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(_photograph)
	switches.resized_by_camera.connect(func() -> void: _place_corner(_insets))


func bind(aircraft: Aircraft, contacts: HudContacts, camera: Camera3D, gunsight: HudGunsight) -> void:
	compass.contacts = contacts
	gauge.aircraft = aircraft
	horizon.aircraft = aircraft
	altimeter.aircraft = aircraft
	engine.aircraft = aircraft
	_choose_engine()
	switches.aircraft = aircraft
	switches.contacts = contacts
	sight_label.armed = switches.armed_or_none
	map.contacts = contacts
	map.camera = camera
	sight_label.contacts = contacts
	sight_label.gunsight = gunsight
	status.aircraft = aircraft
	gauge.refresh()
	status.refresh()
	horizon.refresh()
	altimeter.refresh()
	engine.refresh()
	switches.refresh()
	_photograph()
	place(_insets, _left_end, _right_start)


## Lays the instruments out. `insets` = safe margins (left, top, right, bottom); the compass takes the room between
## `left_end` and `right_start`, the panels at the top edge, and is hidden when they leave too little: then the
## arrows at the edges of the screen show the directions (`has_compass`).
func place(insets: Vector4, left_end: float, right_start: float) -> void:
	_left_end = left_end
	_right_start = right_start
	var middle: float = size.x * 0.5
	var room: float = (minf(middle - left_end, right_start - middle) - EDGE_GAP) * 2.0
	var small: bool = compact and UiScreenTheme.is_compact(size)
	sight_label.text_size = SightLabel.SMALL_FONT_SIZE if small else SightLabel.FONT_SIZE
	var narrowest: float = COMPACT_COMPASS if compact else CompassBand.NARROWEST
	compass.visible = room >= narrowest - EDGE_GAP
	var width: float = clampf(room, narrowest, CompassBand.WIDEST)
	compass.size = Vector2(width, CompassBand.HEIGHT)
	compass.position = Vector2(middle - width * 0.5, insets.y)
	_place_dials(insets)
	map.size = map.custom_minimum_size
	map.position = Vector2(size.x - insets.z - MAP_FROM_RIGHT, size.y * MAP_MIDDLE) - map.size * 0.5
	_insets = insets
	_place_corner(insets)


## Left edge: two dials around the middle, or three above the lower edge, a little smaller when the screen is low.
func _place_dials(insets: Vector4) -> void:
	var at: Vector2 = Vector2(insets.x + DIAL_LEFT, size.y * DIALS_MIDDLE - DIAL_GAP * 0.5 - HorizonDial.SIDE)
	var dials: Array[Control] = [horizon, altimeter, engine]
	var gap: float = DIAL_GAP
	var share: float = 1.0
	if altimeter.with_climb:
		gap = COLUMN_GAP
		var foot: float = size.y - insets.w - COLUMN_FOOT
		share = clampf((foot - insets.y - COLUMN_TOP - gap * 2.0) / (HorizonDial.SIDE * 3.0), 0.5, 1.0)
		at.y = foot - gap * 2.0 - HorizonDial.SIDE * share * 3.0
	for dial: Control in dials:
		dial.size = dial.custom_minimum_size
		dial.scale = Vector2.ONE * share
		dial.position = at
		at.y += HorizonDial.SIDE * share + gap


## Lower edge: engine power in the middle, status panel and switches at the right. On a narrow screen (4:3) the
## switches stand above the panel, which moves to the edge, so that the engine power keeps its place.
func _place_corner(insets: Vector4) -> void:
	var right: float = size.x - insets.z
	var foot: float = size.y - insets.w
	if switches.arms != null:
		_place_column(insets)
		return
	var height: float = maxf(status.get_combined_minimum_size().y, PilotSwitch.FULL.y * 2.0 + PilotSwitches.GAP)
	var room: float = right - STATUS_FROM_RIGHT - PilotStatus.WIDTH - CORNER_GAP - size.x * 0.5
	var is_wide: bool = room * 2.0 >= ThrustGauge.NARROWEST
	var from_right: float = STATUS_FROM_RIGHT if is_wide else CORNER_GAP
	if is_wide:
		switches.arrange(true, STATUS_FROM_RIGHT - CORNER_GAP * 2.0)
		switches.position = Vector2(right - STATUS_FROM_RIGHT + CORNER_GAP, foot - switches.size.y - CORNER_GAP)
	else:
		room = right - CORNER_GAP * 2.0 - PilotStatus.WIDTH - size.x * 0.5
		switches.arrange(false, PilotStatus.WIDTH)
		switches.position = Vector2(
			right - CORNER_GAP - PilotStatus.WIDTH, foot - height - switches.size.y - CORNER_GAP
		)
	var width: float = clampf(room * 2.0, ThrustGauge.NARROWEST, ThrustGauge.WIDEST)
	gauge.size = Vector2(width, ThrustGauge.HEIGHT)
	gauge.position = Vector2((size.x - width) * 0.5, foot - gauge.size.y)
	status.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	status.offset_right = -insets.z - from_right
	status.offset_left = status.offset_right - PilotStatus.WIDTH
	status.offset_bottom = -insets.w
	status.offset_top = status.offset_bottom


## Slim version: HP, speed and height under the radar, below them the weapons and the other switches. The radar moves up
## when the column needs its place.
func _place_column(insets: Vector4) -> void:
	switches.arrange_column(COLUMN_WIDTH)
	var left: float = size.x - insets.z - CORNER_GAP - COLUMN_WIDTH
	switches.position = Vector2(left, size.y - insets.w - CORNER_GAP - switches.size.y)
	# Enlarged text needs more than the width of the column. In steps, so that a changing number does not stir the panel.
	var needed: Vector2 = status.get_combined_minimum_size()
	var share: float = minf(floorf(COLUMN_WIDTH / needed.x / SCALE_STEP + 0.01) * SCALE_STEP, 1.0)
	var tall: float = needed.y * share
	status.set_anchors_preset(Control.PRESET_TOP_LEFT)
	status.scale = Vector2.ONE * share
	status.size = Vector2(COLUMN_WIDTH / share, needed.y)
	status.position = Vector2(left, switches.position.y - PilotSwitches.GAP - tall)
	var usual: float = size.y * MAP_MIDDLE - map.size.y * 0.5
	map.position.y = minf(usual, status.position.y + MAP_EMPTY - map.size.y)


## Rectangles at the edges of the screen that the arrows to targets keep clear of.
func panel_rects() -> Array[Rect2]:
	var corner: Rect2 = status.get_global_rect().merge(switches.get_global_rect())
	var dials: Rect2 = horizon.get_global_rect().merge(altimeter.get_global_rect())
	if engine.visible:
		return [dials.merge(engine.get_global_rect()), corner]
	return [dials, gauge.get_global_rect(), corner]


## Free width for a text box in the middle of the screen above the lower panels, `limit` at most.
func middle_width(limit: float) -> float:
	return minf(limit, (switches.position.x - CORNER_GAP - size.x * 0.5) * 2.0)


func has_compass() -> bool:
	return visible and compass.visible


## The compass with the distances under its marks.
func compass_rect() -> Rect2:
	return Rect2(compass.global_position, compass.size + Vector2(0.0, 22.0)) if has_compass() else Rect2()


## CPU time of all instruments since the last call (HUD budget accounting).
func take_draw_usec() -> int:
	var power: int = gauge.take_draw_usec() + engine.take_draw_usec()
	return compass.take_draw_usec() + power + map.take_draw_usec() + sight_label.take_draw_usec()


## The terrain is photographed once, when the map is first shown.
func _photograph() -> void:
	if _photo != null or map.photo != null or compact or not is_visible_in_tree() or gauge.aircraft == null:
		return
	if MovingMapPhoto.is_needed(gauge.aircraft.flight.bounds):
		_follow_with_camera()
		return
	_photo = MapPhoto.start(self, gauge.aircraft.flight.bounds)
	if _photo != null:
		_photo.taken.connect(_on_photo_taken)


## Over the generated land the photograph has to follow the aircraft (M8-96).
func _follow_with_camera() -> void:
	if _moving != null or DisplayServer.get_name() == "headless":
		return
	_moving = MovingMapPhoto.new()
	_moving.name = "MovingMapPhoto"
	_moving.aircraft = gauge.aircraft
	_moving.range_m = map.range_m
	_moving.taken.connect(_on_photo_taken)
	add_child(_moving)


func _on_photo_taken(photo: Texture2D, area: Rect2) -> void:
	map.photo = photo
	map.photo_area = area
	_photo = null
