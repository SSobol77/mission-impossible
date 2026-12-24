# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Rules and forces of one lane ground battle (M4-04, docs/04-aircraft-units.md §3). Lives in
## `content/ground/*.tres`; a mission enables it through `MissionDef.ground_battle`.
## Blue advances from the start of every lane to its end, Red the other way.
class_name GroundBattleDef
extends Resource

@export var id: StringName = &""

@export_group("Forces")
## Units spawned per wave and lane at the Blue start; order = spawn order.
@export var blue_wave: Array[GroundUnitDef] = []
## Units spawned per wave and lane at the Red start (lane end).
@export var red_wave: Array[GroundUnitDef] = []
## Waves spawned immediately at battle start.
@export_range(0, 10) var initial_waves: int = 1
@export_range(1.0, 600.0, 0.5, "suffix:s") var wave_interval_s: float = 30.0
## Cap of living units per side over all lanes (pool size = 2 × this).
@export_range(1, 200) var max_units_per_side: int = 30
## Each destroyed truck delays its side's next wave by this many seconds.
@export_range(0.0, 120.0, 0.5, "suffix:s") var truck_loss_delay_s: float = 6.0
## Distance between units of one wave in its spawn column.
@export_range(1.0, 100.0, 0.5, "suffix:m") var spawn_spacing_m: float = 14.0

@export_group("Rules")
## Simulation rate of the ground battle (aircraft run at the physics rate).
@export_range(1, 60) var tick_hz: int = 20
## Rock-paper-scissors: damage multiplier of tanks against trucks (tanks > trucks).
@export_range(0.0, 10.0, 0.05) var tank_vs_truck_multiplier: float = 2.0
## Rock-paper-scissors: damage multiplier of ground units against tanks.
@export_range(0.0, 10.0, 0.05) var vs_tank_multiplier: float = 1.0
## Random spread of shot damage, ± fraction.
@export_range(0.0, 0.9, 0.01) var damage_spread: float = 0.15
## Seconds between target re-acquisitions of one unit (staggered across units).
@export_range(0.05, 5.0, 0.05, "suffix:s") var retarget_interval_s: float = 0.5
## Capture rate multiplier cap: more units than this inside a point do not capture faster.
@export_range(1.0, 10.0, 0.5) var max_capture_weight: float = 3.0

@export_group("Presentation")
## Units farther than this from the camera are not drawn (LOD).
@export_range(100.0, 10000.0, 10.0, "suffix:m") var draw_distance_m: float = 2500.0


func wave_for(team: Team.Faction) -> Array[GroundUnitDef]:
	return blue_wave if team == Team.Faction.BLUE else red_wave


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	_validate_wave("blue_wave", blue_wave, errors)
	_validate_wave("red_wave", red_wave, errors)
	if max_units_per_side < 1 or tick_hz < 1:
		errors.append("max_units_per_side and tick_hz must be >= 1")
	if not (wave_interval_s > 0.0) or not (spawn_spacing_m > 0.0) or not (retarget_interval_s > 0.0):
		errors.append("wave_interval_s, spawn_spacing_m and retarget_interval_s must be > 0")
	if damage_spread < 0.0 or damage_spread >= 1.0:
		errors.append("damage_spread must be within [0, 1)")
	if tank_vs_truck_multiplier < 0.0 or vs_tank_multiplier < 0.0 or max_capture_weight < 1.0:
		errors.append("multipliers must be >= 0 and max_capture_weight >= 1")
	return errors


static func _validate_wave(wave_name: String, wave: Array[GroundUnitDef], errors: PackedStringArray) -> void:
	if wave.is_empty():
		errors.append("%s must not be empty" % wave_name)
	for def: GroundUnitDef in wave:
		if def == null:
			errors.append("%s has an empty slot" % wave_name)
		elif not def.is_lane_unit():
			errors.append("%s: '%s' is not a lane unit (tank or truck)" % [wave_name, def.id])
