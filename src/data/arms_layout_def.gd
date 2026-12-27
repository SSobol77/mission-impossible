# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Where the arms sit on one airframe (M8-53, docs/04 "Arms on the airframe"): pylons under the wings, barrels of the
## fixed guns, gun turrets and the bomb bay, all in the space of the model (metres, forward = -Z).
##
## Measured on the model by `tools/gen_arms_layouts.py` and stored in `content/arms/*.tres`. The same layout serves the
## hangar and the flight, and the capacity it gives (`capacity()`) limits what an aircraft may carry outside.
class_name ArmsLayoutDef
extends Resource

## Mount of a turret: on the back, under the belly or in the tail.
enum Mount { DORSAL = 0, VENTRAL = 1, TAIL = 2 }
## How a fixed barrel leaves the skin: through a plain port, out of a streamlined blister or on a ball mount.
enum Barrel { PORT = 0, BLISTER = 1, BALL = 2 }

@export var id: StringName = &""
@export_group("Stores")
## Points on the skin under the right wing, inner first; each is mirrored to the left wing.
@export var pylons: PackedVector3Array = PackedVector3Array()
## Point on the skin under the fuselage for the last store of an odd number.
@export var centre: Vector3 = Vector3.ZERO
@export_range(0.05, 1.0, 0.01, "suffix:m") var pylon_height: float = 0.2
## Bombs are carried in the fuselage and fall through its doors; nothing hangs outside.
@export var internal_bay: bool = false
## Middle of the front and rear edge of the bay doors on the skin, and their width.
@export var bay_front: Vector3 = Vector3.ZERO
@export var bay_rear: Vector3 = Vector3.ZERO
@export_range(0.0, 5.0, 0.01, "suffix:m") var bay_width: float = 0.0
@export_group("Guns")
## Muzzles of the fixed forward barrels. A gun with n barrels uses the first n.
@export var muzzles: PackedVector3Array = PackedVector3Array()
## `Barrel` of every muzzle.
@export var barrel_mounts: PackedInt32Array = PackedInt32Array()
@export_range(0.1, 5.0, 0.01, "suffix:m") var barrel_length: float = 0.9
@export_range(0.01, 0.5, 0.005, "suffix:m") var barrel_radius: float = 0.05
## Turret `i` of `AircraftDef.turrets` sits at `turret_points[i]`.
@export var turret_points: PackedVector3Array = PackedVector3Array()
@export var turret_mounts: PackedInt32Array = PackedInt32Array()
@export_range(0.05, 3.0, 0.01, "suffix:m") var turret_radius: float = 0.5


## Most stores that hang outside.
func capacity() -> int:
	return pylons.size() * 2 + (1 if centre != Vector3.ZERO else 0)


## Skin points for `count` stores: symmetric pairs, inner pair first (right, left); an odd one hangs in the middle.
func store_points(count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for point: Vector3 in pylons:
		if out.size() + 1 < count:
			out.append(point)
			out.append(Vector3(-point.x, point.y, point.z))
	if out.size() < count and centre != Vector3.ZERO:
		out.append(centre)
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	if id == &"":
		errors.append("id must not be empty")
	for point: Vector3 in pylons:
		if point.x <= 0.0:
			errors.append("pylons lie under the right wing (x > 0)")
	if turret_points.size() != turret_mounts.size():
		errors.append("turret_points and turret_mounts need the same length")
	if muzzles.size() != barrel_mounts.size():
		errors.append("muzzles and barrel_mounts need the same length")
	if internal_bay and (bay_width <= 0.0 or bay_front.z >= bay_rear.z):
		errors.append("an internal bay needs a width and doors from front to rear")
	return errors
