# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Keyboard/mouse + gamepad input source (docs/06-controls-ux.md §1).
##
## Reads the InputMap actions from `InputActions`, applies a radial dead zone and a power
## response curve (both from Settings, `controls/gamepad_*`) to the stick vector, and to the
## elevator axis. With the flight assistant off (`FlightAssist`) they are ailerons and elevator, and the mouse, which
## points where to fly, brings the assistant back while it steers (the slim version has none: there it is a stick with a
## spring). Keyboard keys give full deflection, unaffected
## by the curve. Gamepads are hot-pluggable: bindings use all devices, and connection changes are
## reported through `devices_changed` and EventLog. The lever of a flight stick and the mouse (`MouseStick`) fly while
## keys and sticks are at rest (M8-24). `StickSmoother` turns every jump of the stick into a movement (M8-72).
class_name DeviceInputSource
extends InputSource

signal devices_changed(connected: PackedInt32Array)

## What FIRE_PRIMARY fires (M8-41): the guns, the second weapon or the special of the aircraft.
enum Weapon { GUNS = 0, SECOND = 1, SPECIAL = 2 }

## Hold-to-toggle latch for fire and special (M7-09).
var hold_toggle: HoldToggle = HoldToggle.new()
## Fed by `FlightPointer`; without it (duel lobby, tests) the mouse stays at rest.
var mouse: MouseStick = MouseStick.new()
## Moved by the keys + and - and by the mouse wheel.
var lever: ThrustLever = ThrustLever.new()
## The aircraft flown carries a recon camera, which PHOTO works (set by the owner of the source).
var has_camera: bool = false
## Switched by the key ASSIST where there is no assistant to switch (M8-89).
var autopilot: AutopilotSwitch = AutopilotSwitch.new()
var dead_zone: float = 0.15
var armed: Weapon = Weapon.GUNS
var response_exponent: float = 1.5

var _with_lever: bool = true
## Lever as the autopilot left it, and position of the lever of a flight stick: a change is the pilot's hand.
var _lever_seen: float = 0.0
var _notch_seen: float = 0.0
var _assist_was_pressed: bool = false
var _target_was_pressed: bool = false
var _engine_was_pressed: bool = false
## The weapon was changed with the trigger held: nothing fires before it is released.
var _trigger_waits: bool = false
var _smoother: StickSmoother = StickSmoother.new()
## Axes of the segment physics (M8-83); null = the ones of the other flight.
var _pilot: PilotStick = PilotStick.new() if SlimBuild.has_new_flight() else null


func _init() -> void:
	InputActions.install()
	reload_settings()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	if not Settings.settings_changed.is_connected(_on_setting_changed):
		Settings.settings_changed.connect(_on_setting_changed)


## Re-reads dead zone and curve (call after the user changes controls settings).
func reload_settings() -> void:
	var zone: float = Settings.get_value(&"controls", &"gamepad_dead_zone")
	var exponent: float = Settings.get_value(&"controls", &"gamepad_response_exponent")
	dead_zone = clampf(zone, 0.0, 0.9)
	response_exponent = clampf(exponent, 0.5, 4.0)
	mouse.enabled = Settings.get_value(&"controls", &"mouse_flight")
	mouse.sensitivity = Settings.get_value(&"controls", &"mouse_sensitivity")
	mouse.inverted = Settings.get_value(&"controls", &"mouse_inverted")
	mouse.springs = not SlimBuild.has_flight_aids()
	lever.is_brisk = SlimBuild.has_new_flight()
	_with_lever = Settings.get_value(&"controls", &"joystick")
	if not mouse.enabled:
		mouse.reset()
	InputActions.bind_devices()


func is_human() -> bool:
	return true


func poll(_tick: int) -> ControlIntent:
	var intent: ControlIntent = ControlIntent.new()
	var raw: Vector2 = Vector2(
		(
			Input.get_action_raw_strength(InputActions.STEER_RIGHT)
			- Input.get_action_raw_strength(InputActions.STEER_LEFT)
		),
		(
			Input.get_action_raw_strength(InputActions.THROTTLE_UP)
			- Input.get_action_raw_strength(InputActions.THROTTLE_DOWN)
		)
	)
	intent.steer = shape_stick(raw, dead_zone, response_exponent)
	intent.fire_primary = Input.is_action_pressed(InputActions.FIRE_PRIMARY)
	intent.fire_secondary = Input.is_action_pressed(InputActions.FIRE_SECONDARY)
	intent.special = Input.is_action_pressed(InputActions.SPECIAL)
	_apply_armed(intent)
	intent.special = intent.special or (has_camera and Input.is_action_pressed(InputActions.PHOTO))
	hold_toggle.sync_setting()
	hold_toggle.apply(intent)
	var pull: float = (
		Input.get_action_raw_strength(InputActions.ALTITUDE_UP)
		- Input.get_action_raw_strength(InputActions.ALTITUDE_DOWN)
	)
	intent.pitch = shape_stick(Vector2(0.0, pull), dead_zone, response_exponent).y
	intent.yaw = Input.get_axis(InputActions.RUDDER_LEFT, InputActions.RUDDER_RIGHT)
	_read_switches(intent)
	_add_lever(intent, raw.y)
	if _pilot != null:
		_pilot.apply(intent, 1.0 / Engine.physics_ticks_per_second)
		_add_mouse(intent)
		autopilot.apply(intent, _moves_lever(raw.y))
		return intent.sanitize()
	_add_mouse(intent)
	_smoother.sync_setting()
	_smoother.apply(intent)
	return intent.sanitize()


## Keys that count once per press.
func _read_switches(intent: ControlIntent) -> void:
	var assist: bool = Input.is_action_pressed(InputActions.ASSIST)
	if assist and not _assist_was_pressed:
		if has_autopilot():
			switch_autopilot()
		elif _pilot != null:
			FlightAssist.next_level(is_mobile())
		else:
			FlightAssist.toggle(is_mobile())
	_assist_was_pressed = assist
	intent.assist = FlightAssist.is_on(is_mobile())
	intent.by_hand = _pilot != null and FlightAssist.is_by_hand()
	var target: bool = Input.is_action_pressed(InputActions.NEXT_TARGET)
	intent.next_target = target and not _target_was_pressed
	_target_was_pressed = target
	var engine: bool = _pilot != null and Input.is_action_pressed(InputActions.ENGINE)
	intent.engine_switch = engine and not _engine_was_pressed
	_engine_was_pressed = engine


## True where the key of the assistant switches the autopilot: with the segment physics, as long as it has no helpers.
func has_autopilot() -> bool:
	return _pilot != null and not SlimBuild.has_flight_aids()


func switch_autopilot() -> void:
	autopilot.toggle()
	mouse.rest()
	_lever_seen = lever.value
	_notch_seen = _notch()


func follow_lever(position: float) -> void:
	if not autopilot.is_on or _notch() != 0.0:
		return
	lever.value = position
	_lever_seen = position


func _notch() -> float:
	return JoystickLayout.throttle() if _with_lever else 0.0


## True when the pilot moved an engine lever of any kind since the last tick.
func _moves_lever(throttle: float) -> bool:
	if not autopilot.is_on:
		return false
	if _notch() != _notch_seen:
		# The real lever counts again, not the one of the keys.
		lever.reset()
		return true
	return absf(throttle) > dead_zone or lever.value != _lever_seen


## Phones and tablets keep the assistant when a gamepad is connected to them.
static func is_mobile() -> bool:
	return OS.has_feature("mobile")


## Chooses what FIRE_PRIMARY fires. A held trigger has to be released first, so that a change never fires by itself.
func arm(weapon: Weapon) -> void:
	if weapon == armed:
		return
	armed = weapon
	_trigger_waits = true
	hold_toggle.reset()


func _apply_armed(intent: ControlIntent) -> void:
	var trigger: bool = intent.fire_primary
	if not trigger:
		_trigger_waits = false
	trigger = trigger and not _trigger_waits
	intent.fire_primary = trigger and armed == Weapon.GUNS
	intent.fire_secondary = intent.fire_secondary or (trigger and armed == Weapon.SECOND)
	intent.special = intent.special or (trigger and armed == Weapon.SPECIAL)


## The lever of the keys and the mouse wheel counts unless it stands at cruise; then the lever of a flight stick does. A
## spring-loaded stick or hat that asks for another speed takes over and returns to cruise.
func _add_lever(intent: ControlIntent, throttle: float) -> void:
	if absf(throttle) > dead_zone:
		lever.reset()
		return
	var more: int = int(Input.is_action_pressed(InputActions.THRUST_MORE))
	var less: int = int(Input.is_action_pressed(InputActions.THRUST_LESS))
	lever.drive(more - less, 1.0 / Engine.physics_ticks_per_second)
	intent.steer.y = JoystickLayout.throttle() if _with_lever else 0.0
	if not is_zero_approx(lever.value):
		intent.steer.y = lever.value


func _add_mouse(intent: ControlIntent) -> void:
	var has_aids: bool = SlimBuild.has_flight_aids()
	mouse.springs = not has_aids
	var is_light: bool = not autopilot.is_on if mouse.springs else intent.assist
	mouse.wake = MouseStick.WAKE if is_light else MouseStick.WAKE_MANUAL
	mouse.follow(1.0 / Engine.physics_ticks_per_second)
	if intent.steer.x != 0.0 or intent.pitch != 0.0:
		mouse.rest()
		return
	var pull: Vector2 = mouse.deflection()
	intent.steer.x = pull.x
	intent.pitch = ControlIntent.pull_by_hand(pull.y, intent.yaw) if intent.by_hand else pull.y
	# The mouse is the stick itself when there are no helpers (M8-85).
	var calls_assistant: bool = has_aids and FlightAssist.lesson != FlightAssist.Lesson.OFF
	intent.assist = intent.assist or (mouse.is_active and calls_assistant)


func reset() -> void:
	_assist_was_pressed = false
	_target_was_pressed = false
	_engine_was_pressed = false
	_smoother.reset()
	if _pilot != null:
		_pilot.reset()
	hold_toggle.reset()
	autopilot.release()
	lever.reset()
	mouse.reset()


## Currently connected gamepad device ids.
static func connected_gamepads() -> PackedInt32Array:
	return PackedInt32Array(Input.get_connected_joypads())


## Radial dead zone with rescaling, then a power curve on the magnitude (direction preserved).
## Components are clamped to [-1, 1] rather than the length to 1, so two keys held together
## (e.g. left + up, raw length 1.41) still give full turn and full throttle.
static func shape_stick(raw: Vector2, zone: float, exponent: float) -> Vector2:
	var length: float = raw.length()
	if length <= zone or length <= 0.0:
		return Vector2.ZERO
	var clamped: float = minf(length, 1.0)
	var shaped: float = pow((clamped - zone) / (1.0 - zone), exponent)
	var out: Vector2 = raw * (shaped / clamped)
	return Vector2(clampf(out.x, -1.0, 1.0), clampf(out.y, -1.0, 1.0))


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	EventLog.record(
		&"input", {"event": "joypad", "device": device, "connected": connected, "name": Input.get_joy_name(device)}
	)
	InputActions.bind_devices()
	reset()
	devices_changed.emit(connected_gamepads())


func _on_setting_changed(section: StringName, key: StringName, _value: Variant) -> void:
	var name: String = String(key)
	if section == &"controls" and (name.begins_with("joystick") or name.begins_with("mouse")):
		reload_settings()
