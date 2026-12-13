# SPDX-License-Identifier: GPL-2.0-only
## Shared logic of map markers (M3-02): `SpawnMarker3D`, `AreaMarker3D`, `CapturePoint3D` (all
## `MapMarker3D`) and `LanePath3D` (a `Path3D`). Missions reference them by `marker_id`, which must be
## unique within a map scene (docs/05-campaign-missions.md §4 rule 2).
##
## A node is a marker when it has a `map_marker_id()` method. Editor visuals are internal children
## (never saved), coloured by team.
class_name MapMarkers
extends RefCounted

const TEAM_COLORS: Array[Color] = [Color(0.2, 0.5, 1.0), Color(1.0, 0.3, 0.2), Color(0.95, 0.85, 0.3)]
const VISUAL_NAME: StringName = &"_EditorVisual"


static func is_marker(node: Node) -> bool:
	return node != null and node.has_method(&"map_marker_id")


static func id_of(node: Node) -> StringName:
	var value: Variant = node.call(&"map_marker_id")
	return value if value is StringName else &""


static func team_color(team: Team.Faction) -> Color:
	return TEAM_COLORS[clampi(team, 0, TEAM_COLORS.size() - 1)]


## Heading in degrees of a marker's forward (-Z), FlightModel convention (0 = -Z, clockwise from above).
static func heading_of(marker: Node3D) -> float:
	var forward: Vector3 = -marker.global_transform.basis.z
	return wrapf(rad_to_deg(atan2(forward.x, -forward.z)), 0.0, 360.0)


## True when `point` (ground plane) lies in an area-like marker: AreaMarker3D, CapturePoint3D, or a
## SpawnMarker3D's spread circle. Other nodes (null, lanes) contain nothing.
static func area_contains(marker: Node, point: Vector2) -> bool:
	if marker is AreaMarker3D:
		return (marker as AreaMarker3D).contains_ground(point)
	if marker is CapturePoint3D:
		return (marker as CapturePoint3D).contains_ground(point)
	if marker is SpawnMarker3D:
		var spawn: SpawnMarker3D = marker
		return spawn.ground_position().distance_to(point) <= spawn.spread_radius
	return false


## Every marker under `root` (depth-first, `root` included).
static func collect(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	if root == null:
		return out
	if is_marker(root):
		out.append(root)
	for child: Node in root.get_children():
		out.append_array(collect(child))
	return out


## marker_id -> marker node; with duplicates the first one in tree order wins.
static func by_id(root: Node) -> Dictionary[StringName, Node]:
	var out: Dictionary[StringName, Node] = {}
	for marker: Node in collect(root):
		var marker_id: StringName = id_of(marker)
		if marker_id != &"" and not out.has(marker_id):
			out[marker_id] = marker
	return out


## Sorted unique marker ids under `root`.
static func ids(root: Node) -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(by_id(root).keys())
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Marker ids of a packed scene read from its SceneState, without instantiating it (validator).
## Covers markers stored in the scene itself, not inside nested instanced scenes.
static func ids_in_packed_scene(scene: PackedScene) -> Array[StringName]:
	var out: Array[StringName] = []
	if scene == null:
		return out
	var state: SceneState = scene.get_state()
	for i: int in state.get_node_count():
		for p: int in state.get_node_property_count(i):
			if state.get_node_property_name(i, p) == &"marker_id":
				var value: Variant = state.get_node_property_value(i, p)
				if value is StringName and value != &"" and not out.has(value):
					out.append(value)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


## Ids used by more than one marker under `root`.
static func duplicates(root: Node) -> Array[StringName]:
	var seen: Dictionary[StringName, int] = {}
	for marker: Node in collect(root):
		var marker_id: StringName = id_of(marker)
		if marker_id != &"":
			seen[marker_id] = seen.get(marker_id, 0) + 1
	var out: Array[StringName] = []
	for marker_id: StringName in seen:
		if seen[marker_id] > 1:
			out.append(marker_id)
	return out


## Scene root a marker belongs to: the edited scene in the editor, else its owner, else the tree root.
static func scene_root_of(marker: Node) -> Node:
	if marker.owner != null:
		return marker.owner
	if marker.is_inside_tree() and Engine.is_editor_hint():
		var edited: Node = marker.get_tree().edited_scene_root
		if edited != null:
			return edited
	var top: Node = marker
	while top.get_parent() != null and not (top.get_parent() is Window):
		top = top.get_parent()
	return top


## Configuration warnings shared by every marker type.
static func warnings_for(marker: Node) -> PackedStringArray:
	var warnings: PackedStringArray = PackedStringArray()
	var marker_id: StringName = id_of(marker)
	if marker_id == &"":
		warnings.append("marker_id is empty: missions cannot reference this marker.")
		return warnings
	var count: int = 0
	for other: Node in collect(scene_root_of(marker)):
		if id_of(other) == marker_id:
			count += 1
	if count > 1:
		warnings.append(
			"Duplicate marker_id '%s': %d markers in this map use it; ids must be unique." % [marker_id, count]
		)
	return warnings


## Re-evaluates warnings of every marker in the scene (after an id change).
static func refresh_scene_warnings(marker: Node) -> void:
	if not marker.is_inside_tree():
		return
	for other: Node in collect(scene_root_of(marker)):
		other.update_configuration_warnings()


## Unshaded, transparent, double-sided material for editor visuals.
static func visual_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.no_depth_test = true
	material.albedo_color = Color(color, 0.55)
	return material


## Replaces the internal editor visual of `marker` with `mesh` (editor only; never saved).
static func set_visual(marker: Node3D, mesh: Mesh, color: Color) -> void:
	if not Engine.is_editor_hint():
		return
	var visual: MeshInstance3D = marker.get_node_or_null(NodePath(String(VISUAL_NAME))) as MeshInstance3D
	if visual == null:
		visual = MeshInstance3D.new()
		visual.name = VISUAL_NAME
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marker.add_child(visual, false, Node.INTERNAL_MODE_FRONT)
	visual.mesh = mesh
	visual.material_override = visual_material(color)
