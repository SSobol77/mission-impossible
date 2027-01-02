# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## More liveliness than the real aircraft has (M8-108, docs/17-flight-physics.md §4.9). Owner's decision of 2027-01-02:
## at medium power an aircraft shall do what it did at full power, and at full power more, without another speed on the
## instruments: artificial, but a more dynamic game.
##
##   air     wing, tail, fuselage and propeller feel TIMES the density. All forces of the air and the thrust grow
##           alike, so speed and revolutions of level flight stay; turns, loops, climbs and the way to a new speed
##           become quicker
##   drag    the share of the drag that a denser air would save in level flight is given back, or the aircraft
##           would fly faster; an engine too weak for level flight lets the aircraft sink no faster than before
##   rolls   the rate of a roll does not depend on the density, so the ailerons work ROLL times as much
##
## It follows from the lever of the engine alone, never from the stick, and is gone in a glide without an engine.
class_name Vigor
extends RefCounted

## Multiple of the forces from medium power on: about the square of the speed
## at full power against the one at medium power.
const TIMES: float = 2.4
## Multiple of the roll rate: the root of it, as the roll rate grows with the speed.
const ROLL: float = 1.6
## Power (share) at which it begins, and from which all of it is there: with little power an aircraft has no thrust to
## spend on livelier turns, and a climb has to last.
const BEGINS: float = 0.2
const MEDIUM: float = 0.42


## Multiple of the forces at this `power` of the engine (0 .. 1).
static func forces(power: float) -> float:
	return lerpf(1.0, TIMES, smoothstep(BEGINS, MEDIUM, power))


## Multiple of the work of the ailerons where the forces are `times` as large.
static func ailerons(times: float) -> float:
	return lerpf(1.0, ROLL, (times - 1.0) / (TIMES - 1.0))


## Drag (N) that keeps level flight at the speed it has in the real air. `density` = the one with `times` in it. An
## engine at `thrust` that is too weak for level flight lets the aircraft sink as in the real air, no faster.
static func loss(times: float, speed: float, density: float, thrust: float, sizing: AirframeSizing) -> float:
	if times <= 1.0:
		return 0.0
	var push: float = 0.5 * density * maxf(speed * speed, 100.0) * sizing.area
	var lift: float = minf(sizing.mass * AirframeSizing.GRAVITY * times / push, sizing.critical * sizing.slope)
	var level: float = push * (sizing.parasite + sizing.induced * lift * lift)
	var saved: float = push * sizing.induced * lift * lift * (1.0 - 1.0 / (times * times))
	return saved - maxf(level - thrust, 0.0) * (1.0 - 1.0 / times)
