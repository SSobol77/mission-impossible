# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Runtime state of one trigger: fires when its conditions hold and it is armed, at most
## `max_fires` times; after firing it re-arms only once the conditions stop holding (edge).
class_name TriggerRuntime
extends RefCounted

var def: TriggerDef
var fires: int = 0
var armed: bool = true
var enabled: bool = true


func _init(p_def: TriggerDef) -> void:
	def = p_def
	enabled = p_def.enabled_at_start


func exhausted() -> bool:
	return fires >= def.max_fires


## Advances the edge detector with this tick's condition value; true when the trigger fires now.
func update(holds: bool) -> bool:
	if not enabled or exhausted():
		return false
	if not holds:
		armed = true
		return false
	if not armed:
		return false
	armed = false
	fires += 1
	return true
