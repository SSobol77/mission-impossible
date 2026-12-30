# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pictures and cost of the generated land (M8-96, docs/18-wide-land.md):
##   PROBE_OUT=/tmp/land xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . \
##     res://tools/probe_wide_land.tscn -- --slim
## Env: PROBE_MAP=res://.../map.tscn (default M00), PROBE_VIEWS="x,y,z,heading,pitch;..." (default: a flight outwards
## and one view of each kind of place), PROBE_CHART=/tmp/chart.png (the 40 x 40 km from above, also headless).
extends Node3D

const DEFAULT_MAP: String = "res://content/missions/m00/map.tscn"
const CHART_M: float = 25.0
const FLIGHT: String = "0,450,0,45,-8;2600,450,-2600,45,-8;4200,450,-4200,45,-8;9000,900,-9000,45,-12"

var _land: WideLand
var _camera: Camera3D = Camera3D.new()


func _ready() -> void:
	var path: String = OS.get_environment("PROBE_MAP")
	var map: Node3D = (load(path if path != "" else DEFAULT_MAP) as PackedScene).instantiate()
	add_child(map)
	MapWoods.add_to(map)
	var start: int = Time.get_ticks_usec()
	_land = WideLand.create(map)
	if _land == null:
		printerr("no generated land: run with -- --slim")
		get_tree().quit(1)
		return
	add_child(_land)
	print("ground and places: %.0f ms" % ((Time.get_ticks_usec() - start) / 1000.0))
	_report()
	if OS.get_environment("PROBE_CHART") != "":
		_chart(OS.get_environment("PROBE_CHART"))
	_camera.fov = 50.0
	_camera.far = 12000.0
	add_child(_camera)
	_camera.current = true
	_cost()
	if DisplayServer.get_name() != "headless":
		await _shoot()
	get_tree().quit()


func _report() -> void:
	var count: Dictionary[String, int] = {}
	for place: WidePlaces.Place in _land.ground.places.places:
		var kind: String = WidePlaces.Kind.keys()[place.kind]
		count[kind] = count.get(kind, 0) + 1
	print(
		(
			"places %s, roads %d, bridges %d"
			% [count, _land.ground.places.roads.size(), _land.ground.places.bridges.size()]
		)
	)


## Time that one chunk of each detail takes, in a single thread.
func _cost() -> void:
	for detail: int in 4:
		var start: int = Time.get_ticks_usec()
		for i: int in 3:
			WideChunk.new(_land.ground, Vector2i(4 + i, 3), detail as WideChunk.Detail).build()
		print("chunk %s: %.1f ms" % [WideChunk.Detail.keys()[detail], (Time.get_ticks_usec() - start) / 3000.0])
	var query: int = Time.get_ticks_usec()
	for i: int in 2000:
		_land.ground.height_at(5000.0 + i * 7.0, -4000.0 - i * 3.0)
	print("height_at outside: %.1f us" % ((Time.get_ticks_usec() - query) / 2000.0))


func _views() -> PackedStringArray:
	var given: String = OS.get_environment("PROBE_VIEWS")
	if given != "":
		return given.split(";", false)
	var out: PackedStringArray = FLIGHT.split(";")
	var seen: Dictionary[int, bool] = {}
	for place: WidePlaces.Place in _land.ground.places.places:
		if seen.has(place.kind) or place.at.length() > 19000.0:
			continue
		seen[place.kind] = true
		var from: Vector2 = (
			place.at + Vector2.from_angle(place.turn + 0.35) * (1150.0 if place.radius > 225.0 else 700.0)
		)
		out.append(
			"%f,%f,%f,%f,-14" % [from.x, place.level + 260.0, from.y, rad_to_deg((place.at - from).angle()) + 90.0]
		)
	if not _land.ground.places.bridges.is_empty():
		var bridge: WidePlaces.Bridge = _land.ground.places.bridges[0]
		out.append("%f,%f,%f,%f,-12" % [bridge.at.x - 300.0, bridge.at.y + 90.0, bridge.at.z + 300.0, 45.0])
	return out


func _shoot() -> void:
	var number: int = 0
	for view: String in _views():
		var v: PackedFloat64Array = view.split_floats(",")
		_camera.position = Vector3(v[0], v[1], v[2])
		_camera.rotation = Vector3(deg_to_rad(v[4]), -deg_to_rad(v[3]), 0.0)
		var start: int = Time.get_ticks_usec()
		_land.prepare(_camera.position)
		var built: float = (Time.get_ticks_usec() - start) / 1000.0
		for i: int in 14:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%02d.png" % [OS.get_environment("PROBE_OUT"), number])
		print(
			(
				"view %d: %d chunks, %.0f ms, %d draw calls, %d primitives"
				% [
					number,
					_land.chunk_count(),
					built,
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
				]
			)
		)
		number += 1


## The land from above: relief shading, water, woods, roads (yellow), streets, railways (black), stations and places;
## 25 m per pixel.
func _chart(out: String) -> void:
	var side: int = 1680
	var image: Image = Image.create_empty(side, side, false, Image.FORMAT_RGB8)
	var ground: WideGround = _land.ground
	for j: int in side:
		for i: int in side:
			var x: float = (i - side / 2) * CHART_M
			var z: float = (j - side / 2) * CHART_M
			var near: Array[WidePlaces.Place] = ground.places.near(Rect2(x, z, 0.0, 0.0))
			var height: float = ground.node_height(x, z, near)
			var wet: float = ground.water(x, z, near)
			var slope: float = height - ground.node_height(x + 50.0, z + 50.0, near)
			var tone: Color = Color(0.35, 0.5, 0.25).lerp(Color(0.55, 0.45, 0.35), clampf(height / 300.0, 0.0, 1.0))
			tone = tone.lerp(Color.WHITE, clampf((height - 350.0) / 150.0, 0.0, 1.0))
			tone = tone.lerp(Color(0.08, 0.25, 0.1), 0.7 * ground.wood(x, z, height, wet, near))
			tone = tone.lightened(clampf(-slope * 0.02, 0.0, 0.5)).darkened(clampf(slope * 0.02, 0.0, 0.6))
			image.set_pixel(i, j, Color(0.1, 0.3, 0.6) if wet > 0.0 else tone)
	for road: WidePlaces.Road in ground.places.roads:
		var ink: Color = Color.BLACK if road.kind == WidePlaces.RoadKind.RAIL else Color(1.0, 0.9, 0.4)
		for i: int in road.points.size() - 1:
			var steps: int = ceili(road.points[i].distance_to(road.points[i + 1]) / (CHART_M * 0.6))
			for k: int in steps:
				_dot(image, road.points[i].lerp(road.points[i + 1], float(k) / steps), ink, 1)
	for place: WidePlaces.Place in ground.places.places:
		_dot(image, place.at, Color.from_hsv(place.kind / 6.0, 0.9, 1.0), 4)
	for station: Vector3 in ground.places.stations.values():
		_dot(image, Vector2(station.x, station.y), Color.WHITE, 4)
	for bridge: WidePlaces.Bridge in ground.places.bridges:
		_dot(image, Vector2(bridge.at.x, bridge.at.z), Color.RED, 4)
	image.save_png(out)


static func _dot(image: Image, at: Vector2, color: Color, size: int) -> void:
	var middle: Vector2i = Vector2i((at / CHART_M).round()) + image.get_size() / 2
	image.fill_rect(Rect2i(middle - Vector2i.ONE * (size / 2), Vector2i.ONE * size), color)
