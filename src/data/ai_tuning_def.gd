# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Handicap of the aircraft that an AI flies against or beside the player (M8-43). The definitions of both sides stay
## comparable, because people fly either of them (Dogfight, duel), so an enemy AI flies a copy with less speed and less
## firepower. Wingmen get a copy with less firepower too, or they would win the missions without the player.
class_name AiTuningDef
extends Resource

const WINGMAN: String = "res://content/ai/tuning/wingman.tres"
const ENEMY: String = "res://content/ai/tuning/enemy_aircraft.tres"

## Share of the aircraft's minimum, cruise and top speed.
@export_range(0.3, 1.5, 0.01) var speed_factor: float = 1.0
## Share of the turn rate. Equal clans in a duel (M8-61) must not make the enemies of the campaign stronger.
@export_range(0.3, 1.5, 0.01) var turn_factor: float = 1.0
## Share of the damage of every weapon it carries.
@export_range(0.05, 2.0, 0.01) var power_factor: float = 1.0
## Further share for its gun turrets, which hit whoever attacks from behind without any doing of the pilot (M8-54).
@export_range(0.05, 2.0, 0.01) var turret_factor: float = 1.0


## The definition an enemy AI flies.
static func enemy(base: AircraftDef) -> AircraftDef:
	return (load(ENEMY) as AiTuningDef).tuned(base)


## The definition a wingman of the player flies.
static func wingman(base: AircraftDef) -> AircraftDef:
	return (load(WINGMAN) as AiTuningDef).tuned(base)


func tuned(base: AircraftDef) -> AircraftDef:
	var copy: AircraftDef = base.duplicate()
	copy.min_speed *= speed_factor
	copy.cruise_speed *= speed_factor
	copy.max_speed *= speed_factor
	copy.max_turn_rate *= turn_factor
	copy.power_scale *= power_factor
	copy.turret_power_scale *= turret_factor
	return copy


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if speed_factor < 0.3 or speed_factor > 1.5:
		errors.append("speed_factor must be within [0.3, 1.5] (got %s)" % speed_factor)
	if turn_factor < 0.3 or turn_factor > 1.5:
		errors.append("turn_factor must be within [0.3, 1.5] (got %s)" % turn_factor)
	if power_factor < 0.05 or power_factor > 2.0:
		errors.append("power_factor must be within [0.05, 2] (got %s)" % power_factor)
	if turret_factor < 0.05 or turret_factor > 2.0:
		errors.append("turret_factor must be within [0.05, 2] (got %s)" % turret_factor)
	return errors
