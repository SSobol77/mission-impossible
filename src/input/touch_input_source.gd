# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Touch input source: turns the TouchState into one ControlIntent per physics tick.
##
## The stick flies like a fighter's: x -> turn, pulled back (down) -> climb, pushed forward (up) -> dive,
## released -> hold the height (M8-11). The radial dead zone comes from Settings
## `controls/stick_dead_zone`; the curve is linear. Climb and dive have a wider dead zone of their own,
## because a thumb that turns never moves exactly sideways. The lever sets the throttle. A
## flick and a second push back or sideways fly a loop or a barrel roll (`ManoeuvreStick`).
class_name TouchInputSource
extends InputSource

## Share of the stick's vertical travel that does not climb or dive.
const PITCH_DEAD_ZONE: float = 0.3

var state: TouchState
## Hold-to-toggle latch for fire and special (M7-09).
var hold_toggle: HoldToggle = HoldToggle.new()
var dead_zone: float = 0.12

var _manoeuvres: ManoeuvreStick = ManoeuvreStick.new()
var _smoother: StickSmoother = StickSmoother.new()


func _init(touch_state: TouchState) -> void:
	state = touch_state
	reload_settings()


func reload_settings() -> void:
	var zone: float = Settings.get_value(&"controls", &"stick_dead_zone")
	dead_zone = clampf(zone, 0.0, 0.9)


func is_human() -> bool:
	return true


func poll(_tick: int) -> ControlIntent:
	var intent: ControlIntent = ControlIntent.new()
	# Screen y points down, which is the direction of pulling the stick back.
	var stick: Vector2 = DeviceInputSource.shape_stick(state.stick_vector, dead_zone, 1.0)
	intent.steer = Vector2(stick.x, float(state.throttle))
	intent.pitch = pitch_of(stick.y)
	intent.fire_primary = state.take_press(TouchLayout.TouchButton.FIRE)
	intent.fire_secondary = state.take_press(TouchLayout.TouchButton.SECONDARY)
	intent.special = state.take_press(TouchLayout.TouchButton.SPECIAL)
	hold_toggle.sync_setting()
	hold_toggle.apply(intent)
	_manoeuvres.apply(intent)
	_smoother.sync_setting()
	_smoother.apply(intent)
	return intent.sanitize()


## Elevator (+1 climb .. -1 dive) for the stick's vertical deflection `y` (+1 = pulled back).
static func pitch_of(y: float) -> float:
	return signf(y) * maxf(absf(y) - PITCH_DEAD_ZONE, 0.0) / (1.0 - PITCH_DEAD_ZONE)


func reset() -> void:
	_manoeuvres.reset()
	_smoother.reset()
	state.release_all()
	state.throttle = 0
	hold_toggle.reset()
