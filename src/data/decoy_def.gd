# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Decoy drone (Scout T3 signature weapon, docs/04-aircraft-units.md §1, M4-08): a secondary press
## launches a small drone that flies on at the scout's band and heading for `lifetime_s`. Enemy AA
## guns and SAM sites in range switch to the nearest decoy (it "draws AA fire"), and each missile
## already guiding on the launcher switches to the decoy with `missile_lure_chance` (M4-11, seeded
## roll per missile). A decoy can be shot down. Values live in `content/abilities/*.tres`.
class_name DecoyDef
extends Resource

@export var id: StringName = &""
## Decoys per sortie (refilled on rearm / respawn).
@export_range(1, 16) var charges: int = 2
@export_range(0.5, 60.0, 0.1, "suffix:s") var lifetime_s: float = 6.0
@export_range(1, 1000) var max_hp: int = 30
## Hit radius of the decoy (CombatTarget).
@export_range(0.5, 30.0, 0.1, "suffix:m") var radius_m: float = 4.0
## Minimum time between two launches.
@export_range(0.0, 30.0, 0.1, "suffix:s") var cooldown_s: float = 1.0
## Decoy speed as a fraction of the launcher's speed at launch (same heading).
@export_range(0.1, 2.0, 0.01) var speed_factor: float = 0.9
## Probability that a missile guiding on the launcher follows the decoy instead (docs/04 §5: 80 %).
@export_range(0.0, 1.0, 0.01) var missile_lure_chance: float = 0.8
## Visual model (glTF scene); null draws nothing (tests).
@export var model: PackedScene


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	if charges < 1:
		errors.append("charges must be >= 1 (got %d)" % charges)
	if not (lifetime_s > 0.0) or not (radius_m > 0.0) or not (speed_factor > 0.0):
		errors.append("lifetime_s, radius_m and speed_factor must be > 0")
	if max_hp < 1:
		errors.append("max_hp must be >= 1 (got %d)" % max_hp)
	if missile_lure_chance < 0.0 or missile_lure_chance > 1.0:
		errors.append("missile_lure_chance must be within [0, 1]")
	if cooldown_s < 0.0:
		errors.append("cooldown_s must be >= 0 (got %s)" % cooldown_s)
	return errors
