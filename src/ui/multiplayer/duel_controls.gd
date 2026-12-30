# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The player's controls in a duel. While a menu lies over the match the aircraft gets a neutral
## intent, because a network match cannot pause.
class_name DuelControls
extends InputSource

var inner: InputSource
var enabled: bool = true:
	set(value):
		if enabled != value:
			enabled = value
			inner.reset()


func _init(p_inner: InputSource) -> void:
	inner = p_inner


func replace(source: InputSource) -> void:
	inner.reset()
	inner = source


func poll(tick: int) -> ControlIntent:
	return inner.poll(tick) if enabled else ControlIntent.neutral()


func is_human() -> bool:
	return inner.is_human()


func follow_lever(lever: float) -> void:
	inner.follow_lever(lever)


func reset() -> void:
	inner.reset()
