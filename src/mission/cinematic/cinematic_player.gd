# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CinematicPlayer
extends Node3D
## Plays a `CinematicDef` in real time (M7-11, docs/assets/12-vfx-animation-video.md §6).
##
## `setup(def)` instantiates the map, applies the weather (MissionWeather), creates the camera, the
## actor models and an FxPool, and bakes everything into ONE Animation of an AnimationPlayer:
## - camera position, rotation (quaternion) and FOV tracks sampled every `SAMPLE_S` along each shot,
##   with a key just before every cut so shots do not blend into each other;
## - per actor copy: position, rotation and visibility tracks along its path;
## - method tracks for the subtitle lines (`line_changed`) and the effects (`FxPool.play_at`).
## The cinematic then runs at the active quality tier like a mission (render scale, shadows, FX tier).
## Presentation only: nothing here touches gameplay state; it is skipped with `skip()`.

## Emitted when a line starts (`text_key` empty = clear the subtitle).
signal line_changed(text_key: StringName, speaker_key: StringName, style: CinematicLineDef.Style)
signal finished

const ANIMATION: StringName = &"cinematic"
const LIBRARY: StringName = &""
const SAMPLE_S: float = 0.1
## Key placed this long before a cut, so the camera holds its pose until the next shot starts.
const CUT_EPSILON_S: float = 0.001

var def: CinematicDef
var map: Node3D
var camera: Camera3D
var animation_player: AnimationPlayer
var fx: FxPool
var weather: MissionWeather
## Actor copies in actor order (copy 0 of actor 0, copy 1 of actor 0, ...).
var actor_nodes: Array[Node3D] = []
var done: bool = false
var _markers: Dictionary[StringName, Node] = {}


func setup(p_def: CinematicDef) -> void:
	def = p_def
	map = def.map_scene.instantiate() as Node3D
	map.name = "Map"
	add_child(map)
	MapWoods.add_to(map)
	_markers = MapMarkers.by_id(map)
	if def.weather != null:
		weather = MissionWeather.new()
		weather.name = "Weather"
		add_child(weather)
		weather.setup(def.weather, map)
		weather.set_physics_process(false)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.far = 6000.0
	add_child(camera)
	camera.make_current()
	fx = FxPool.new()
	fx.name = "FxPool"
	fx.tier = FxTier.from_quality(Quality.current_tier())
	fx.max_emitters = Quality.current_profile().max_fx_emitters
	fx.listener = camera
	add_child(fx)
	var actors: Node3D = Node3D.new()
	actors.name = "Actors"
	add_child(actors)
	for actor: CinematicActorDef in def.actors:
		for i: int in actor.count:
			# The columns of the cinematics are those of the enemy.
			var node: Node3D = VehiclePaint.build(actor.model_of(i), Team.Faction.RED)
			node.scale = Vector3.ONE * actor.scale
			node.visible = not actor.hide_outside
			actors.add_child(node)
			actor_nodes.append(node)
	animation_player = AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	# Subtitles and effects fire in the frame their key is passed (not deferred to idle time).
	animation_player.callback_mode_method = AnimationMixer.ANIMATION_CALLBACK_MODE_METHOD_IMMEDIATE
	add_child(animation_player)
	var library: AnimationLibrary = AnimationLibrary.new()
	library.add_animation(ANIMATION, build_animation())
	animation_player.add_animation_library(LIBRARY, library)
	animation_player.animation_finished.connect(_on_animation_finished)


func play() -> void:
	if def.music != null:
		Music.play(def.music)
	animation_player.play(ANIMATION)


## Current position in the cinematic (seconds).
func time() -> float:
	return animation_player.current_animation_position if animation_player.is_playing() else 0.0


## Jumps to `time` (tests and the capture tool); method tracks between are not called.
func seek(at: float) -> void:
	if animation_player.assigned_animation != ANIMATION:
		animation_player.assigned_animation = ANIMATION
	animation_player.seek(at, true)


func skip() -> void:
	if done:
		return
	animation_player.stop()
	_finish()


## World position of `marker + offset` (map origin for an empty or unknown marker).
func point(marker: StringName, offset: Vector3) -> Vector3:
	var node: Node3D = _marker(marker) as Node3D
	var base: Vector3 = node.global_position if node != null else Vector3.ZERO
	return base + offset


func _marker(id: StringName) -> Node:
	if not _markers.has(id):
		return null
	var node: Node = _markers[id]
	return node


## World points of an actor's path.
func actor_path(actor: CinematicActorDef) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if actor.lane != &"":
		var lane: LanePath3D = _marker(actor.lane) as LanePath3D
		if lane != null:
			for p: Vector3 in lane.world_points():
				out.append(p + actor.lane_offset)
		if actor.reverse:
			out.reverse()
		return out
	for i: int in actor.markers.size():
		out.append(point(actor.markers[i], actor.offsets[i]))
	return out


## Camera transform of `shot` at shot-relative progress `t` (0..1).
func shot_transform(shot: CinematicShotDef, t: float) -> Transform3D:
	var k: float = smoothstep(0.0, 1.0, t) if shot.smooth else t
	var from: Vector3 = point(shot.from_marker, shot.from_offset).lerp(point(shot.to_marker, shot.to_offset), k)
	var look: Vector3 = point(shot.look_marker, shot.look_offset).lerp(
		point(shot.look_to_marker, shot.look_to_offset), k
	)
	return _looking(from, look)


func build_animation() -> Animation:
	var anim: Animation = Animation.new()
	anim.length = def.length_s
	anim.step = SAMPLE_S
	_add_camera_tracks(anim)
	_add_actor_tracks(anim)
	_add_line_track(anim)
	_add_event_track(anim)
	return anim


func _add_camera_tracks(anim: Animation) -> void:
	var cam_path: NodePath = NodePath(String(get_path_to(camera)))
	var pos: int = anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(pos, cam_path)
	var rot: int = anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(rot, cam_path)
	var fov: int = anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(fov, NodePath(String(cam_path) + ":fov"))
	anim.value_track_set_update_mode(fov, Animation.UPDATE_DISCRETE)
	for shot: CinematicShotDef in def.shots:
		var steps: int = maxi(1, ceili(shot.duration_s / SAMPLE_S))
		for i: int in steps + 1:
			var t: float = float(i) / steps
			var at: float = shot.start_s + t * shot.duration_s
			if i == steps:
				at -= CUT_EPSILON_S
			var xform: Transform3D = shot_transform(shot, t)
			anim.position_track_insert_key(pos, at, xform.origin)
			anim.rotation_track_insert_key(rot, at, xform.basis.get_rotation_quaternion())
		anim.track_insert_key(fov, shot.start_s, shot.fov)


func _add_actor_tracks(anim: Animation) -> void:
	var index: int = 0
	var surface: GroundSurface
	for actor: CinematicActorDef in def.actors:
		var path: PackedVector3Array = actor_path(actor)
		var drives: bool = VehiclePaint.is_vehicle(actor.model)
		if drives and surface == null:
			surface = GroundSurface.of(map)
		for copy: int in actor.count:
			var node: Node3D = actor_nodes[index]
			index += 1
			var node_path: NodePath = NodePath(String(get_path_to(node)))
			var pos: int = anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(pos, node_path)
			var rot: int = anim.add_track(Animation.TYPE_ROTATION_3D)
			anim.track_set_path(rot, node_path)
			var steps: int = maxi(1, ceili(actor.duration_s / SAMPLE_S))
			for i: int in steps + 1:
				var t: float = float(i) / steps
				var xform: Transform3D = _along(path, t, actor.slot_offset(copy))
				if drives:
					xform = surface.pose(xform.origin, -xform.basis.z, LaneBed.HALF)
				anim.position_track_insert_key(pos, actor.start_s + t * actor.duration_s, xform.origin)
				anim.rotation_track_insert_key(
					rot, actor.start_s + t * actor.duration_s, xform.basis.get_rotation_quaternion()
				)
			if actor.hide_outside:
				var vis: int = anim.add_track(Animation.TYPE_VALUE)
				anim.track_set_path(vis, NodePath(String(node_path) + ":visible"))
				anim.value_track_set_update_mode(vis, Animation.UPDATE_DISCRETE)
				anim.track_insert_key(vis, 0.0, actor.start_s <= 0.0)
				if actor.start_s > 0.0:
					anim.track_insert_key(vis, actor.start_s, true)
				if actor.end_s() < def.length_s:
					anim.track_insert_key(vis, actor.end_s(), false)


func _add_line_track(anim: Animation) -> void:
	if def.lines.is_empty():
		return
	var track: int = anim.add_track(Animation.TYPE_METHOD)
	anim.track_set_path(track, NodePath("."))
	# Ends first, so a line that starts when another ends is not cleared by it.
	var keys: Dictionary[float, Array] = {}
	for i: int in def.lines.size():
		var line: CinematicLineDef = def.lines[i]
		if not keys.has(line.end_s()):
			keys[line.end_s()] = []
		keys[line.end_s()].append(-1 - i)
	for i: int in def.lines.size():
		var line: CinematicLineDef = def.lines[i]
		if not keys.has(line.start_s):
			keys[line.start_s] = []
		keys[line.start_s].append(i)
	for at: float in keys:
		anim.track_insert_key(track, minf(at, def.length_s), {"method": &"_on_line_key", "args": [keys[at]]})


func _add_event_track(anim: Animation) -> void:
	if def.events.is_empty():
		return
	var track: int = anim.add_track(Animation.TYPE_METHOD)
	anim.track_set_path(track, NodePath("."))
	for i: int in def.events.size():
		anim.track_insert_key(track, def.events[i].time_s, {"method": &"_on_event_key", "args": [i]})


## Line keys at one time: `-1 - i` ends line i (unless a later line replaced it), `i` starts it.
func _on_line_key(entries: Array) -> void:
	var started: bool = false
	for entry: Variant in entries:
		var index: int = entry
		if index >= 0:
			var line: CinematicLineDef = def.lines[index]
			line_changed.emit(line.text_key, line.speaker_key, line.style)
			started = true
	if not started:
		line_changed.emit(&"", &"", CinematicLineDef.Style.SUBTITLE)


func _on_event_key(index: int) -> void:
	var event: CinematicEventDef = def.events[index]
	fx.play_at(event.effect, point(event.marker, event.offset), event.scale)


func _on_animation_finished(_name: StringName) -> void:
	_finish()


func _finish() -> void:
	if done:
		return
	done = true
	line_changed.emit(&"", &"", CinematicLineDef.Style.SUBTITLE)
	finished.emit()


## Transform on a polyline at progress `t` (constant speed), facing the travel direction, plus a
## formation offset in that frame (x right, y up, z back).
static func _along(path: PackedVector3Array, t: float, local: Vector3) -> Transform3D:
	if path.size() < 2:
		return Transform3D(Basis.IDENTITY, path[0] if path.size() == 1 else Vector3.ZERO)
	var total: float = 0.0
	for i: int in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	var target: float = clampf(t, 0.0, 1.0) * total
	var walked: float = 0.0
	for i: int in path.size() - 1:
		var seg: float = path[i].distance_to(path[i + 1])
		if walked + seg >= target or i == path.size() - 2:
			var k: float = 0.0 if seg <= 0.0 else clampf((target - walked) / seg, 0.0, 1.0)
			var at: Vector3 = path[i].lerp(path[i + 1], k)
			var dir: Vector3 = (path[i + 1] - path[i]).normalized()
			var basis: Basis = _facing(dir)
			return Transform3D(basis, at + basis * local)
		walked += seg
	return Transform3D(Basis.IDENTITY, path[-1])


## Basis whose -Z points along `dir` (models face -Z), +Y up.
static func _facing(dir: Vector3) -> Basis:
	if dir.length_squared() < 0.000001:
		return Basis.IDENTITY
	var up: Vector3 = Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.99 else Vector3.BACK
	return Basis.looking_at(dir, up)


static func _looking(from: Vector3, at: Vector3) -> Transform3D:
	var dir: Vector3 = at - from
	return Transform3D(_facing(dir), from)
