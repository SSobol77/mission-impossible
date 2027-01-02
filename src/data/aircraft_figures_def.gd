# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Figures of the real aircraft that a type of the game is modelled on (M8-101, docs/20-aircraft-figures.md). Top speed
## and ceiling decide how the type flies high up in the slim version (`HighAir`); the rest is shown in the hangar.
## One file per aircraft in `content/flight/figures/`, found by the id of the definition.
class_name AircraftFiguresDef
extends Resource

const DIR: String = "res://content/flight/figures"
## Barrels from this calibre on are cannons, mm.
const CANNON_MM: float = 20.0

static var _known: Dictionary[StringName, AircraftFiguresDef] = {}

@export var aircraft_id: StringName = &""
## Maker and type, a proper name: the same in every language.
@export var prototype: String = ""

@export_group("Flight")
@export_range(100.0, 1500.0, 1.0, "suffix:km/h") var top_speed_kmh: float = 600.0
## Height of that speed.
@export_range(500.0, 12000.0, 10.0, "suffix:m") var top_speed_height: float = 6000.0
@export_range(2000.0, 15000.0, 1.0, "suffix:m") var ceiling: float = 12000.0
@export_range(100.0, 10000.0, 1.0, "suffix:km") var range_km: float = 1000.0
## Thrust in the climb as a multiple of the one near the ground: decides the time to the ceiling (balance).
@export_range(1.0, 4.0, 0.05) var climb_boost: float = 1.5

@export_group("Engines")
@export_range(1, 8) var engines: int = 1
@export var engine: String = ""
## Power of one piston engine, 0 for a jet.
@export_range(0, 5000, 5, "suffix:PS") var engine_power: int = 0
## Thrust of one turbine, 0 for a propeller.
@export_range(0.0, 100.0, 0.1, "suffix:kN") var engine_thrust: float = 0.0

@export_group("Armament")
## Barrels that point ahead: number (x) and calibre in mm (y).
@export var front_guns: PackedVector2Array = PackedVector2Array()
## Barrels of gunners.
@export var turret_guns: PackedVector2Array = PackedVector2Array()
@export_range(0, 20000, 1, "suffix:kg") var bomb_load: int = 0
@export_range(0, 64) var rockets: int = 0


## Figures of `def` or of an upgraded or rearmed copy of it; null for drones and test aircraft without a file.
static func of(def: AircraftDef) -> AircraftFiguresDef:
	if def == null or def.flight_profile == null:
		return null
	var id: StringName = def.flight_profile.aircraft_id
	if not _known.has(id):
		var path: String = DIR.path_join("%s.tres" % id)
		_known[id] = load(path) as AircraftFiguresDef if ResourceLoader.exists(path) else null
	return _known[id]


## Top speed, m/s.
func top_speed() -> float:
	return top_speed_kmh / 3.6


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if aircraft_id == &"" or prototype == "" or engine == "":
		errors.append("aircraft_id, prototype and engine are required")
	if top_speed_height >= ceiling:
		errors.append("the top speed (%d m) belongs below the ceiling (%d m)" % [top_speed_height, ceiling])
	if (engine_power > 0) == (engine_thrust > 0.0):
		errors.append("an engine has either a power or a thrust")
	for guns: PackedVector2Array in [front_guns, turret_guns]:
		for gun: Vector2 in guns:
			if gun.x < 1.0 or gun.x != roundf(gun.x) or gun.y < 5.0 or gun.y > 60.0:
				errors.append("guns are number and calibre, not %s" % gun)
	return errors
