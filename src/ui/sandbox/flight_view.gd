# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Which camera a flight uses (M8-21): the player's setting, or in `auto` the view behind the aircraft in training
## flights and on computers, and the view from above in missions with touch controls, whose thumbs need the ground.
class_name FlightView
extends RefCounted

const AUTO: StringName = &"auto"
const BEHIND: StringName = &"behind"
const ABOVE: StringName = &"above"


static func resolve(setting: StringName, training: bool, touch: bool) -> CameraRig.View:
	match setting:
		BEHIND:
			return CameraRig.View.BEHIND
		ABOVE:
			return CameraRig.View.ABOVE
	return CameraRig.View.BEHIND if training or not touch else CameraRig.View.ABOVE


## Setting that switches away from `view`.
static func other(view: CameraRig.View) -> StringName:
	return ABOVE if view == CameraRig.View.BEHIND else BEHIND
