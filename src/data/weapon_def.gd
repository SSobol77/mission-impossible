# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Static definition of one weapon (docs/04-aircraft-units.md §4, §6). Lives in
## `content/weapons/*.tres`; referenced from AircraftDef / unit definitions by `id`.
## Units: metres, seconds, degrees; damage in abstract HP.
##
## Band rules (docs/03-architecture.md §4.3): a projectile may hit a target only if
## - the target band is in `target_band_mask` (absolute, e.g. AA flak: LOW|MID), and
## - the band distance shooter→target is <= `band_reach` (relative; -1 = any band).
class_name WeaponDef
extends Resource

enum Kind { GUN = 0, MISSILE = 1, BOMB = 2, ROCKET = 3, FLAK = 4 }

## Bit per AltitudeBand.Band (1 << band).
const BAND_MASK_LOW: int = 1 << AltitudeBand.Band.LOW
const BAND_MASK_MID: int = 1 << AltitudeBand.Band.MID
const BAND_MASK_HIGH: int = 1 << AltitudeBand.Band.HIGH
## Share of the range that is left straight up, and height difference that never matters (that of the bands).
const STEEP_SHARE: float = 0.6
const BANDS_REACH_M: float = 500.0
const BAND_MASK_ALL: int = BAND_MASK_LOW | BAND_MASK_MID | BAND_MASK_HIGH
const ANY_BAND: int = -1

@export_group("Identity")
@export var id: StringName = &""
@export var name_key: StringName = &""
@export var kind: Kind = Kind.GUN

@export_group("Damage")
@export_range(0.0, 10000.0) var damage: float = 8.0
## Matches DamageInfo.Type ordinals: 0 bullet, 1 explosive, 2 missile.
@export_range(0, 2) var damage_type: int = 0
## Splinters find the weak spots: armour does not reduce the damage. For weapons with little damage per hit, whose
## hits would otherwise all shrink to `Health.MIN_DAMAGE` (flak, M8-42).
@export var ignores_armor: bool = false

@export_group("Ballistics")
## Rounds per second while the trigger is held.
@export_range(0.0, 100.0, 0.1, "suffix:rps") var fire_rate: float = 14.0
@export_range(1.0, 5000.0, 1.0, "suffix:m") var range_m: float = 650.0
## Muzzle speed relative to the shooter; the shooter's velocity is added at launch.
@export_range(1.0, 3000.0, 1.0, "suffix:m/s") var projectile_speed: float = 600.0
## Full cone angle of the random spread (seeded RNG).
@export_range(0.0, 45.0, 0.05, "suffix:deg") var spread_deg: float = 1.2
## Hit thickness added to the target radius in the swept test.
@export_range(0.0, 20.0, 0.05, "suffix:m") var projectile_radius: float = 0.5
## Half-angle of the aim-assist cone: the muzzle may rotate up to this far toward the intercept
## direction of a target inside it (Settings controls/aim_assist), and auto-fire needs a target
## inside it (controls/auto_fire).
@export_range(0.0, 30.0, 0.1, "suffix:deg") var aim_assist_cone_deg: float = 6.0
## Rounds per sortie; 0 = unlimited (MG).
@export_range(0, 10000) var ammo: int = 0

@export_group("Guidance (missiles)")
## Seconds the target must stay inside the seeker cone before launch is allowed.
@export_range(0.0, 10.0, 0.05, "suffix:s") var lock_time: float = 0.0
## Half-angle of the seeker cone around the nose while locking, and of the missile seeker in flight.
@export_range(0.0, 90.0, 0.5, "suffix:deg") var seeker_cone_deg: float = 0.0
## Proportional-navigation constant N (turn rate = N × line-of-sight rate).
@export_range(0.0, 8.0, 0.1) var navigation_constant: float = 3.5
@export_range(0.0, 720.0, 1.0, "suffix:deg/s") var max_turn_rate: float = 0.0
## Motor burn time; the missile self-destructs harmlessly when it runs out.
@export_range(0.0, 60.0, 0.1, "suffix:s") var fuel_time: float = 0.0
## Probability that a missile ignores a flare. P(decoyed) per missile = 1 - decoy_resistance.
@export_range(0.0, 1.0, 0.01) var decoy_resistance: float = 1.0

@export_group("Bombs")
## Blast radius of a bomb; damage falls off linearly from `damage` at the centre to 0 at the rim.
@export_range(0.0, 200.0, 0.5, "suffix:m") var blast_radius_m: float = 0.0
## Downward acceleration of a released bomb (arcade value, not 9.81).
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var fall_gravity: float = 30.0
## Bands the carrier may release from (bombs: LOW|MID).
@export_flags("LOW", "MID", "HIGH") var release_band_mask: int = BAND_MASK_ALL
## Guided glide bomb (Bomber T3, M4-08): after release the carrier's turn input steers the bomb
## sideways (perpendicular to its release velocity) with up to `steer_accel`, the sideways speed
## capped at `max_steer_speed`.
@export var guided: bool = false
@export_range(0.0, 200.0, 0.5, "suffix:m/s²") var steer_accel: float = 0.0
@export_range(0.0, 200.0, 0.5, "suffix:m/s") var max_steer_speed: float = 0.0
## Share of the wind a falling bomb picks up (M7-02): it leaves with the carrier's ground velocity
## plus `wind_drift` × wind (BombPool.release_velocity); 0 = wind has no extra effect on the bomb.
@export_range(0.0, 2.0, 0.05) var wind_drift: float = 0.5

@export_group("Model")
## Store hung on the aircraft and munition in flight (art bible §7, M4-12), per faction; null = the
## weapon has no visible store (guns, flak). `store_model_red` null = use the Blue model.
@export var store_model_blue: PackedScene
@export var store_model_red: PackedScene
## Barrels that fire in turn; the aircraft shows as many (M8-53). `fire_rate` is that of all barrels together.
@export_range(1, 8) var barrels: int = 1

@export_group("Band rules")
## Air weapons hit aircraft; ground-attack weapons (bombs, rockets) hit ground units.
@export var hits_air: bool = true
@export var hits_ground: bool = false
@export_range(-1, 2) var band_reach: int = 0
## Guns of aircraft: hits are decided by the height of the round instead of `band_reach` (0 = the band
## rules decide). A pilot's guns fire along the flight path; the guns of AI pilots and turrets, which
## fly level at the height of a band, swing up to this angle above or below the horizon.
@export_range(0.0, 60.0, 0.5, "suffix:deg") var max_elevation_deg: float = 0.0
## Height difference at which such a round still hits, on top of the target's radius.
@export_range(0.0, 50.0, 0.5, "suffix:m") var hit_height_m: float = 0.0
@export_flags("LOW", "MID", "HIGH") var target_band_mask: int = BAND_MASK_ALL


## Seconds a projectile lives before it expires harmlessly (missiles: motor burn time).
func lifetime() -> float:
	if kind == Kind.MISSILE and fuel_time > 0.0:
		return fuel_time
	return range_m / projectile_speed


## Seconds between rounds.
func fire_interval() -> float:
	return 1.0 / fire_rate if fire_rate > 0.0 else INF


## The store model for an aircraft of `team` (Red falls back to the Blue model); null = none.
func store_model(team: Team.Faction) -> PackedScene:
	if team == Team.Faction.RED and store_model_red != null:
		return store_model_red
	return store_model_blue


## True when a bomb may be released from `band`.
func can_release_from(band: AltitudeBand.Band) -> bool:
	return (release_band_mask & (1 << int(band))) != 0


## True when hits on a target depend on the height of the round instead of the band distance. `NAN` =
## unknown height; ground units stand at height 0 (`CombatTarget.aim_height`).
func uses_height(shooter_height: float, target_height: float) -> bool:
	return max_elevation_deg > 0.0 and not is_nan(shooter_height + target_height)


## False for a target so far above or below that the weapon cannot get there. Only above the height bands, where the
## bands say nothing any more (M8-101); `NAN` = unknown height.
func reaches_up(rise: float) -> bool:
	return is_nan(rise) or absf(rise) <= maxf(range_m * STEEP_SHARE, BANDS_REACH_M)


## True when the weapon may engage targets in `band` at all.
func targets_band(band: AltitudeBand.Band) -> bool:
	return (target_band_mask & (1 << int(band))) != 0


## Band rule check (see class doc).
func can_hit_band(shooter_band: AltitudeBand.Band, target_band: AltitudeBand.Band) -> bool:
	if not targets_band(target_band):
		return false
	return band_reach == ANY_BAND or AltitudeBand.distance(shooter_band, target_band) <= band_reach


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if not (damage > 0.0):
		errors.append("damage must be > 0 (got %s)" % damage)
	if damage_type < 0 or damage_type > 2:
		errors.append("damage_type must be 0..2 (got %d)" % damage_type)
	if not (fire_rate > 0.0):
		errors.append("fire_rate must be > 0 (got %s)" % fire_rate)
	if not (range_m > 0.0) or not (projectile_speed > 0.0):
		errors.append("range_m and projectile_speed must be > 0")
	if spread_deg < 0.0 or spread_deg > 45.0:
		errors.append("spread_deg must be within [0, 45] (got %s)" % spread_deg)
	if aim_assist_cone_deg < 0.0 or aim_assist_cone_deg > 30.0:
		errors.append("aim_assist_cone_deg must be within [0, 30] (got %s)" % aim_assist_cone_deg)
	if projectile_radius < 0.0:
		errors.append("projectile_radius must be >= 0 (got %s)" % projectile_radius)
	if max_elevation_deg < 0.0 or max_elevation_deg > 60.0 or hit_height_m < 0.0:
		errors.append("max_elevation_deg must be within [0, 60] and hit_height_m >= 0")
	if ammo < 0:
		errors.append("ammo must be >= 0 (got %d)" % ammo)
	if band_reach < ANY_BAND or band_reach > AltitudeBand.COUNT - 1:
		errors.append("band_reach must be -1..%d (got %d)" % [AltitudeBand.COUNT - 1, band_reach])
	if kind == Kind.MISSILE:
		if not (lock_time > 0.0) or not (seeker_cone_deg > 0.0):
			errors.append("missile needs lock_time > 0 and seeker_cone_deg > 0")
		if not (max_turn_rate > 0.0) or not (fuel_time > 0.0) or not (navigation_constant > 0.0):
			errors.append("missile needs max_turn_rate, fuel_time and navigation_constant > 0")
		if decoy_resistance < 0.0 or decoy_resistance > 1.0:
			errors.append("decoy_resistance must be within [0, 1] (got %s)" % decoy_resistance)
	if kind == Kind.BOMB:
		if not (blast_radius_m > 0.0) or not (fall_gravity > 0.0):
			errors.append("bomb needs blast_radius_m and fall_gravity > 0")
		if (release_band_mask & BAND_MASK_ALL) == 0:
			errors.append("bomb needs a non-empty release_band_mask")
		if wind_drift < 0.0 or wind_drift > 2.0:
			errors.append("bomb wind_drift must be within [0, 2] (got %s)" % wind_drift)
		if guided and (not (steer_accel > 0.0) or not (max_steer_speed > 0.0)):
			errors.append("guided bomb needs steer_accel and max_steer_speed > 0")
	elif guided:
		errors.append("only bombs can be guided")
	if not hits_air and not hits_ground:
		errors.append("weapon must hit air, ground or both")
	if (target_band_mask & BAND_MASK_ALL) == 0 or (target_band_mask & ~BAND_MASK_ALL) != 0:
		errors.append("target_band_mask must be a non-empty subset of LOW|MID|HIGH (got %d)" % target_band_mask)
	return errors
