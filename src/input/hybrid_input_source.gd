# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Touch + gamepad input source for phones and tablets (M6-09).
##
## Wraps a TouchInputSource and a DeviceInputSource and polls the one that matches the active input
## device (`InputDevice.active`): the gamepad (and a keyboard, e.g. on a Chromebook) flies the
## aircraft while it is the last device used, otherwise the touch controls do. On every switch the
## source that becomes inactive is reset, so no held button or altitude edge leaks across devices.
## The touch controls hide themselves while a gamepad is active (TouchControls).
class_name HybridInputSource
extends InputSource

var touch: TouchInputSource
var device: DeviceInputSource

var _using_touch: bool = true


func _init(touch_state: TouchState, device_source: DeviceInputSource = null) -> void:
	touch = TouchInputSource.new(touch_state)
	device = device_source if device_source != null else DeviceInputSource.new()
	_using_touch = uses_touch(InputDevice.active)


## True when `kind` is driven by the touch controls.
static func uses_touch(kind: InputDevice.Kind) -> bool:
	return kind == InputDevice.Kind.TOUCH


## The source polled at the next tick.
func current() -> InputSource:
	return touch if _using_touch else device


func is_human() -> bool:
	return true


func poll(tick: int) -> ControlIntent:
	var want_touch: bool = uses_touch(InputDevice.active)
	if want_touch != _using_touch:
		current().reset()
		_using_touch = want_touch
	return current().poll(tick)


func follow_lever(lever: float) -> void:
	device.follow_lever(lever)


func reload_settings() -> void:
	touch.reload_settings()
	device.reload_settings()


func reset() -> void:
	touch.reset()
	device.reset()
