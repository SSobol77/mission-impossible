# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Particle budget shared by all pooled bursts (docs/assets/12 §0: <= 2,000 visible particles on MEDIUM).
##
## Every burst is accounted with its full particle count for its whole lifetime (upper bound of what
## can be visible). `try_reserve` refuses a burst that would exceed the hard cap; cosmetic bursts
## (`essential == false`, e.g. hit sparks) are refused already above `soft_ratio` of the cap, so
## explosions keep headroom. Time is presentation time supplied by the caller.
##
## Every active GPUParticles3D emitter costs one draw call, so a burst also reserves its emitter
## count against `max_emitters` (M6-06, per quality tier; 0 = unlimited) with the same soft/hard
## split as particles. Finished one-shot emitters are culled by the renderer and cost nothing.
class_name FxBudget
extends RefCounted

const DEFAULT_SOFT_RATIO: float = 0.75

var max_particles: int
var soft_ratio: float
## Concurrent burst emitters (draw calls); 0 = unlimited.
var max_emitters: int
var dropped: int = 0
var peak: int = 0
## Highest concurrent burst emitter count seen.
var emitter_peak: int = 0

## Particles of continuous emitters (damage smoke/fire) currently running.
var held: int = 0

var _ends: PackedFloat64Array = PackedFloat64Array()
var _amounts: PackedInt32Array = PackedInt32Array()
var _emitters: PackedInt32Array = PackedInt32Array()


func _init(p_max_particles: int = 2000, p_soft_ratio: float = DEFAULT_SOFT_RATIO, p_max_emitters: int = 0) -> void:
	max_particles = p_max_particles
	soft_ratio = p_soft_ratio
	max_emitters = p_max_emitters


## Particles of bursts still alive at `now` (seconds).
func live(now: float) -> int:
	var total: int = held
	var i: int = 0
	while i < _ends.size():
		if _ends[i] <= now:
			_remove(i)
			continue
		total += _amounts[i]
		i += 1
	return total


## Emitters of bursts still alive at `now` (call after `live` or `try_reserve` pruned the list).
func live_emitters(now: float) -> int:
	live(now)
	var total: int = 0
	for count: int in _emitters:
		total += count
	return total


func try_reserve(amount: int, lifetime: float, now: float, essential: bool, emitters: int = 0) -> bool:
	var cap: int = max_particles if essential else floori(max_particles * soft_ratio)
	var current: int = live(now)
	if current + amount > cap or not _emitters_fit(emitters, now, essential):
		dropped += 1
		return false
	_ends.append(now + lifetime)
	_amounts.append(amount)
	_emitters.append(emitters)
	peak = maxi(peak, current + amount)
	emitter_peak = maxi(emitter_peak, live_emitters(now))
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
			_remove(i)
			return


func _emitters_fit(emitters: int, now: float, essential: bool) -> bool:
	if max_emitters <= 0 or emitters <= 0:
		return true
	var cap: int = max_emitters if essential else floori(max_emitters * soft_ratio)
	return live_emitters(now) + emitters <= cap


func _remove(i: int) -> void:
	_ends.remove_at(i)
	_amounts.remove_at(i)
	_emitters.remove_at(i)
