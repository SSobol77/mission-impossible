# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Frame-time probe of the real-time cinematics (M7-11, acceptance: no frame drops below the tier
## target). Plays every cinematic (or PROBE_CINEMATICS=intro,finale) through CinematicScreen at the
## requested tier and records the frame time of every frame: mean, p95, worst, and the share of
## frames over the tier's p95 budget (QualityProfile.p95_budget_ms). Needs a renderer:
##   PROBE_TIER=low xvfb-run -a godot --rendering-driver opengl3 --resolution 1280x720 --path . \
##     res://tools/probe_cinematics.tscn
## Env: PROBE_TIER (low|medium|high, default low), PROBE_CINEMATICS (ids), PROBE_SCREENSHOT_DIR
## (one PNG at the middle of each shot), PROBE_SPEED (time scale, default 1; frame times are
## measured per rendered frame either way). On a device or the Android emulator the numbers are the
## acceptance evidence; software rendering (llvmpipe) only shows that nothing stalls.
## Prints one JSON line per cinematic and exits 1 if any cinematic failed to finish.
extends Node

var _ids: Array[StringName] = []
var _index: int = -1
var _screen: CinematicScreen
var _frames: PackedFloat32Array = PackedFloat32Array()
var _last_usec: int = 0
var _shots_taken: Dictionary[int, bool] = {}
var _shot_dir: String = ""
var _failed: bool = false
var _budget_ms: float = 0.0


func _ready() -> void:
	var tier_name: String = OS.get_environment("PROBE_TIER")
	var tier: int = Quality.SETTING_NAMES.find(StringName(tier_name if tier_name != "" else "low"))
	Quality.set_session_tier(tier if tier >= 0 else QualityProfile.Tier.LOW)
	_budget_ms = Quality.current_profile().p95_budget_ms
	_shot_dir = OS.get_environment("PROBE_SCREENSHOT_DIR")
	if _shot_dir != "":
		DirAccess.make_dir_recursive_absolute(_shot_dir)
	var raw: String = OS.get_environment("PROBE_CINEMATICS")
	if raw != "":
		for id: String in raw.split(",", false):
			_ids.append(StringName(id.strip_edges()))
	else:
		_ids = CinematicSchedule.story_order()
		_ids.append(CinematicSchedule.TRAILER)
	var speed: String = OS.get_environment("PROBE_SPEED")
	if speed.is_valid_float():
		Engine.time_scale = speed.to_float()
	_next.call_deferred()


func _next() -> void:
	if _screen != null:
		_report()
		_screen.queue_free()
		_screen = null
	_index += 1
	if _index >= _ids.size():
		get_tree().quit(1 if _failed else 0)
		return
	SceneRouter.current_params = {CinematicScreen.QUEUE_KEY: [String(_ids[_index])]}
	var scene: PackedScene = load(CinematicScreen.PATH)
	_screen = scene.instantiate() as CinematicScreen
	_screen.navigate = false
	_screen.navigation_requested.connect(func(_path: String) -> void: _next.call_deferred())
	_frames = PackedFloat32Array()
	_shots_taken.clear()
	_last_usec = 0
	add_child(_screen)


func _process(_delta: float) -> void:
	if _screen == null or _screen.player == null:
		return
	var now: int = Time.get_ticks_usec()
	if _last_usec != 0:
		_frames.append((now - _last_usec) / 1000.0)
	_last_usec = now
	if _shot_dir == "":
		return
	var def: CinematicDef = _screen.player.def
	var at: float = _screen.player.time()
	for i: int in def.shots.size():
		var shot: CinematicShotDef = def.shots[i]
		if not _shots_taken.has(i) and at >= shot.start_s + shot.duration_s * 0.5:
			_shots_taken[i] = true
			var image: Image = get_viewport().get_texture().get_image()
			image.save_png("%s/%s_%d.png" % [_shot_dir, def.id, i])


func _report() -> void:
	var sorted: PackedFloat32Array = _frames.duplicate()
	sorted.sort()
	var count: int = sorted.size()
	var total: float = 0.0
	var over: int = 0
	for ms: float in sorted:
		total += ms
		if ms > _budget_ms:
			over += 1
	var id: StringName = _ids[_index]
	var finished: bool = _screen.played.has(id)
	if not finished:
		_failed = true
	var line: Dictionary = {
		"cinematic": String(id),
		"tier": String(Quality.SETTING_NAMES[Quality.current_tier()]),
		"finished": finished,
		"frames": count,
		"mean_ms": snappedf(total / maxi(count, 1), 0.01),
		"p95_ms": snappedf(sorted[mini(count - 1, int(count * 0.95))] if count > 0 else 0.0, 0.01),
		"max_ms": snappedf(sorted[count - 1] if count > 0 else 0.0, 0.01),
		"budget_ms": _budget_ms,
		"over_budget_pct": snappedf(100.0 * over / maxi(count, 1), 0.1),
	}
	print(JSON.stringify(line))
