# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What a tutorial step asks the player to do with the flight controls (M8-19): a stick direction, a button or an
## end of the throttle lever. TouchControls shows it as a moving arrow or as rings of light.
class_name ControlHint
extends RefCounted

const PULSE_S: float = 0.9
const NO_BUTTON: int = -1

## Direction in which to move the stick, screen orientation; ZERO = none.
var stick: Vector2 = Vector2.ZERO
## TouchLayout.TouchButton to press, or NO_BUTTON.
var button: int = NO_BUTTON
## End of the lever: +1 fast, -1 slow, 0 = none.
var lever: int = 0

var _step: TutorialStepDef
var _band: AltitudeBand.Band = AltitudeBand.Band.MID


## Tutorial step to be done now; null outside tutorials and between steps.
static func step_of(runtimes: Array[ObjectiveRuntime]) -> TutorialStepDef:
	for runtime: ObjectiveRuntime in runtimes:
		if runtime.is_active() and runtime.current_step() != null:
			return runtime.current_step()
	return null


## Takes the hint of `step` (null = none) for a player in `band`. Returns true when it changed.
func set_step(step: TutorialStepDef, band: AltitudeBand.Band = AltitudeBand.Band.MID) -> bool:
	if step == _step and band == _band:
		return false
	_step = step
	_band = band
	stick = Vector2.ZERO
	button = NO_BUTTON
	lever = 0
	if step == null:
		return true
	match step.check:
		TutorialStepDef.Check.STEER_LEFT:
			stick = Vector2.LEFT
		TutorialStepDef.Check.STEER_RIGHT, TutorialStepDef.Check.BARREL_ROLL:
			stick = Vector2.RIGHT
		TutorialStepDef.Check.THROTTLE_UP:
			lever = 1
		TutorialStepDef.Check.THROTTLE_DOWN:
			lever = -1
		TutorialStepDef.Check.REACH_BAND:
			stick = _towards(step.band)
		TutorialStepDef.Check.LOOP:
			stick = Vector2.DOWN
		TutorialStepDef.Check.FIRE_PRIMARY:
			button = TouchLayout.TouchButton.FIRE
		TutorialStepDef.Check.DESTROY_GROUP:
			stick = Vector2.ZERO if step.any_band else _towards(step.band)
			if stick == Vector2.ZERO:
				button = TouchLayout.TouchButton.FIRE
	return true


## Stick direction that leads to `wanted`: pulled back (down) climbs, pushed forward (up) dives.
func _towards(wanted: AltitudeBand.Band) -> Vector2:
	return Vector2.DOWN * signf(float(wanted) - float(_band))


func is_active() -> bool:
	return stick != Vector2.ZERO or button != NO_BUTTON or lever != 0


## Brightness 1 .. 0 of the pulse at `time` seconds after the hint appeared; steady with "reduce flashes".
func pulse(time: float) -> float:
	if is_calm():
		return 0.6
	return 1.0 - fmod(time / PULSE_S, 1.0)


## True when the player asked for fewer flashes: hints stand still.
static func is_calm() -> bool:
	return Settings.get_value(&"accessibility", &"reduce_flashes")
