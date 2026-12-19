# SPDX-License-Identifier: GPL-2.0-only
## Touch input source: turns the TouchState into one ControlIntent per physics tick.
##
## Stick x -> turn, stick up -> throttle up (screen y is inverted). The radial dead zone comes
## from Settings `controls/stick_dead_zone`; the curve is linear (a floating stick already gives
## fine control). Altitude buttons are edge-triggered like on the other devices.
class_name TouchInputSource
extends InputSource

var state: TouchState
## Hold-to-toggle latch for fire and special (M7-09).
var hold_toggle: HoldToggle = HoldToggle.new()
var dead_zone: float = 0.12

var _up_was_pressed: bool = false
var _down_was_pressed: bool = false


func _init(touch_state: TouchState) -> void:
	state = touch_state
	reload_settings()


func reload_settings() -> void:
	var zone: float = Settings.get_value(&"controls", &"stick_dead_zone")
	dead_zone = clampf(zone, 0.0, 0.9)


func poll(_tick: int) -> ControlIntent:
	var intent: ControlIntent = ControlIntent.new()
	var stick: Vector2 = Vector2(state.stick_vector.x, -state.stick_vector.y)
	intent.steer = DeviceInputSource.shape_stick(stick, dead_zone, 1.0)
	intent.fire_primary = state.is_pressed(TouchLayout.TouchButton.FIRE)
	intent.fire_secondary = state.is_pressed(TouchLayout.TouchButton.SECONDARY)
	intent.special = state.is_pressed(TouchLayout.TouchButton.SPECIAL)
	hold_toggle.sync_setting()
	hold_toggle.apply(intent)
	var up: bool = state.is_pressed(TouchLayout.TouchButton.ALTITUDE_UP)
	var down: bool = state.is_pressed(TouchLayout.TouchButton.ALTITUDE_DOWN)
	if up and not _up_was_pressed and not down:
		intent.altitude_request = 1
	elif down and not _down_was_pressed and not up:
		intent.altitude_request = -1
	_up_was_pressed = up
	_down_was_pressed = down
	return intent.sanitize()


func reset() -> void:
	_up_was_pressed = false
	_down_was_pressed = false
	state.release_all()
	hold_toggle.reset()
