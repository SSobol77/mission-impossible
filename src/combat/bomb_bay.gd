# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Bomb release logic of one aircraft (M4-02): ammo, release cadence and the band rule.
##
## Contract:
## - One bomb per trigger press (rising edge), at most one per `weapon.fire_interval()`.
## - Release only from bands in `weapon.release_band_mask` (bombs: LOW/MID); a press in another
##   band (or during a band change into it) emits `rejected(REASON_BAND)` and releases nothing.
## - `impact_preview()` is the exact ballistic impact point for a release now (BombPool formula),
##   i.e. what the HUD bomb sight draws.
class_name BombBay
extends RefCounted

signal released(slot: int, ammo_left: int)
signal rejected(reason: StringName)

const REASON_BAND: StringName = &"band"
const REASON_EMPTY: StringName = &"empty"
const REASON_COOLDOWN: StringName = &"cooldown"
const REASON_POOL_FULL: StringName = &"pool_full"

var weapon: WeaponDef
var capacity: int
var ammo_left: int
var released_total: int = 0

var _cooldown: float = 0.0


func _init(p_weapon: WeaponDef, p_capacity: int) -> void:
	assert(p_weapon != null and p_weapon.kind == WeaponDef.Kind.BOMB, "BombBay needs a bomb WeaponDef")
	assert(p_capacity > 0, "BombBay capacity must be > 0")
	weapon = p_weapon
	capacity = p_capacity
	ammo_left = p_capacity


func refill() -> void:
	ammo_left = capacity
	_cooldown = 0.0


func can_release(band: AltitudeBand.Band) -> bool:
	return weapon.can_release_from(band)


## Ground point a bomb released now from `muzzle` at `height` would hit, in the current wind.
func impact_preview(muzzle: MuzzleState, height: float) -> Vector2:
	var velocity: Vector2 = BombPool.release_velocity(muzzle.velocity, weapon, WeatherState.wind_now())
	return muzzle.origin + velocity * fall_seconds(muzzle, height)


## Time that such a bomb falls, s.
func fall_seconds(muzzle: MuzzleState, height: float) -> float:
	var velocity: Vector2 = BombPool.release_velocity(muzzle.velocity, weapon, WeatherState.wind_now())
	return BombPool.landing_time(muzzle.origin, velocity, height, weapon.fall_gravity, muzzle.relief)


## One tick. `pressed` is the rising edge of the trigger. Returns the released slot or -1.
func update(delta: float, pressed: bool, muzzle: MuzzleState, height: float, pool: BombPool) -> int:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if not pressed:
		return -1
	var reason: StringName = &""
	if not can_release(muzzle.band):
		reason = REASON_BAND
	elif ammo_left <= 0:
		reason = REASON_EMPTY
	elif _cooldown > 0.0:
		reason = REASON_COOLDOWN
	elif pool == null:
		reason = REASON_POOL_FULL
	if reason != &"":
		rejected.emit(reason)
		return -1
	var slot: int = pool.drop(weapon, muzzle, height)
	if slot < 0:
		rejected.emit(REASON_POOL_FULL)
		return -1
	ammo_left -= 1
	released_total += 1
	_cooldown = weapon.fire_interval()
	released.emit(slot, ammo_left)
	return slot
