# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The air by height for one type of aircraft in the segment physics (M8-100, M8-101, docs/17-flight-physics.md §3.1):
## how much faster it flies high up, how hard its engines pull there, and the end of its climb. Pure functions of the
## height, so replays and duels need no state for them.
##
## Below `LOW` nothing changes: there the aircraft of the game are slower than the real ones, on small maps. Above it
## the same pressure on wing, tail and blades needs `stretch()` times the speed. The aircraft handles as it does low
## down and flies faster, until it reaches the real top speed of its prototype at the real height of that speed
## (`AircraftFiguresDef`). Its ceiling is the real one too.
class_name HighAir
extends RefCounted

## Scale height of the density of the real atmosphere, m.
const DENSITY_HEIGHT: float = 9600.0
## Up to here everything is as at the ground, m.
const LOW: float = 400.0
## Here the engines give their full pull for the climb, m.
const BOOSTED: float = 1800.0
## Below the ceiling: where the climb is no longer as good as below, and where the engine has lost POWER_LOST, m.
const FADE_BELOW: float = 100.0
const SPENT_BELOW: float = 40.0
## Share of the thrust that is lost there.
const POWER_LOST: float = 0.85
## Shaking of the airframe there, as a share of the one in a full stall. The way of the camera grows with its square
## (`CameraRig`): a few centimetres, light but visible. At 0.3 the picture moved less than a pixel.
const BUFFET: float = 0.8
## Climb (m/s) without any and with all of it.
const SHAKES: Vector2 = Vector2(2.0, 15.0)
## A climb may at most need this long for the rest of the way to the ceiling, s; faster ones are slowed at `BRAKE`
## (1/s).
const LEVEL_OFF_S: float = 2.5
const BRAKE: float = 1.5
## Most that the multiple of the speeds grows per metre just above `LOW`. Every climb pays for that growth with speed;
## the jet with a low best height would otherwise hang in the middle of a loop.
const STEEPEST: float = 0.0005
const CONTENT: String = "res://content/aircraft/%s.tres"

static var _known: Dictionary[StringName, HighAir] = {}

## Service ceiling, m: nobody passes it. `fade_from` and `spent` belong to the last metres below it.
var top: float
var fade_from: float
var spent: float
## Multiple of the speeds at the height of the top speed and above it.
var most_stretch: float = 1.0

var _fast_height: float
var _boost: float
## How much faster the speeds grow at first than evenly, 0 .. 1.
var _early: float = 1.0


## The air of `def`, the same for all its upgraded and rearmed copies: an upgrade makes the aircraft faster than its
## prototype.
static func of(def: AircraftDef) -> HighAir:
	var id: StringName = def.flight_profile.aircraft_id
	if not _known.has(id):
		var figures: AircraftFiguresDef = AircraftFiguresDef.of(def)
		var base: AircraftDef = load(CONTENT % id) as AircraftDef if ResourceLoader.exists(CONTENT % id) else def
		_known[id] = HighAir.new(base, figures if figures != null else AircraftFiguresDef.new())
	return _known[id]


func _init(def: AircraftDef, figures: AircraftFiguresDef) -> void:
	top = figures.ceiling
	fade_from = top - FADE_BELOW
	spent = top - SPENT_BELOW
	_fast_height = figures.top_speed_height
	_boost = figures.climb_boost
	most_stretch = maxf(figures.top_speed() / _top_speed(def, _boost), 1.0)
	_early = clampf(STEEPEST * (_fast_height - LOW) / maxf(most_stretch - 1.0, 0.001) - 1.0, 0.0, 1.0)


## Top speed (m/s) at the best height for `def`, an upgraded copy of this aircraft: the prototype's without upgrades.
func top_speed_of(def: AircraftDef) -> float:
	return _top_speed(def, _boost) * most_stretch


## Top speed in level flight near the ground, m/s.
static func low_top_speed(def: AircraftDef) -> float:
	return _top_speed(def, 1.0)


static func real_density(height: float) -> float:
	return AirframeSizing.SEA_LEVEL_DENSITY * exp(-maxf(height, 0.0) / DENSITY_HEIGHT)


## Speed of a body of any shape at `height` as a multiple of the one near the ground, for the same pressure of the air.
static func haste(height: float) -> float:
	return sqrt(real_density(0.0) / real_density(height))


## Density that the airframe feels: the same pressure at `stretch()` times the speed.
func density(height: float) -> float:
	var faster: float = stretch(height)
	return real_density(minf(height, LOW)) / (faster * faster)


## Speed through the air here, as a multiple of the one that gives the same pressure at `LOW`. It grows fastest at
## first, because pilots want the speed soon, but not more than STEEPEST.
func stretch(height: float) -> float:
	var share: float = clampf((height - LOW) / maxf(_fast_height - LOW, 1.0), 0.0, 1.0)
	return lerpf(1.0, most_stretch, share * (1.0 + _early * (1.0 - share)))


## Power of the engine as a multiple of the one at `LOW`: it grows with the speed, so that the same pull is left, and
## with the boost of the climb.
func power(height: float) -> float:
	return stretch(height) * pull(height)


## Thrust as a multiple of the one that the engine gives low down at the same pressure.
func pull(height: float) -> float:
	return lerpf(1.0, _boost, smoothstep(LOW, BOOSTED, height))


## 0 up to `fade_from`, 1 from `spent` on.
func fade(height: float) -> float:
	return smoothstep(fade_from, spent, height)


## Share of the thrust that is left there.
static func thrust_left(p_fade: float) -> float:
	return 1.0 - POWER_LOST * p_fade


## Shaking of the airframe that still climbs there with `climb` m/s: it tells the pilot that the height ends, and is
## over as soon as the aircraft flies level (M8-106). The root makes the way of the camera grow evenly with the loss of
## power, so that the shaking is felt from `fade_from` on.
static func buffet(p_fade: float, climb: float) -> float:
	return BUFFET * sqrt(p_fade) * smoothstep(SHAKES.x, SHAKES.y, climb)


## Downward acceleration (m/s², >= 0) of the air that no longer carries a climb of `climb` m/s.
func hold_down(height: float, climb: float) -> float:
	if height <= fade_from:
		return 0.0
	return maxf(climb - maxf(top - height, 0.0) / LEVEL_OFF_S, 0.0) * BRAKE


## Speed (m/s) at which thrust and drag are equal low down with `boost` times the thrust.
static func _top_speed(def: AircraftDef, boost: float) -> float:
	var shape: AirframeDef = def.flight_profile.airframe(def.airframe)
	var sizing: AirframeSizing = AirframeSizing.new(def, shape, def.flight_profile)
	var plant: PowerPlant = PowerPlant.new(shape, sizing, def.cruise_speed, def.max_speed)
	plant.charge = boost
	var density_low: float = real_density(LOW)
	var slow: float = def.cruise_speed
	var fast: float = def.max_speed * 2.0
	for i: int in 20:
		var middle: float = (slow + fast) * 0.5
		var pressure: float = 0.5 * density_low * middle * middle * sizing.area
		var lift: float = sizing.mass * AirframeSizing.GRAVITY / pressure
		var drag: float = pressure * (sizing.parasite + sizing.induced * lift * lift)
		if plant.full_thrust(middle, density_low) > drag:
			slow = middle
		else:
			fast = middle
	return slow
