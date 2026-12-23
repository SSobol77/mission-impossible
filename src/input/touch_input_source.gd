# SPDX-License-Identifier: GPL-2.0-only
## Touch input source: turns the TouchState into one ControlIntent per physics tick.
##
## Stick x -> turn, stick up -> throttle up (screen y is inverted). The radial dead zone comes
## from Settings `controls/stick_dead_zone`; the curve is linear (a floating stick already gives
## fine control). Holding an altitude button is full climb or dive;
## two quick taps on the climb button fly a loop.
class_name TouchInputSource
extends InputSource

## Longest time from the first to the second tap of a loop, in physics ticks (0.3 s).
const DOUBLE_TAP_TICKS: int = 18

var state: TouchState
## Hold-to-toggle latch for fire and special (M7-09).
var hold_toggle: HoldToggle = HoldToggle.new()
var dead_zone: float = 0.12

var _up_was_pressed: bool = false
var _ticks_since_tap: int = DOUBLE_TAP_TICKS + 1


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
	intent.pitch = float(up) - float(down)
	_ticks_since_tap += 1
	if up and not _up_was_pressed:
		intent.loop = _ticks_since_tap <= DOUBLE_TAP_TICKS
		_ticks_since_tap = DOUBLE_TAP_TICKS + 1 if intent.loop else 0
	_up_was_pressed = up
	return intent.sanitize()


func reset() -> void:
	_up_was_pressed = false
	_ticks_since_tap = DOUBLE_TAP_TICKS + 1
	state.release_all()
	hold_toggle.reset()
