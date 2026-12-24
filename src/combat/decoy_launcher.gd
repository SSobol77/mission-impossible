# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Decoy drone launcher of one aircraft (Scout T3 signature weapon, M4-08; rules in DecoyDef).
##
## Contract:
## - One decoy per secondary press (rising edge) while charges remain and the cooldown is over.
## - The decoy starts at the aircraft's position, height and band with `speed_factor` × its velocity.
## - The launcher owns `charges` pre-built Decoy nodes (added under `parent` by `build`), so every
##   charge can fly at once; `refill()` restores the charges and grounds every decoy.
class_name DecoyLauncher
extends RefCounted

signal launched(decoy: Decoy, charges_left: int)

var definition: DecoyDef
var charges_left: int
var decoys: Array[Decoy] = []

var _cooldown: float = 0.0


func _init(p_definition: DecoyDef) -> void:
	assert(p_definition != null, "DecoyLauncher needs a DecoyDef")
	definition = p_definition
	charges_left = definition.charges


## Creates the decoy nodes under `parent` (spawn time, never in combat).
func build(parent: Node) -> void:
	for i: int in definition.charges:
		var decoy: Decoy = Decoy.new(definition)
		decoy.name = "Decoy%d" % i
		parent.add_child(decoy)
		decoys.append(decoy)


func refill() -> void:
	charges_left = definition.charges
	_cooldown = 0.0
	for decoy: Decoy in decoys:
		decoy.expire()


## Decoys currently flying.
func flying_count() -> int:
	var count: int = 0
	for decoy: Decoy in decoys:
		if decoy.flying:
			count += 1
	return count


## One tick. `pressed` is the rising edge of the secondary input. Returns the launched decoy or null.
func update(delta: float, pressed: bool, muzzle: MuzzleState, height: float, pool: ProjectilePool) -> Decoy:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if not pressed or charges_left <= 0 or _cooldown > 0.0:
		return null
	var decoy: Decoy = _free_decoy()
	if decoy == null:
		return null
	decoy.launch(muzzle.team, muzzle.origin, height, muzzle.band, muzzle.velocity * definition.speed_factor, pool)
	charges_left -= 1
	_cooldown = definition.cooldown_s
	launched.emit(decoy, charges_left)
	return decoy


func _free_decoy() -> Decoy:
	for decoy: Decoy in decoys:
		if not decoy.flying:
			return decoy
	return null
