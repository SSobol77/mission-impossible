# SPDX-License-Identifier: GPL-2.0-only
## Particle budget shared by all pooled bursts (docs/assets/12 §0: <= 2,000 visible particles on MEDIUM).
##
## Every burst is accounted with its full particle count for its whole lifetime (upper bound of what
## can be visible). `try_reserve` refuses a burst that would exceed the hard cap; cosmetic bursts
## (`essential == false`, e.g. hit sparks) are refused already above `soft_ratio` of the cap, so
## explosions keep headroom. Time is presentation time supplied by the caller.
class_name FxBudget
extends RefCounted

var max_particles: int
var soft_ratio: float
var dropped: int = 0
var peak: int = 0

## Particles of continuous emitters (damage smoke/fire) currently running.
var held: int = 0

var _ends: PackedFloat64Array = PackedFloat64Array()
var _amounts: PackedInt32Array = PackedInt32Array()


func _init(p_max_particles: int = 2000, p_soft_ratio: float = 0.75) -> void:
	max_particles = p_max_particles
	soft_ratio = p_soft_ratio


## Particles of bursts still alive at `now` (seconds).
func live(now: float) -> int:
	var total: int = held
	var i: int = 0
	while i < _ends.size():
		if _ends[i] <= now:
			_ends.remove_at(i)
			_amounts.remove_at(i)
			continue
		total += _amounts[i]
		i += 1
	return total


func try_reserve(amount: int, lifetime: float, now: float, essential: bool) -> bool:
	var cap: int = max_particles if essential else floori(max_particles * soft_ratio)
	var current: int = live(now)
	if current + amount > cap:
		dropped += 1
		return false
	_ends.append(now + lifetime)
	_amounts.append(amount)
	peak = maxi(peak, current + amount)
	return true


## Reserves `amount` for a continuous emitter until `unhold`; same caps as `try_reserve`.
func hold(amount: int, now: float, essential: bool) -> bool:
	var cap: int = max_particles if essential else floori(max_particles * soft_ratio)
	var current: int = live(now)
	if current + amount > cap:
		dropped += 1
		return false
	held += amount
	peak = maxi(peak, current + amount)
	return true


func unhold(amount: int) -> void:
	held = maxi(held - amount, 0)


## Frees the reservation of a burst that was cut short (its emitter restarted for a new burst).
func release(amount: int, end_time: float) -> void:
	for i: int in _ends.size():
		if _amounts[i] == amount and is_equal_approx(_ends[i], end_time):
			_ends.remove_at(i)
			_amounts.remove_at(i)
			return
