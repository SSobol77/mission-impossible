# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What the pilot feels of an engine in the seat (M8-88): the surge when thrust comes or goes, and the moment at which
## the engine catches. For camera and sound; reads the `PowerPlant` and never changes it.
class_name EngineFeel
extends RefCounted

## Time in which the body feels a new push, and in which it gets used to it.
const FELT_S: float = 0.08
const USED_S: float = 1.1
const MOST_SURGE: float = 0.6
## A long pause between two pictures is no push.
const LONGEST_STEP_S: float = 0.25

## Push that is new to the pilot, in multiples of the weight: positive = pressed into the seat.
var surge: float = 0.0
## True in the update in which the engine caught.
var has_caught: bool = false

var _felt: float = 0.0
var _used: float = 0.0
var _was_running: bool = true
var _is_new: bool = true


## `weight` = weight of the aircraft, N.
func update(plant: PowerPlant, weight: float, delta: float) -> void:
	var push: float = plant.thrust / maxf(weight, 1.0)
	var is_running: bool = plant.is_running()
	if _is_new:
		_is_new = false
		_felt = push
		_used = push
		_was_running = is_running
	var h: float = minf(delta, LONGEST_STEP_S)
	_felt = lerpf(_felt, push, 1.0 - exp(-h / FELT_S))
	_used = lerpf(_used, push, 1.0 - exp(-h / USED_S))
	surge = clampf(_felt - _used, -MOST_SURGE, MOST_SURGE)
	has_caught = is_running and not _was_running
	_was_running = is_running


func reset() -> void:
	surge = 0.0
	has_caught = false
	_is_new = true
