# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Gusts near the ground for the segment physics (docs/17-flight-physics.md §3.1): a frozen field that the wind carries.
## They depend on the place only, so replays and both sides of a duel feel the same ones.
class_name Gusts
extends RefCounted

## Speed per m/s of wind, height at which they are half as strong (m), most (m/s).
const SHARE: float = 0.09
const HEIGHT: float = 90.0
const MOST: float = 2.5


## `above` = height over the ground (m).
static func strength(wind: float, above: float) -> float:
	return minf(wind * SHARE, MOST) * HEIGHT / (HEIGHT + above)


## Speed of the air at `place`, m/s.
static func at(place: Vector3, p_strength: float) -> Vector3:
	var a: float = place.x * 0.021 + place.z * 0.013
	var b: float = place.z * 0.019 - place.x * 0.011 + place.y * 0.017
	return (
		Vector3(
			sin(a) + 0.6 * sin(b * 2.7 + 1.0), sin(b + 2.0) + 0.7 * sin(a * 3.1), sin(a * 1.3 + b) + 0.6 * sin(b * 2.3)
		)
		* p_strength
	)


## Roll of the air (rad/s) over a wing of this span.
static func roll(place: Vector3, p_strength: float, span: float) -> float:
	var a: float = place.x * 0.021 + place.z * 0.013
	var b: float = place.z * 0.019 - place.x * 0.011 + place.y * 0.017
	return (sin(a * 2.9 + 0.7) + 0.7 * sin(b * 3.7)) * p_strength / span
