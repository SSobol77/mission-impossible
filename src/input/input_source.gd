# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Abstract producer of `ControlIntent`, polled exactly once per physics tick.
##
## Implementations: NullInputSource, ReplayInputSource, DeviceInputSource (keyboard/gamepad),
## TouchInputSource, and AI pilot controllers. Because every source implements this interface,
## AI, replays and tests drive the same flight code as the player.
## Contract: `poll` returns a fresh, sanitized intent owned by the caller; it must not block and
## must not mutate gameplay state.
class_name InputSource
extends RefCounted


## Returns the intent for physics tick `tick` (monotonic, starting at 0 for the mission).
func poll(_tick: int) -> ControlIntent:
	push_error("InputSource.poll() is abstract; %s must override it" % get_script().resource_path)
	return ControlIntent.neutral()


## True when a person flies: then the aircraft can hit the ground and buildings (M8-36), unless the player switched
## the automatic pull-up on. AI, replays and scripted flights keep clear by themselves.
func is_human() -> bool:
	return false


## The autopilot moved the engine lever to `lever` (-1 .. 1): when the pilot takes over, the engine keeps its power.
func follow_lever(_lever: float) -> void:
	pass


## Called when the source becomes inactive (e.g. pause, device switch). Default: nothing.
func reset() -> void:
	pass
