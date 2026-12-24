# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Which camera a flight uses (M8-21, M8-22): behind the aircraft on every device, unless the player chose the view
## from above. The choice is the setting `controls/flight_view`.
class_name FlightView
extends RefCounted

const BEHIND: StringName = &"behind"
const ABOVE: StringName = &"above"


## Every other value, such as `auto` in the settings of an older version, stands for the view from behind.
static func resolve(setting: StringName) -> CameraRig.View:
	return CameraRig.View.ABOVE if setting == ABOVE else CameraRig.View.BEHIND


## The view the player has chosen.
static func chosen() -> CameraRig.View:
	var setting: StringName = Settings.get_value(&"controls", &"flight_view")
	return resolve(setting)


## Setting that switches away from `view`.
static func other(view: CameraRig.View) -> StringName:
	return ABOVE if view == CameraRig.View.BEHIND else BEHIND


## Stores the other view as the player's choice; whoever owns a camera follows the setting.
static func switch_from(view: CameraRig.View) -> void:
	Settings.set_value(&"controls", &"flight_view", other(view))
