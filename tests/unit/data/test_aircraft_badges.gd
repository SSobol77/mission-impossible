# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The clan badge painted by `pal_neu_airframe.gdshader` lies in the middle of the fuselage side (M8-50).
extends GdUnitTestSuite

const BADGE: StringName = &"body_badge"
## Largest distance of the badge from the middle of the fuselage, as a part of its height.
const TOLERANCE: float = 0.12
## Points nearer to the middle plane are left out: aerial wires run along it over the fuselage.
const WIRE: float = 0.08
const PARTS_WITHOUT_BADGE: PackedStringArray = ["Propeller", "Gear", "Wheel"]


## Highest and lowest point of the model where the plane at `z` cuts it.
func _cut(model: Node3D, z: float) -> Vector2:
	var low: float = INF
	var high: float = -INF
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		var part: MeshInstance3D = node as MeshInstance3D
		if _is_other_part(String(part.name)):
			continue
		var to_model: Transform3D = part.transform
		var parent: Node3D = part.get_parent() as Node3D
		while parent != null and parent != model:
			to_model = parent.transform * to_model
			parent = parent.get_parent() as Node3D
		var faces: PackedVector3Array = part.mesh.get_faces()
		for i: int in faces.size():
			var from: Vector3 = to_model * faces[i]
			var to: Vector3 = to_model * faces[i + 1 if i % 3 < 2 else i - 2]
			if (from.z - z) * (to.z - z) >= 0.0:
				continue
			var at: Vector3 = from.lerp(to, (z - from.z) / (to.z - from.z))
			if absf(at.x) < WIRE:
				continue
			low = minf(low, at.y)
			high = maxf(high, at.y)
	return Vector2(low, high)


func _is_other_part(part: String) -> bool:
	for other: String in PARTS_WITHOUT_BADGE:
		if part.contains(other):
			return true
	return false


func test_the_badge_is_in_the_middle_of_the_fuselage() -> void:
	var checked: int = 0
	for file: String in DirAccess.get_files_at("res://content/aircraft"):
		if file.get_extension() != "tres":
			continue
		var def: AircraftDef = load("res://content/aircraft/" + file) as AircraftDef
		if def == null or def.model_scene == null:
			continue
		var model: Node3D = auto_free(def.model_scene.instantiate())
		var parts: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
		var paint: ShaderMaterial = (parts[0] as MeshInstance3D).get_active_material(0) as ShaderMaterial
		var value: Variant = null
		if paint != null:
			value = paint.get_shader_parameter(BADGE)
		if value is not Vector3:
			continue
		var badge: Vector3 = value
		if badge.z <= 0.0:
			continue
		var body: Vector2 = _cut(model, badge.x)
		var height: float = body.y - body.x
		var where: String = "%s: badge at y %.2f, fuselage %.2f to %.2f" % [def.id, badge.y, body.x, body.y]
		assert_float(absf(badge.y - (body.x + body.y) * 0.5)).override_failure_message(where).is_less(
			height * TOLERANCE
		)
		assert_float(badge.z * 2.0).override_failure_message(where).is_less(height)
		checked += 1
	assert_int(checked).is_equal(11)
