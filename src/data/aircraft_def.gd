# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Static definition of one aircraft type and tier (player, AI and drones share it).
##
## Values are balance baseline v0 from docs/04-aircraft-units.md §1 and live in
## `content/aircraft/*.tres`. FlightModel reads them; nothing here mutates at runtime.
## Units: metres, seconds, degrees; speeds in m/s, accelerations in m/s², turn rate in deg/s.
class_name AircraftDef
extends Resource

enum Role { SCOUT = 0, FIGHTER = 1, BOMBER = 2, DRONE = 3 }

const MAX_TIER: int = 3
const MIN_TURN_FACTOR: float = 0.05
const MAX_TURN_FACTOR: float = 1.5

@export_group("Identity")
## Stable content id, e.g. `blue_fighter_t1`. Used in saves and EventLog.
@export var id: StringName = &""
## Translation key of the display name.
@export var name_key: StringName = &""
@export var role: Role = Role.FIGHTER
@export var team: Team.Faction = Team.Faction.BLUE
@export_range(1, 3) var tier: int = 1
## Aircraft whose campaign upgrades this one shares (M8-29); empty = own upgrades.
@export var upgrade_family: StringName = &""
## Drones have no player control, simplified AI and pooled spawning (docs/04 §5).
@export var is_drone: bool = false
## Drone behaviour (M4-11); null for aircraft and for drones without one. Requires `is_drone`.
@export var drone: DroneDef
@export_group("Presentation")
## Visual model, LOD0 (glTF scene with `prop_spin` or `exhaust_pulse`); null keeps the scene's default.
@export var model_scene: PackedScene
## Distant model (art bible §4: LOD1 <= 600 tris) shown beyond `lod1_distance`; null = LOD0 at any range.
@export var model_lod1: PackedScene
## Charred break-up chunks (`Chunk1..n` meshes) thrown when the aircraft is destroyed; null = none.
@export var wreck_scene: PackedScene
## Retractable landing gear (tools/gen_landing_gear.py: legs with the animation `gear_up`), shown in the hangar
## and folded right after the start; null = the wheels belong to the model and stay out.
@export var gear_scene: PackedScene
## Nose-up angle of the aircraft standing on its wheels (tail wheel).
@export_range(0.0, 25.0, 0.01, "suffix:°") var parked_pitch_deg: float = 0.0
@export_range(50.0, 2000.0, 10.0, "suffix:m") var lod1_distance: float = 250.0
## Below this HP ratio the model switches to the charred `_dmg` material (FX-DMG-FIRE threshold).
@export_range(0.0, 1.0, 0.05) var damaged_hp_ratio: float = 0.25
## Where pylons, gun barrels, turrets and bomb bay sit on `model_scene` (M8-53); null = the arms do not show.
@export var arms: ArmsLayoutDef

@export_group("Speed")
@export_range(0.0, 400.0, 0.5, "suffix:m/s") var min_speed: float = 50.0
@export_range(0.0, 400.0, 0.5, "suffix:m/s") var cruise_speed: float = 80.0
@export_range(0.0, 400.0, 0.5, "suffix:m/s") var max_speed: float = 120.0
## Speed gain at full throttle-up input.
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var acceleration: float = 18.0
## Speed loss at full throttle-down input.
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var deceleration: float = 22.0
## With neutral throttle the speed drifts back to `cruise_speed` at this rate (arcade feel).
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var speed_return_rate: float = 8.0

@export_group("Turning")
## Maximum turn rate at cruise speed.
@export_range(0.0, 360.0, 0.5, "suffix:deg/s") var max_turn_rate: float = 110.0
## Turn-rate multiplier at `min_speed` (linear to 1.0 at cruise).
@export_range(0.05, 1.5, 0.01) var turn_factor_at_min_speed: float = 0.8
## Turn-rate multiplier at `max_speed` (linear from 1.0 at cruise).
@export_range(0.05, 1.5, 0.01) var turn_factor_at_max_speed: float = 0.7
## Time constant with which the turn rate follows the stick (0 = instant).
@export_range(0.0, 2.0, 0.01, "suffix:s") var turn_response_time: float = 0.0
## Visual bank angle at the maximum turn rate (presentation only).
@export_range(0.0, 85.0, 0.5, "suffix:deg") var max_bank_angle: float = 60.0
## Time constant of the visual bank smoothing (presentation only; 0 = instant).
@export_range(0.0, 2.0, 0.01, "suffix:s") var bank_response_time: float = 0.15

@export_group("Altitude")
@export_range(0.05, 10.0, 0.05, "suffix:s") var band_change_time: float = 1.1
@export var min_band: AltitudeBand.Band = AltitudeBand.Band.LOW
@export var max_band: AltitudeBand.Band = AltitudeBand.Band.HIGH
@export var start_band: AltitudeBand.Band = AltitudeBand.Band.MID

## Climb and dive rate at full stick (pilots; the AI changes bands within `band_change_time`).
@export_range(1.0, 300.0, 1.0, "suffix:m/s") var climb_rate: float = 90.0
## Time constant with which the climb rate follows the stick.
@export_range(0.0, 2.0, 0.01, "suffix:s") var climb_response_time: float = 0.25

@export_group("Loop")
## Radius of the vertical circle; 0 = this type cannot loop.
@export_range(0.0, 200.0, 1.0, "suffix:m") var loop_radius: float = 0.0
## Share of the speed left after one loop.
@export_range(0.1, 1.0, 0.01) var loop_speed_kept: float = 0.75
## Seekers and the gunsight work in a loop while the nose is at most this far above or below the horizon.
@export_range(0.0, 90.0, 1.0, "suffix:deg") var loop_aim_limit_deg: float = 35.0

@export_group("Barrel roll")
## Time of the full roll; 0 = this type cannot fly one.
@export_range(0.0, 5.0, 0.05, "suffix:s") var roll_time: float = 0.0
## Radius of the corkscrew.
@export_range(0.0, 50.0, 0.5, "suffix:m") var roll_radius: float = 7.0
## Distance to the side at the end of the roll.
@export_range(0.0, 100.0, 1.0, "suffix:m") var roll_shift: float = 20.0

@export_group("Survivability")
@export_range(1, 10000) var max_hp: int = 100
## Flat damage reduction per hit (docs/03 §4.3).
@export_range(0, 100) var armor: int = 2
@export_range(0.5, 50.0, 0.1, "suffix:m") var collision_radius: float = 6.0

@export_group("Systems")
@export_range(0.0, 10000.0, 10.0, "suffix:m") var radar_range: float = 800.0
## WeaponDef ids (WeaponDef resources arrive with M2); empty = none.
@export var primary_weapon_id: StringName = &""
@export var secondary_weapon_id: StringName = &""
@export_range(0, 64) var secondary_ammo: int = 0
## Automatic gun turrets (bombers); turret i sits at point i of the airframe's `ArmsLayoutDef`.
@export var turrets: Array[TurretDef] = []
## Role ability id: `recon_camera`, `flares`, `bomb_sight`, ... Empty = none.
@export var special_ability_id: StringName = &""
@export_range(0, 64) var special_charges: int = 0
## Hangar loadout variants (M4-03); empty = only the base loadout above. The first entry should
## describe the base loadout so the hangar can name it.
@export var loadouts: Array[LoadoutDef] = []
## Scout Mark ability (pressing special paints a target); null = none. Independent of
## `special_ability_id`: a scout presses special to mark and keeps holding it to photograph.
@export var mark: MarkDef
## Decoy drones launched by the secondary input (Scout T3 signature weapon); null = none. Use
## only on aircraft without a secondary weapon.
@export var decoy: DecoyDef

## Damage of every weapon this aircraft carries, as a share of the weapon's own damage (M8-39). Campaign upgrades
## multiply it on a copy of the definition.
@export_range(0.5, 2.0, 0.05) var power_scale: float = 1.0
## The same for the turrets alone, on top of `power_scale`: gunners of an enemy AI are weaker shots
## (`AiTuningDef`, M8-54).
@export_range(0.05, 2.0, 0.05) var turret_power_scale: float = 1.0


## Id under which campaign upgrades of this aircraft are bought and stored.
func upgrade_id() -> StringName:
	return id if upgrade_family == &"" else upgrade_family


## Ids of the loadout variants (hangar order).
func loadout_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for loadout: LoadoutDef in loadouts:
		out.append(loadout.id)
	return out


func find_loadout(loadout_id: StringName) -> LoadoutDef:
	for loadout: LoadoutDef in loadouts:
		if loadout.id == loadout_id:
			return loadout
	return null


## Id of the first loadout with another forward gun than the aircraft's own; empty when there is none.
func gun_loadout_id() -> StringName:
	for loadout: LoadoutDef in loadouts:
		if loadout.primary_weapon_id != &"" and loadout.primary_weapon_id != primary_weapon_id:
			return loadout.id
	return &""


## This aircraft with loadout `loadout_id` applied: a runtime copy (never saved) whose secondary
## weapon, ammo and flare charges come from the loadout. Unknown or empty id = self, unchanged.
func with_loadout(loadout_id: StringName) -> AircraftDef:
	var loadout: LoadoutDef = find_loadout(loadout_id)
	if loadout == null:
		return self
	var copy: AircraftDef = duplicate() as AircraftDef
	if loadout.primary_weapon_id != &"":
		copy.primary_weapon_id = loadout.primary_weapon_id
	copy.secondary_weapon_id = loadout.secondary_weapon_id
	copy.secondary_ammo = loadout.secondary_ammo
	if loadout.special_charges >= 0:
		copy.special_charges = loadout.special_charges
	return copy


## Turn-rate limit (deg/s) at `speed`, i.e. `max_turn_rate * f(speed)` from docs/03 §4.2.
## f is piecewise linear: `turn_factor_at_min_speed` at min, 1.0 at cruise, `turn_factor_at_max_speed`
## at max; speeds outside [min, max] are clamped first.
func turn_rate_limit(speed: float) -> float:
	return max_turn_rate * turn_factor(speed)


## Dimensionless f(speed) described in `turn_rate_limit`.
func turn_factor(speed: float) -> float:
	var s: float = clampf(speed, min_speed, max_speed)
	if s <= cruise_speed:
		var span_low: float = cruise_speed - min_speed
		if span_low <= 0.0:
			return 1.0
		return lerpf(turn_factor_at_min_speed, 1.0, (s - min_speed) / span_low)
	var span_high: float = max_speed - cruise_speed
	if span_high <= 0.0:
		return 1.0
	return lerpf(1.0, turn_factor_at_max_speed, (s - cruise_speed) / span_high)


## Returns human-readable errors; empty means the definition is usable.
## Inspector ranges are editor hints only, so every bound is re-checked here (content may be
## hand-edited or generated).
func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if tier < 1 or tier > MAX_TIER:
		errors.append("tier must be 1..%d (got %d)" % [MAX_TIER, tier])
	_validate_speeds(errors)
	_validate_turning(errors)
	_validate_bands(errors)
	_validate_manoeuvres(errors)
	if max_hp <= 0:
		errors.append("max_hp must be > 0 (got %d)" % max_hp)
	if armor < 0:
		errors.append("armor must be >= 0 (got %d)" % armor)
	if collision_radius <= 0.0:
		errors.append("collision_radius must be > 0 (got %s)" % collision_radius)
	if parked_pitch_deg < 0.0 or parked_pitch_deg > 25.0:
		errors.append("parked_pitch_deg must be within [0, 25] (got %s)" % parked_pitch_deg)
	if radar_range < 0.0:
		errors.append("radar_range must be >= 0 (got %s)" % radar_range)
	if secondary_ammo < 0 or special_charges < 0:
		errors.append("secondary_ammo and special_charges must be >= 0")
	if secondary_weapon_id == &"" and secondary_ammo > 0:
		errors.append("secondary_ammo > 0 without secondary_weapon_id")
	for turret: TurretDef in turrets:
		if turret == null:
			errors.append("turrets must not contain null")
			continue
		for error: String in turret.validate():
			errors.append("turret %s: %s" % [turret.id, error])
	_validate_arms(errors)
	var seen: Dictionary[StringName, bool] = {}
	for loadout: LoadoutDef in loadouts:
		if loadout == null:
			errors.append("loadouts must not contain null")
			continue
		for error: String in loadout.validate():
			errors.append("loadout %s: %s" % [loadout.id, error])
		if seen.has(loadout.id):
			errors.append("duplicate loadout id %s" % loadout.id)
		seen[loadout.id] = true
	if mark != null:
		for error: String in mark.validate():
			errors.append("mark: " + error)
	if decoy != null:
		for error: String in decoy.validate():
			errors.append("decoy: " + error)
		if secondary_weapon_id != &"":
			errors.append("decoy needs the secondary input: secondary_weapon_id must be empty")
	if drone != null:
		if not is_drone:
			errors.append("drone behaviour needs is_drone = true")
		for error: String in drone.validate():
			errors.append("drone: " + error)
	return errors


## What the aircraft carries must fit on the airframe, or the hangar and the fight would show something else.
func _validate_arms(errors: PackedStringArray) -> void:
	if arms == null:
		return
	for error: String in arms.validate():
		errors.append("arms: " + error)
	if turrets.size() > arms.turret_points.size():
		errors.append("%d turrets on %d mounts" % [turrets.size(), arms.turret_points.size()])
	if arms.internal_bay:
		return
	var most: int = secondary_ammo
	for loadout: LoadoutDef in loadouts:
		most = maxi(most, loadout.secondary_ammo if loadout != null else 0)
	if most > arms.capacity():
		errors.append("%d stores on pylons for %d" % [most, arms.capacity()])


func _validate_speeds(errors: PackedStringArray) -> void:
	if min_speed <= 0.0:
		errors.append("min_speed must be > 0 (got %s)" % min_speed)
	if min_speed > max_speed:
		errors.append("min_speed (%s) must be <= max_speed (%s)" % [min_speed, max_speed])
	if cruise_speed < min_speed or cruise_speed > max_speed:
		errors.append("cruise_speed (%s) must be within [min_speed, max_speed]" % cruise_speed)
	if acceleration <= 0.0 or deceleration <= 0.0:
		errors.append("acceleration and deceleration must be > 0")
	if speed_return_rate < 0.0:
		errors.append("speed_return_rate must be >= 0 (got %s)" % speed_return_rate)


func _validate_turning(errors: PackedStringArray) -> void:
	if max_turn_rate <= 0.0:
		errors.append("max_turn_rate must be > 0 (got %s)" % max_turn_rate)
	for factor: float in [turn_factor_at_min_speed, turn_factor_at_max_speed]:
		if factor < MIN_TURN_FACTOR or factor > MAX_TURN_FACTOR:
			errors.append("turn factors must be within [%s, %s] (got %s)" % [MIN_TURN_FACTOR, MAX_TURN_FACTOR, factor])
	if max_bank_angle < 0.0 or max_bank_angle >= 90.0:
		errors.append("max_bank_angle must be within [0, 90) (got %s)" % max_bank_angle)
	if bank_response_time < 0.0:
		errors.append("bank_response_time must be >= 0 (got %s)" % bank_response_time)


func _validate_manoeuvres(errors: PackedStringArray) -> void:
	if not (climb_rate > 0.0):
		errors.append("climb_rate must be > 0 (got %s)" % climb_rate)
	if turn_response_time < 0.0 or climb_response_time < 0.0:
		errors.append("turn_response_time and climb_response_time must be >= 0")
	if loop_radius < 0.0:
		errors.append("loop_radius must be >= 0 (got %s)" % loop_radius)
	if not (loop_speed_kept > 0.0 and loop_speed_kept <= 1.0):
		errors.append("loop_speed_kept must be within (0, 1] (got %s)" % loop_speed_kept)
	if roll_time < 0.0 or roll_radius < 0.0 or roll_shift < 0.0:
		errors.append("roll_time, roll_radius and roll_shift must be >= 0")


func _validate_bands(errors: PackedStringArray) -> void:
	if band_change_time <= 0.0:
		errors.append("band_change_time must be > 0 (got %s)" % band_change_time)
	if not AltitudeBand.is_valid(min_band) or not AltitudeBand.is_valid(max_band):
		errors.append("min_band/max_band must be valid AltitudeBand values")
	elif min_band > max_band:
		errors.append("min_band must be <= max_band")
	elif start_band < min_band or start_band > max_band:
		errors.append("start_band must be within [min_band, max_band]")
