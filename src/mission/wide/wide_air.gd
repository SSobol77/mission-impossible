# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## How far one sees over the generated land from a height (M8-100, docs/18-wide-land.md §8). Near the ground nothing
## changes; higher up the haze lies below the aircraft and the horizon moves away. Presentation only.
class_name WideAir
extends RefCounted

## Below this height the view is the one of a low flight, metres.
const LOW: float = 800.0
## From here the land beyond the chunks is made ready.
const FAR_LAND: float = 700.0
## Height over which the view opens, and how many times farther sight and drawn chunks reach in the end.
const OPENS: float = 4500.0
const SIGHT: float = 6.5
const HAZE_BEGIN: float = 4.0
const CHUNKS_M: float = 14500.0
const CLOUD_HAZE: float = 4.5
## The detail of the ground follows the way to it, counted from this height.
const GROUND: float = 700.0


## 0 in a low flight, near 1 at the ceiling.
static func open(height: float) -> float:
	return 1.0 - exp(-maxf(height - LOW, 0.0) / OPENS)


## Range in which chunks are drawn, from the range of a low flight.
static func chunks(low: float, height: float) -> float:
	return low * (1.0 + CHUNKS_M / 11500.0 * open(height))


## Factors for the beginning and the end of the haze over the ground.
static func haze(height: float) -> Vector2:
	return Vector2(1.0 + HAZE_BEGIN * open(height), 1.0 + SIGHT * open(height))


## The way from the eye to a point of the ground that is `aside` metres away on the map.
static func way(aside: float, height: float) -> float:
	return Vector2(aside, maxf(height - GROUND, 0.0)).length()
