# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The two switches at the lower right of a computer screen (M8-41): the camera view, and the weapon that the fire
## button fires (`DeviceInputSource.armed`). The buttons of the second weapon and of the special keep working as before.
class_name PilotSwitches
extends Control

const GAP: float = 10.0
const RATE_HZ: float = 10.0
const GUNS: Array[String] = ["icon_bullet", "HUD_GUNS"]

var aircraft: Aircraft
## Returns the input source that flies the aircraft; the default asks the aircraft.
var source: Callable = func() -> InputSource: return aircraft.input_source
var view_switch: PilotSwitch = PilotSwitch.new(InputActions.VIEW, "TOUCH_VIEW")
var weapon_switch: PilotSwitch = PilotSwitch.new(InputActions.WEAPON, "HUD_WEAPON")

var _pictures: Dictionary[String, Texture2D] = {}
var _since: float = 1.0


func _init() -> void:
	name = "Switches"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view_switch)
	add_child(weapon_switch)
	view_switch.switched.connect(_switch_view)
	weapon_switch.switched.connect(switch_weapon)


func _ready() -> void:
	Settings.settings_changed.connect(_on_setting_changed)


## One above the other, or side by side over `width` units.
func arrange(stacked: bool, width: float) -> void:
	var half: float = (width - GAP) * 0.5
	var part: Vector2 = Vector2(width if stacked else half, PilotSwitch.FULL.y)
	view_switch.size = part
	weapon_switch.size = part
	weapon_switch.position = Vector2.ZERO
	view_switch.position = Vector2(0.0, part.y + GAP) if stacked else Vector2(half + GAP, 0.0)
	size = Vector2(width, part.y * 2.0 + GAP if stacked else part.y)


## Weapons the aircraft carries, in the order of the switch.
static func carried(flown: Aircraft) -> Array[DeviceInputSource.Weapon]:
	var out: Array[DeviceInputSource.Weapon] = [DeviceInputSource.Weapon.GUNS]
	if flown.bomb_bay != null or flown.missile_launcher != null or flown.decoy_launcher != null:
		out.append(DeviceInputSource.Weapon.SECOND)
	if TouchControls.SPECIALS.has(flown.definition.special_ability_id):
		out.append(DeviceInputSource.Weapon.SPECIAL)
	return out


func armed() -> DeviceInputSource.Weapon:
	var device: DeviceInputSource = _device()
	return device.armed if device != null else DeviceInputSource.Weapon.GUNS


## Arms the next weapon the aircraft carries.
func switch_weapon() -> void:
	var device: DeviceInputSource = _device()
	if device == null:
		return
	var weapons: Array[DeviceInputSource.Weapon] = carried(aircraft)
	device.arm(weapons[(weapons.find(device.armed) + 1) % weapons.size()])
	refresh()


func refresh() -> void:
	var device: DeviceInputSource = _device()
	if device != null and not carried(aircraft).has(device.armed):
		# The aircraft was swapped for one without that weapon.
		device.arm(DeviceInputSource.Weapon.GUNS)
	var behind: bool = FlightView.chosen() == CameraRig.View.BEHIND
	view_switch.show_choice(_picture("icon_view"), tr("HUD_VIEW_BEHIND" if behind else "HUD_VIEW_ABOVE"))
	var look: Array[String] = GUNS
	var left: String = HudAmmoPanel.counts_of(aircraft)[0]
	match armed():
		DeviceInputSource.Weapon.SECOND:
			look = _second_look()
			left = str(_second_left())
		DeviceInputSource.Weapon.SPECIAL:
			look.assign(TouchControls.SPECIALS[aircraft.definition.special_ability_id])
			var is_flares: bool = aircraft.definition.special_ability_id == Aircraft.FLARES_ABILITY
			left = str(aircraft.flare_charges) if is_flares else ""
	weapon_switch.show_choice(_picture(look[0]), ("%s %s" % [tr(look[1]), left]).strip_edges(), left == "0")


func _second_look() -> Array[String]:
	if aircraft.bomb_bay != null:
		return TouchControls.BOMBS
	return TouchControls.MISSILES if aircraft.missile_launcher != null else TouchControls.DECOYS


func _second_left() -> int:
	if aircraft.bomb_bay != null:
		return aircraft.bomb_bay.ammo_left
	if aircraft.missile_launcher != null:
		return aircraft.missile_launcher.ammo_left
	return aircraft.decoy_launcher.charges_left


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
