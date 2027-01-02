# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD bomb sight (M4-02, bomber special "Bomb sight"): the predicted ground impact point of a
## bomb released now (Aircraft.bomb_impact_preview, exact ballistic formula) drawn as a reticle
## with the blast radius. Outside the release bands (HIGH) the reticle turns grey and the caption
## "Bombs: LOW/MID only" shows; a refused release flashes it in the danger colour with
## SFX-UI-ERROR (`flash_band_warning`). Every press has a visible answer (M8-38): the ring is red with "Drop now"
## while a hostile ground target is inside the blast, a release and its hit or miss are reported in the middle of the
## screen, and so is a press with empty racks. The slim version on computers draws it as a `BombReticle`, and its camera
## behind the aircraft keeps the impact point in the picture while bombs are armed (M8-110).
## Presentation only; redrawn every frame.
class_name HudBombSight
extends Control

const FLASH_S: float = 1.5
const MIN_RING: float = 14.0
const TICK: float = 10.0
const MESSAGE_S: float = 1.6
## Place of the messages, share of the view height: below the gunsight.
const MESSAGE_Y: float = 0.46
## Distance of a message from the pipper of the slim version.
const MESSAGE_GAP: float = 46.0
## Opacity of the lines while another weapon is armed.
const RESTING: float = 0.45

var aircraft: Aircraft
var camera: Camera3D
## State of the last draw (tests): impact point on screen, whether it is on screen, release allowed.
var screen_point: Vector2 = Vector2.ZERO
var on_screen: bool = false
var release_allowed: bool = true
var flash_left: float = 0.0
## A bomb released now would hit a hostile ground target.
var on_target: bool = false
var message_left: float = 0.0
## Returns the weapon that the fire button fires (`DeviceInputSource.Weapon`), -1 = each has its own button.
var armed: Callable = func() -> int: return -1

var _caption: Label
var _message: Label
var _reticle: BombReticle


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption = _make_label()
	_caption.text = tr(&"HUD_BOMBS_BAND")
	_message = _make_label()
	if SlimBuild.has_new_flight():
		_reticle = BombReticle.new(get_theme_font(&"font", UiFlightTheme.VALUE))


func _make_label() -> Label:
	var label: Label = Label.new()
	label.theme_type_variation = UiTheme.HUD
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visible = false
	add_child(label)
	return label


func bind(p_aircraft: Aircraft, p_camera: Camera3D, bombs: BombPool = null) -> void:
	aircraft = p_aircraft
	camera = p_camera
	aircraft.bomb_rejected.connect(_on_bomb_rejected)
	aircraft.bomb_released.connect(_on_bomb_released)
	if bombs != null:
		bombs.bomb_landed.connect(_on_bomb_landed)


## Visible text (tests): the band caption when shown, else "".
func caption_text() -> String:
	return _caption.text if _caption.visible else ""


## Report of the last bomb or press (tests), "" when none is shown.
func message_text() -> String:
	return _message.text if message_left > 0.0 else ""


func show_message(key: StringName, color: Color) -> void:
	message_left = MESSAGE_S
	_message.text = tr(key)
	_message.modulate = color


func flash_band_warning() -> void:
	flash_left = FLASH_S
	UiSounds.play(UiSounds.ERROR)


func advance(delta: float) -> void:
	flash_left = maxf(flash_left - delta, 0.0)
	message_left = maxf(message_left - delta, 0.0)
	_update_state()
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func _on_bomb_rejected(reason: StringName) -> void:
	if reason == BombBay.REASON_BAND:
		flash_band_warning()
	elif reason == BombBay.REASON_EMPTY:
		show_message(&"HUD_BOMBS_EMPTY", UiTheme.DANGER)
		UiSounds.play(UiSounds.ERROR)


func _on_bomb_released(_ammo_left: int) -> void:
	show_message(&"HUD_BOMB_AWAY", UiTheme.OBJECTIVE)


func _on_bomb_landed(shooter: Node, hits: int) -> void:
	if shooter != aircraft:
		return
	show_message(&"HUD_BOMB_HIT" if hits > 0 else &"HUD_BOMB_MISS", UiTheme.OBJECTIVE if hits > 0 else UiTheme.TEXT_DIM)


## Without a bomb there is nothing to aim: the sight goes away with the last one (M8-74).
func _active() -> bool:
	return (
		aircraft != null
		and camera != null
		and aircraft.bomb_bay != null
		and aircraft.bomb_bay.ammo_left > 0
		and not aircraft.is_destroyed()
	)


## The place of the blast that is nearest to the aircraft and so the lowest in the picture.
func _near_edge(impact: Vector2) -> Vector3:
	var from: Vector2 = Vector2(aircraft.flight.position.x, aircraft.flight.position.z)
	var place: Vector2 = impact.move_toward(from, aircraft.bomb_bay.weapon.blast_radius_m)
	return Vector3(place.x, _ground_at(place), place.y)


## Tells the camera of the flight to keep `at` in the picture, or not to care.
func _guide_camera(at: Vector3) -> void:
	var rig: CameraRig = camera.get_parent() as CameraRig if is_instance_valid(camera) else null
	if rig != null:
		rig.bomb_point = at


func _is_armed() -> bool:
	var weapon: int = armed.call()
	return weapon < 0 or weapon == DeviceInputSource.Weapon.SECOND


func _update_state() -> void:
	on_screen = false
	on_target = false
	_show_message()
	if not _active():
		_caption.visible = false
		_guide_camera(Vector3.INF)
		return
	release_allowed = aircraft.bomb_bay.can_release(aircraft.flight.effective_band())
	var impact: Vector2 = aircraft.bomb_impact_preview()
	on_target = release_allowed and _hits_something(impact)
	if on_target and message_left <= 0.0:
		_message.text = tr(&"HUD_BOMB_NOW")
		_message.modulate = UiTheme.DANGER
		_message.visible = true
	var world: Vector3 = Vector3(impact.x, _ground_at(impact), impact.y)
	_guide_camera(_near_edge(impact) if release_allowed and _is_armed() else Vector3.INF)
	if not camera.is_position_behind(world):
		screen_point = camera.unproject_position(world)
		on_screen = get_viewport_rect().has_point(screen_point)
	_place_message()
	_caption.visible = not release_allowed or flash_left > 0.0
	if _caption.visible:
		var anchor: Vector2 = screen_point if on_screen else get_viewport_rect().size * 0.5
		_caption.position = anchor + Vector2(-_caption.size.x * 0.5, 48.0)
		var warn: bool = flash_left > 0.0 and fmod(flash_left, 0.3) > 0.15
		_caption.modulate = UiTheme.DANGER if warn else UiTheme.TEXT_DIM


func _show_message() -> void:
	_message.visible = message_left > 0.0
	_place_message()


func _place_message() -> void:
	var view: Vector2 = get_viewport_rect().size
	_message.reset_size()
	_message.position = Vector2((view.x - _message.size.x) * 0.5, view.y * MESSAGE_Y)
	# Beside the pipper, across from the numbers: in the middle the aircraft of the chase camera covers it.
	if _reticle != null and on_screen:
		_message.position = screen_point - Vector2(_message.size.x + MESSAGE_GAP, _message.size.y * 0.5)


func _hits_something(impact: Vector2) -> bool:
	if aircraft.projectile_pool == null:
		return false
	for target: CombatTarget in aircraft.projectile_pool.targets():
		if (
			not target.is_ground
			or not target.is_alive()
			or not Team.is_hostile(aircraft.definition.team, target.team())
		):
			continue
		if impact.distance_to(target.ground_pos) - target.radius < aircraft.bomb_bay.weapon.blast_radius_m:
			return true
	return false


func _ground_at(point: Vector2) -> float:
	var hills: TerrainFloorDef = aircraft.relief()
	return hills.height_at(point.x, point.y) if hills != null else 0.0


func _draw() -> void:
	if not _active() or (not on_screen and _reticle == null):
		return
	var impact: Vector2 = aircraft.bomb_impact_preview()
	if _reticle != null:
		var tint: Color = UiFlightTheme.WHITE if release_allowed else UiTheme.TEXT_DIM
		var strength: float = 1.0 if release_allowed and _is_armed() else RESTING
		_reticle.draw(self, camera, aircraft, impact, UiTheme.DANGER if on_target else tint, strength)
		return
	var edge: Vector3 = Vector3(impact.x + aircraft.bomb_bay.weapon.blast_radius_m, _ground_at(impact), impact.y)
	var radius: float = MIN_RING
	if not camera.is_position_behind(edge):
		radius = maxf(screen_point.distance_to(camera.unproject_position(edge)), MIN_RING)
	var color: Color = UiTheme.OBJECTIVE if release_allowed else Color(UiTheme.TEXT_DIM, 0.6)
	if on_target:
		color = UiTheme.DANGER
	draw_arc(screen_point, radius, 0.0, TAU, 40, color, 3.0)
	draw_circle(screen_point, 3.0, color)
	for dir: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(screen_point + dir * (radius - TICK * 0.5), screen_point + dir * (radius + TICK), color, 3.0)
	if not release_allowed:
		var d: float = radius * 0.5
		draw_line(screen_point + Vector2(-d, -d), screen_point + Vector2(d, d), color, 3.0)
		draw_line(screen_point + Vector2(-d, d), screen_point + Vector2(d, -d), color, 3.0)
