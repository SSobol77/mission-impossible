# SPDX-License-Identifier: GPL-2.0-only
## Keyboard/mouse + gamepad input source (docs/06-controls-ux.md §1).
##
## Reads the InputMap actions from `InputActions`, applies a radial dead zone and a power
## response curve (both from Settings, `controls/gamepad_*`) to the stick vector, and turns the
## altitude buttons into edge-triggered requests. Keyboard keys give full deflection, unaffected
## by the curve. Gamepads are hot-pluggable: bindings use all devices, and connection changes are
## reported through `devices_changed` and EventLog.
class_name DeviceInputSource
extends InputSource

signal devices_changed(connected: PackedInt32Array)

## Hold-to-toggle latch for fire and special (M7-09).
var hold_toggle: HoldToggle = HoldToggle.new()
var dead_zone: float = 0.15
var response_exponent: float = 1.5

var _altitude_up_was_pressed: bool = false
var _altitude_down_was_pressed: bool = false


func _init() -> void:
	InputActions.install()
	reload_settings()
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)


## Re-reads dead zone and curve (call after the user changes controls settings).
func reload_settings() -> void:
	var zone: float = Settings.get_value(&"controls", &"gamepad_dead_zone")
	var exponent: float = Settings.get_value(&"controls", &"gamepad_response_exponent")
	dead_zone = clampf(zone, 0.0, 0.9)
	response_exponent = clampf(exponent, 0.5, 4.0)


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
	hold_toggle.sync_setting()
	hold_toggle.apply(intent)
	var up: bool = Input.is_action_pressed(InputActions.ALTITUDE_UP)
	var down: bool = Input.is_action_pressed(InputActions.ALTITUDE_DOWN)
	if up and not _altitude_up_was_pressed and not down:
		intent.altitude_request = 1
	elif down and not _altitude_down_was_pressed and not up:
		intent.altitude_request = -1
	_altitude_up_was_pressed = up
	_altitude_down_was_pressed = down
	return intent.sanitize()


func reset() -> void:
	_altitude_up_was_pressed = false
	_altitude_down_was_pressed = false
	hold_toggle.reset()


## Currently connected gamepad device ids.
static func connected_gamepads() -> PackedInt32Array:
	return PackedInt32Array(Input.get_connected_joypads())


## Radial dead zone with rescaling, then a power curve on the magnitude (direction preserved).
## Components are clamped to [-1, 1] rather than the length to 1, so two keys held together
## (e.g. W + A, raw length 1.41) still give full turn and full throttle.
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
	reset()
	devices_changed.emit(connected_gamepads())
