# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The air by height for the segment physics (M8-100, docs/17-flight-physics.md §3.1): its density, what a supercharger
## makes of it, and the end of the climb. Pure functions of the height, so replays and duels need no state for them.
##
## Below `RATED` nothing changes. Above it the density goes on falling as in the real atmosphere, but the supercharger
## gives the engine its full power back. The same pressure on wing, tail and blades then needs `stretch()` times the
## speed: the aircraft handles as it does low down, and flies faster.
class_name HighAir
extends RefCounted

## Scale height of the density, m.
const DENSITY_HEIGHT: float = 9600.0
## Up to here the engine feels the thin air, m; above it the supercharger makes up for it.
const RATED: float = 2000.0
## Up to here the supercharger gives the engine back the power that it has lost below RATED, m.
const FULL_POWER: float = 4000.0
## Heavy aircraft have a second stage: this multiple of the power between the two heights (m). Without it a loaded
## bomber would stop climbing at 11 000 m.
const SECOND_STAGE: float = 1.4
const SECOND_HEIGHT: Vector2 = Vector2(4000.0, 8000.0)
## Service ceiling, m: the last height at which the climb is as good as below, the one at which the engine has lost
## POWER_LOST, and the one nobody passes.
const FADE: float = 11900.0
const SPENT: float = 11960.0
const TOP: float = 12000.0
## Share of the thrust that is lost there.
const POWER_LOST: float = 0.85
## Shaking of the airframe there, as a share of the one in a full stall. The way of the camera grows with its square
## (`CameraRig`): a few centimetres, light but visible. At 0.3 the picture moved less than a pixel.
const BUFFET: float = 0.8
## A climb may at most need this long for the rest of the way to TOP, s; faster ones are slowed at `BRAKE` (1/s).
const LEVEL_OFF_S: float = 2.5
const BRAKE: float = 1.5


static func density(height: float) -> float:
	return AirframeSizing.SEA_LEVEL_DENSITY * exp(-maxf(height, 0.0) / DENSITY_HEIGHT)


## Speed through the air here, as a multiple of the one that gives the same pressure at `RATED`.
static func stretch(height: float) -> float:
	return exp((minf(height, TOP) - RATED) / (2.0 * DENSITY_HEIGHT)) if height > RATED else 1.0


## Power of the engine as a multiple of the one at RATED. `heavy` = share of the second stage, 0 .. 1.
static func power(height: float, heavy: float) -> float:
	var first: float = lerpf(1.0, exp(RATED / DENSITY_HEIGHT), smoothstep(RATED, FULL_POWER, height))
	return first * lerpf(1.0, SECOND_STAGE, smoothstep(SECOND_HEIGHT.x, SECOND_HEIGHT.y, height) * heavy)


## 0 up to FADE, 1 from SPENT on.
static func fade(height: float) -> float:
	return smoothstep(FADE, SPENT, height)


## Share of the thrust that is left there.
static func thrust_left(p_fade: float) -> float:
	return 1.0 - POWER_LOST * p_fade


## Shaking of the airframe there. The root makes the way of the camera grow evenly with the loss of power, so that the
## shaking is felt from FADE on.
static func buffet(p_fade: float) -> float:
	return BUFFET * sqrt(p_fade)


## Downward acceleration (m/s², >= 0) of the air that no longer carries a climb of `climb` m/s.
static func hold_down(height: float, climb: float) -> float:
	if height <= FADE:
		return 0.0
	return maxf(climb - maxf(TOP - height, 0.0) / LEVEL_OFF_S, 0.0) * BRAKE
