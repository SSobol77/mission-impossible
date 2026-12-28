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

## Set by the training while a step needs it; the setting stays as it is.
static var lesson: Lesson = Lesson.NONE


## `auto` helps on a touch screen; with keys, a joystick or a gamepad the pilot has the controls.
static func is_on(with_touch: bool) -> bool:
	if lesson != Lesson.NONE:
		return lesson == Lesson.ON
	var setting: StringName = Settings.get_value(&"controls", &"flight_assist")
	return with_touch if setting == AUTO else setting == ON


## Switches the assistant in flight and remembers the choice.
static func toggle(with_touch: bool) -> void:
	var next: bool = not is_on(with_touch)
	if lesson != Lesson.NONE:
		lesson = Lesson.ON if next else Lesson.OFF
		return
	Settings.set_value(&"controls", &"flight_assist", ON if next else OFF)
