# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Seeded, stream-split random number service (autoload `Rng`, ADR-009).
##
## Gameplay code must never call the global randf()/randi(); it asks for a named stream instead:
##     var r: RandomNumberGenerator = Rng.stream(&"weapons")
## Each stream's seed is derived from the mission seed and the stream name, so consuming one
## stream never changes the sequence of another, and a mission replays identically.
extends Node

## Emitted after a new mission seed has been applied (all streams were reset).
signal mission_seeded(mission_seed: int)

## Golden-ratio constant used to spread seeds (64-bit, wraps on overflow by design).
const SEED_MIX: int = -7046029254386353131  # 0x9E3779B97F4A7C15 as signed int64

var _mission_seed: int = 0
var _streams: Dictionary[StringName, RandomNumberGenerator] = {}


## Resets all streams and derives them from `mission_seed` from now on.
func seed_mission(mission_seed: int) -> void:
	_mission_seed = mission_seed
	_streams.clear()
	mission_seeded.emit(mission_seed)


## Current mission seed (0 before the first `seed_mission`).
func get_mission_seed() -> int:
	return _mission_seed


## Returns the generator for `stream_name`, creating it deterministically on first use.
func stream(stream_name: StringName) -> RandomNumberGenerator:
	var rng: RandomNumberGenerator = _streams.get(stream_name)
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = derive_seed(_mission_seed, stream_name)
		_streams[stream_name] = rng
	return rng


## Pure function: seed for a stream. Public for tests and replay tooling.
static func derive_seed(mission_seed: int, stream_name: StringName) -> int:
	var name_hash: int = String(stream_name).hash()
	var mixed: int = (mission_seed * SEED_MIX) ^ (name_hash * 31 + 17)
	# Final avalanche (splitmix64-style) so neighbouring seeds give unrelated streams.
	mixed = (mixed ^ (mixed >> 30)) * -4658895280553007687  # 0xBF58476D1CE4E5B9
	mixed = (mixed ^ (mixed >> 27)) * -7723592293110705685  # 0x94D049BB133111EB
	return mixed ^ (mixed >> 31)
