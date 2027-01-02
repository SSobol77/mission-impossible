# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Whether the flight assistant helps the pilot (M8-78, docs/06-controls-ux.md §1): the setting `controls/flight_assist`
## (`auto`, `on`, `manual`), a key that switches it in flight, and lessons of the training that ask for one of the two.
## The input sources of people write the answer into every `ControlIntent`.
class_name FlightAssist
extends RefCounted

enum Lesson { NONE, ON, OFF }

const AUTO: StringName = &"auto"
const ON: StringName = &"on"
const OFF: StringName = &"manual"
## Level of the segment physics without automatic trim and coordination (M8-83); every other flight reads it as OFF.
const BY_HAND: StringName = &"simulation"
## Names of the three levels (translation keys).
const LEVEL_NAMES: Dictionary[StringName, String] = {
	ON: "SET_LEVEL_ARCADE", OFF: "SET_LEVEL_ASSISTED", BY_HAND: "SET_LEVEL_SIMULATION"
}

## Set by the training while a step needs it; the setting stays as it is.
static var lesson: Lesson = Lesson.NONE


## `auto` helps on a touch screen; with keys, a joystick or a gamepad the pilot has the controls.
static func is_on(with_touch: bool) -> bool:
	if not SlimBuild.has_flight_aids():
		return false
	if lesson != Lesson.NONE:
		return lesson == Lesson.ON
	var setting: StringName = Settings.get_value(&"controls", &"flight_assist")
	return with_touch if setting == AUTO else setting == ON


## Automatic pull-up in front of the ground (`controls/ground_assist`, M8-36).
static func pulls_up() -> bool:
	var setting: bool = Settings.get_value(&"controls", &"ground_assist")
	return setting and SlimBuild.has_flight_aids()


## The pilot trims and coordinates too.
static func is_by_hand() -> bool:
	if not SlimBuild.has_flight_aids():
		return true
	var setting: StringName = Settings.get_value(&"controls", &"flight_assist")
	return lesson == Lesson.NONE and setting == BY_HAND and SlimBuild.has_new_flight()


## Next of the three levels: Arcade, Assisted, Simulation.
static func next_level(with_touch: bool) -> void:
	if not SlimBuild.has_flight_aids():
		return
	if lesson != Lesson.NONE:
		toggle(with_touch)
		return
	var next: StringName = OFF if is_on(with_touch) else (ON if is_by_hand() else BY_HAND)
	Settings.set_value(&"controls", &"flight_assist", next)


## Switches the assistant in flight and remembers the choice.
static func toggle(with_touch: bool) -> void:
	if not SlimBuild.has_flight_aids():
		return
	var next: bool = not is_on(with_touch)
	if lesson != Lesson.NONE:
		lesson = Lesson.ON if next else Lesson.OFF
		return
	Settings.set_value(&"controls", &"flight_assist", ON if next else OFF)
