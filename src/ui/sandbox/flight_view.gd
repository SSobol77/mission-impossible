# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Which camera a flight uses (M8-21, M8-22): behind the aircraft on every device, unless the player chose another view.
## The third view, just above the cockpit (M8-90), exists where pilots fly the segment physics: the slim version on
## computers. The choice is the setting `controls/flight_view`.
class_name FlightView
extends RefCounted

const BEHIND: StringName = &"behind"
const ABOVE: StringName = &"above"
const PILOT: StringName = &"pilot"

const VIEWS: Dictionary[StringName, CameraRig.View] = {
	BEHIND: CameraRig.View.BEHIND,
	ABOVE: CameraRig.View.ABOVE,
	PILOT: CameraRig.View.PILOT,
}


## Settings a player may choose, in the order of the view key.
static func offered() -> Array[StringName]:
	var out: Array[StringName] = [BEHIND, ABOVE]
	if SlimBuild.has_new_flight():
		out.append(PILOT)
	return out


## Every other value, such as `auto` in the settings of an older version, stands for the view from behind.
static func resolve(setting: StringName) -> CameraRig.View:
	return VIEWS[setting] if offered().has(setting) else CameraRig.View.BEHIND


## The view the player has chosen.
static func chosen() -> CameraRig.View:
	var setting: StringName = Settings.get_value(&"controls", &"flight_view")
	return resolve(setting)


## The picture looks along the flight, with the horizon in it: every view but the one from above.
static func looks_ahead(view: CameraRig.View) -> bool:
	return view != CameraRig.View.ABOVE


## Setting that switches from `view` to the next one.
static func next(view: CameraRig.View) -> StringName:
	var views: Array[StringName] = offered()
	return views[(views.find(VIEWS.find_key(view)) + 1) % views.size()]


## Stores the next view as the player's choice; whoever owns a camera follows the setting.
static func switch_from(view: CameraRig.View) -> void:
	Settings.set_value(&"controls", &"flight_view", next(view))
