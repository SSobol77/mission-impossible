# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Active input device (keyboard/mouse, gamepad, touch) for device-specific prompts (M3-08).
##
## UI layers feed every input event to `observe()`; the device of the last meaningful event becomes
## `active`. Ignored as noise: mouse events emulated from touch, small stick/trigger movement and
## key releases. `prompt(key)` resolves a translation key to its device variant
## (`<key>_KEY`, `<key>_PAD`, `<key>_TOUCH`) when the translation table has it, else to `key`.
## Gameplay never reads this: it selects presentation text and, on mobile, which input source
## (touch or gamepad) produces the intent (HybridInputSource, M6-09); replays record intents.
class_name InputDevice
extends RefCounted

enum Kind { KEYBOARD_MOUSE = 0, GAMEPAD = 1, TOUCH = 2 }

## Stick deflection that counts as gamepad use (filters drift).
const AXIS_THRESHOLD: float = 0.5
const SUFFIXES: PackedStringArray = ["_KEY", "_PAD", "_TOUCH"]

static var active: Kind = default_kind()


## Touch on phones and tablets, keyboard and mouse elsewhere, until the first input arrives.
static func default_kind() -> Kind:
	return Kind.TOUCH if OS.has_feature("mobile") else Kind.KEYBOARD_MOUSE


## Device kind of `event`, or -1 when the event says nothing about the device in use.
static func kind_of(event: InputEvent) -> int:
	var kind: int = -1
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		kind = Kind.TOUCH
	elif event is InputEventJoypadButton:
		kind = Kind.GAMEPAD if (event as InputEventJoypadButton).pressed else -1
	elif event is InputEventJoypadMotion:
		var deflection: float = absf((event as InputEventJoypadMotion).axis_value)
		kind = Kind.GAMEPAD if deflection >= AXIS_THRESHOLD else -1
	elif event is InputEventKey:
		kind = Kind.KEYBOARD_MOUSE if (event as InputEventKey).pressed else -1
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		# Touch screens also produce emulated mouse events; those do not switch to the mouse.
		kind = Kind.KEYBOARD_MOUSE if (event as InputEventMouseButton).pressed else -1
	return kind


## Updates `active` from `event`; returns true when the active device changed.
static func observe(event: InputEvent) -> bool:
	var kind: int = kind_of(event)
	if kind < 0 or kind == active:
		return false
	active = kind as Kind
	return true


## Translated text of `key` for the `kind` device (default: the active one), falling back to `key`.
static func prompt(key: StringName, kind: int = -1) -> String:
	var device: int = active if kind < 0 else kind
	var variant: String = String(key) + SUFFIXES[device]
	var text: String = TranslationServer.translate(variant)
	if text != variant:
		return text
	return TranslationServer.translate(key)
