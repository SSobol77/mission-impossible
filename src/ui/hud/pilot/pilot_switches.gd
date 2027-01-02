# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The switches at the lower right of a computer screen (M8-41): the flight assistant (M8-78) or the autopilot in its
## place (M8-89), the camera view, and the weapon that the fire button fires
## (`DeviceInputSource.armed`). The buttons of the second weapon and of the special keep working as before.
## A weapon that runs out hands the fire button back to the guns, and the switch skips empty ones (M8-74).
## While the mission needs photographs a third plate above them names the key of the camera (M8-64), which is no weapon.
class_name PilotSwitches
extends Control

## The camera plate appeared or went away: the corner has to be laid out again.
signal resized_by_camera

const GAP: float = 10.0
const ASSIST_HEIGHT: float = 62.0
const RATE_HZ: float = 10.0
## Under the radar of the slim version (M8-111): height of the plate of the weapons, of its row with every weapon,
## and of the other plates.
const ARMS_HEIGHT: float = 104.0
const ARMS_ROW: float = 42.0
const LOW: float = 62.0
const GUNS: Array[String] = ["icon_bullet", "HUD_GUNS"]
## Name of every view of the camera on its switch.
const VIEW_TEXTS: Dictionary[CameraRig.View, String] = {
	CameraRig.View.BEHIND: "HUD_VIEW_BEHIND",
	CameraRig.View.ABOVE: "HUD_VIEW_ABOVE",
	CameraRig.View.PILOT: "HUD_VIEW_PILOT",
}

var aircraft: Aircraft
var contacts: HudContacts
## Returns the input source that flies the aircraft; the default asks the aircraft.
var source: Callable = func() -> InputSource: return aircraft.input_source
var view_switch: PilotSwitch = PilotSwitch.new(InputActions.VIEW, "TOUCH_VIEW")
var weapon_switch: PilotSwitch = PilotSwitch.new(InputActions.WEAPON, "HUD_WEAPON")
var assist_switch: PilotSwitch = PilotSwitch.new(InputActions.ASSIST, "HUD_ASSIST")
var photo_plate: PilotSwitch = PilotSwitch.new(InputActions.PHOTO, "HUD_PHOTO")

## Every weapon with its count, on the plate of the armed one; null = they stand elsewhere.
var arms: HudAmmoPanel

var _pictures: Dictionary[String, Texture2D] = {}
var _since: float = 1.0
var _plate: StyleBox
var _texts: TextCache
var _was_flown: bool = false


func _init() -> void:
	name = "Switches"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view_switch)
	add_child(weapon_switch)
	add_child(photo_plate)
	add_child(assist_switch)
	# The input source reads the key once per tick.
	assist_switch.takes_key = false
	assist_switch.switched.connect(_switch_assist)
	photo_plate.visible = false
	photo_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view_switch.switched.connect(_switch_view)
	weapon_switch.switched.connect(switch_weapon)


func _ready() -> void:
	Settings.settings_changed.connect(_on_setting_changed)
	_plate = get_theme_stylebox(&"panel", UiFlightTheme.GLASS)
	_texts = TextCache.new(get_theme_font(&"font", UiFlightTheme.VALUE))
	for part: PilotSwitch in _parts():
		part.changed.connect(queue_redraw)
		part.item_rect_changed.connect(queue_redraw)
		part.visibility_changed.connect(queue_redraw)


func _parts() -> Array[PilotSwitch]:
	return [view_switch, weapon_switch, photo_plate, assist_switch]


## All plates, then all shapes, pictograms and texts: the same kind of thing on several plates costs one draw call.
func _draw() -> void:
	var shown: Array[PilotSwitch] = _parts().filter(func(part: PilotSwitch) -> bool: return part.visible)
	var batch: TriangleBatch = TriangleBatch.new()
	for part: PilotSwitch in shown:
		draw_style_box(_plate, part.get_rect())
		part.add_shapes(batch, _texts)
		part.add_texts(_texts)
	batch.submit(self)
	for part: PilotSwitch in shown:
		part.draw_picture(self)
	_texts.flush(self)


## One above the other, or side by side over `width` units; the camera plate stands above them.
func arrange(stacked: bool, width: float) -> void:
	var half: float = (width - GAP) * 0.5
	var part: Vector2 = Vector2(width if stacked else half, PilotSwitch.FULL.y)
	view_switch.size = part
	weapon_switch.size = part
	photo_plate.size = Vector2(width, part.y)
	assist_switch.custom_minimum_size.y = ASSIST_HEIGHT
	assist_switch.size = Vector2(width, ASSIST_HEIGHT)
	var top: float = part.y + GAP if photo_plate.visible else 0.0
	assist_switch.position = Vector2(0.0, top)
	top += ASSIST_HEIGHT + GAP
	weapon_switch.position = Vector2(0.0, top)
	view_switch.position = Vector2(0.0, top + part.y + GAP) if stacked else Vector2(half + GAP, top)
	size = Vector2(width, top + (part.y * 2.0 + GAP if stacked else part.y))


## Takes the row with all weapons into the plate of the armed one.
func hold_arms(row: HudAmmoPanel) -> void:
	arms = row
	add_child(arms)
	arms.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weapon_switch.foot = ARMS_ROW
	for part: PilotSwitch in [assist_switch, view_switch]:
		part.has_picture = false


## Column of the slim version, `width` units wide: weapons, the camera while it is needed, autopilot beside the view.
func arrange_column(width: float) -> void:
	var half: float = (width - GAP) * 0.5
	for part: PilotSwitch in _parts():
		part.custom_minimum_size = Vector2(half, LOW)
	weapon_switch.position = Vector2.ZERO
	weapon_switch.size = Vector2(width, ARMS_HEIGHT)
	arms.position = Vector2(PilotSwitch.PAD, ARMS_HEIGHT - ARMS_ROW)
	arms.size = Vector2(width - PilotSwitch.PAD * 2.0, ARMS_ROW - 8.0)
	var top: float = ARMS_HEIGHT + GAP
	photo_plate.position = Vector2(0.0, top)
	photo_plate.size = Vector2(width, LOW)
	if photo_plate.visible:
		top += LOW + GAP
	assist_switch.position = Vector2(0.0, top)
	assist_switch.size = Vector2(half, LOW)
	view_switch.position = Vector2(half + GAP, top)
	view_switch.size = Vector2(half, LOW)
	size = Vector2(width, top + LOW)


## Weapons the aircraft carries, in the order of the switch.
static func carried(flown: Aircraft) -> Array[DeviceInputSource.Weapon]:
	var out: Array[DeviceInputSource.Weapon] = [DeviceInputSource.Weapon.GUNS]
	if flown.bomb_bay != null or flown.missile_launcher != null or flown.decoy_launcher != null:
		out.append(DeviceInputSource.Weapon.SECOND)
	if TouchControls.SPECIALS.has(flown.definition.special_ability_id) and not has_camera(flown):
		out.append(DeviceInputSource.Weapon.SPECIAL)
	return out


static func has_camera(flown: Aircraft) -> bool:
	return flown.definition.special_ability_id == Aircraft.RECON_CAMERA_ABILITY


func armed() -> DeviceInputSource.Weapon:
	var device: DeviceInputSource = _device()
	return device.armed if device != null else DeviceInputSource.Weapon.GUNS


## The armed weapon, or -1 when the pilot has a button for each (touch controls).
func armed_or_none() -> int:
	return int(armed()) if is_visible_in_tree() and _device() != null else -1


## Rounds or charges left of `weapon`; the guns never run out.
static func has_ammo(flown: Aircraft, weapon: DeviceInputSource.Weapon) -> bool:
	match weapon:
		DeviceInputSource.Weapon.SECOND:
			return second_left(flown) > 0
		DeviceInputSource.Weapon.SPECIAL:
			return flown.definition.special_ability_id != Aircraft.FLARES_ABILITY or flown.flare_charges > 0
	return true


## Arms the next weapon of the aircraft that has something left.
func switch_weapon() -> void:
	var device: DeviceInputSource = _device()
	if device == null:
		return
	var weapons: Array[DeviceInputSource.Weapon] = []
	for weapon: DeviceInputSource.Weapon in carried(aircraft):
		if has_ammo(aircraft, weapon) or weapon == device.armed:
			weapons.append(weapon)
	device.arm(weapons[(weapons.find(device.armed) + 1) % weapons.size()])
	refresh()


func _switch_assist() -> void:
	var device: DeviceInputSource = _device()
	if device != null and device.has_autopilot():
		device.switch_autopilot()
	elif SlimBuild.has_new_flight():
		FlightAssist.next_level(DeviceInputSource.is_mobile())
	else:
		FlightAssist.toggle(DeviceInputSource.is_mobile())


## Level of help of the segment physics, by hand with the position of the trim wheel.
func _level_text() -> String:
	var intent: ControlIntent = aircraft.last_intent
	if intent.assist:
		return tr(FlightAssist.LEVEL_NAMES[FlightAssist.ON])
	if not intent.by_hand:
		return tr(FlightAssist.LEVEL_NAMES[FlightAssist.OFF])
	return "%s %+d" % [tr(FlightAssist.LEVEL_NAMES[FlightAssist.BY_HAND]), roundi(intent.trim * 100.0)]


## What the autopilot holds, or that it is off, with the position of the trim wheel. Sounds when it begins or ends.
func _autopilot_text(airframe: AirframeDynamics) -> String:
	var held: Autopilot = airframe.held_flight() if airframe != null else null
	var is_flown: bool = held != null and held.is_on and not aircraft.is_destroyed()
	assist_switch.title_key = "HUD_AUTOPILOT"
	assist_switch.is_lit = is_flown
	if is_flown != _was_flown:
		_was_flown = is_flown
		UiSounds.play(UiSounds.TOGGLE if is_flown else UiSounds.BACK)
	if is_flown:
		var height: int = roundi(aircraft.flight.anchor_height / 10.0) * 10
		return tr("HUD_AUTOPILOT_HOLDS") % [roundi(held.course) % 360, height]
	var wheel: int = roundi(aircraft.last_intent.trim * 100.0)
	return tr("HUD_AUTOPILOT_OFF") if wheel == 0 else tr("HUD_AUTOPILOT_TRIM") % wheel


func refresh() -> void:
	var device: DeviceInputSource = _device()
	if device != null and not (carried(aircraft).has(device.armed) and has_ammo(aircraft, device.armed)):
		# The last round is gone, or the aircraft was swapped for one without that weapon.
		device.arm(DeviceInputSource.Weapon.GUNS)
	if device != null:
		device.has_camera = has_camera(aircraft)
	_refresh_camera()
	var helped: bool = aircraft.last_intent.assist
	# Without the assistant the autopilot still turns back at the edge of the area and ends a dive: say who is flying.
	var airframe: AirframeDynamics = aircraft.flight.airframe
	var rescues: bool = not helped and airframe != null and airframe.is_automatic and not aircraft.is_destroyed()
	var state: String = "HUD_ASSIST_RESCUE" if rescues else ("HUD_ASSIST_ON" if helped else "HUD_ASSIST_OFF")
	var text: String = tr(state)
	if SlimBuild.has_new_flight() and not rescues:
		text = _level_text()
	assist_switch.title_key = "HUD_ASSIST"
	assist_switch.is_lit = helped or rescues
	if not SlimBuild.has_flight_aids():
		text = _autopilot_text(airframe)
	assist_switch.show_choice(_picture("stick_knob"), text)
	view_switch.show_choice(_picture("icon_view"), tr(VIEW_TEXTS[FlightView.chosen()]))
	# A copy: `assign` below would write into the constant.
	var look: Array[String] = GUNS.duplicate()
	var left: String = HudAmmoPanel.counts_of(aircraft)[0]
	match armed():
		DeviceInputSource.Weapon.SECOND:
			look = _second_look()
			left = str(second_left(aircraft))
		DeviceInputSource.Weapon.SPECIAL:
			look.assign(TouchControls.SPECIALS[aircraft.definition.special_ability_id])
			var is_flares: bool = aircraft.definition.special_ability_id == Aircraft.FLARES_ABILITY
			left = str(aircraft.flare_charges) if is_flares else ""
	weapon_switch.show_choice(_picture(look[0]), ("%s %s" % [tr(look[1]), left]).strip_edges(), left == "0")
	if arms != null:
		arms.show_armed(_armed_entry())


## Entry of the weapon row that the fire button fires; "" when it is none of them.
func _armed_entry() -> StringName:
	match armed():
		DeviceInputSource.Weapon.GUNS:
			return &"weapon_mg"
		DeviceInputSource.Weapon.SPECIAL:
			return &"weapon_flares" if aircraft.definition.special_ability_id == Aircraft.FLARES_ABILITY else &""
	if aircraft.bomb_bay != null:
		return &"weapon_bomb"
	return &"weapon_missile_ir" if aircraft.missile_launcher != null else &""


## Scouts hold the key; the camera of other aircraft works by itself, only slower.
func _refresh_camera() -> void:
	photo_plate.has_key = has_camera(aircraft)
	var how: String = "HUD_PHOTO_HOLD" if photo_plate.has_key else "HUD_PHOTO_AUTO"
	photo_plate.show_choice(_picture("icon_camera"), tr(how))
	var wanted: bool = contacts != null and contacts.has_photo_points()
	if wanted != photo_plate.visible:
		photo_plate.visible = wanted
		resized_by_camera.emit()


func _second_look() -> Array[String]:
	if aircraft.bomb_bay != null:
		return TouchControls.BOMBS
	return TouchControls.MISSILES if aircraft.missile_launcher != null else TouchControls.DECOYS


## Bombs, missiles or decoys left; 0 without a second weapon.
static func second_left(flown: Aircraft) -> int:
	if flown.bomb_bay != null:
		return flown.bomb_bay.ammo_left
	if flown.missile_launcher != null:
		return flown.missile_launcher.ammo_left
	return flown.decoy_launcher.charges_left if flown.decoy_launcher != null else 0


func _device() -> DeviceInputSource:
	var flown: InputSource = source.call() if aircraft != null else null
	return flown as DeviceInputSource


func _picture(art: String) -> Texture2D:
	if not _pictures.has(art):
		_pictures[art] = UiFlightTheme.picture(art)
	return _pictures[art]


func _process(delta: float) -> void:
	_since += delta
	if aircraft == null or _since < 1.0 / RATE_HZ:
		return
	_since = 0.0
	refresh()


func _switch_view() -> void:
	FlightView.switch_from(FlightView.chosen())


func _on_setting_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section == &"controls" and key == &"flight_view" and aircraft != null:
		refresh()
