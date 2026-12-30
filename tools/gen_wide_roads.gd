# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Plans the roads, railways, bridges and stations of the generated land of the slim version (M8-97). Run after changing
## a terrain, a rim or a content/terrain/<biome>.tres (about two minutes for each biome):
##   godot --headless --path . -s tools/gen_wide_roads.gd [-- border_skies ...]  # write content/terrain/roads/
##   godot --headless --path . -s tools/gen_wide_roads.gd -- --check  # exit code 1 when the land has changed
extends SceneTree

const Planner := preload("res://tools/wide_road_planner.gd")
const BIOMES: PackedStringArray = [
	"border_skies", "iron_valley", "ash_coast", "red_citadel", "green_plateau", "death_valley"
]
const OUT: String = "res://content/terrain/roads/%s.tres"
const TEXT: String = """[gd_resource type="Resource" script_class="WideRoadsDef" format=3]

[ext_resource type="Script" path="res://src/data/wide_roads_def.gd" id="1_roads"]

[resource]
script = ExtResource("1_roads")
fingerprint = %d
lines = Array[PackedVector2Array]([%s])
kinds = PackedInt32Array(%s)
bridges = PackedFloat32Array(%s)
stations = PackedVector4Array(%s)
crossings = PackedVector4Array(%s)
patrols = Array[PackedVector2Array]([%s])
"""


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var check: bool = args.has("--check")
	var stale: int = 0
	for biome: String in BIOMES:
		if not check and not args.is_empty() and not args.has(biome):
			continue
		var def: WideLandDef = WideLandDef.of_biome(biome)
		var known: WideRoadsDef = def.roads
		def.roads = null
		var land: WideGround = WideGround.new(def, def.rim)
		var fingerprint: int = WideRoadsDef.fingerprint_of(land)
		if check:
			if known == null or known.fingerprint != fingerprint:
				printerr("stale: %s (run tools/gen_wide_roads.gd)" % (OUT % biome))
				stale += 1
			continue
		_write(biome, land, fingerprint)
	print("wide roads: %s" % ("%d stale" % stale if check else "written"))
	quit(1 if stale > 0 else 0)


func _write(biome: String, land: WideGround, fingerprint: int) -> void:
	var start: int = Time.get_ticks_msec()
	var planner: Planner = Planner.new()
	planner.plan(land)
	var bridges: PackedStringArray = PackedStringArray()
	for bridge: WidePlaces.Bridge in planner.bridges:
		for value: float in [
			bridge.at.x, bridge.at.y, bridge.at.z, bridge.turn, bridge.feet.x, bridge.feet.y, bridge.ramp_end
		]:
			bridges.append(String.num(value, 5))
	var text: String = (
		TEXT
		% [
			fingerprint,
			", ".join(_lines(planner.lines)),
			", ".join(Array(planner.kinds).map(func(kind: int) -> String: return str(kind))),
			", ".join(bridges),
			", ".join(_fours(planner.stations)),
			", ".join(_fours(planner.crossings)),
			", ".join(_lines(planner.patrols)),
		]
	)
	var file: FileAccess = FileAccess.open(OUT % biome, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	var length: PackedFloat32Array = [0.0, 0.0, 0.0]
	for i: int in planner.lines.size():
		for k: int in planner.lines[i].size() - 1:
			length[planner.kinds[i]] += planner.lines[i][k].distance_to(planner.lines[i][k + 1]) / 1000.0
	print(
		(
			"%s: %d km roads, %d km rails, %d bridges, %d stations, %d crossings, %d patrols, %d s"
			% [
				biome,
				length[0],
				length[1],
				planner.bridges.size(),
				planner.stations.size(),
				planner.crossings.size(),
				planner.patrols.size(),
				(Time.get_ticks_msec() - start) / 1000
			]
		)
	)
	for failure: String in planner.failures:
		print("  ", failure)


static func _lines(lines: Array[PackedVector2Array]) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for line: PackedVector2Array in lines:
		var numbers: PackedStringArray = PackedStringArray()
		for point: Vector2 in line:
			numbers.append(String.num(point.x, 1))
			numbers.append(String.num(point.y, 1))
		out.append("PackedVector2Array(%s)" % ", ".join(numbers))
	return out


static func _fours(values: PackedVector4Array) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for value: Vector4 in values:
		for i: int in 4:
			out.append(String.num(value[i], 4))
	return out
