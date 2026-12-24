# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Debug overlay (docs/03-architecture.md §7), autoload `DebugOverlay`, debug builds only.
##
## Toggle with F3 or a three-finger tap on empty screen space. Shows FPS, frame time p50/p95 over
## the last 300 frames, draw calls, primitives, node count, physics time and, when a node in the
## `player_aircraft` group exists, its speed, heading and altitude band.
## In release builds (no `debug` feature tag) the node frees itself on start, so nothing of it
## runs or draws; the feature check is `enabled_in_build()`.
extends CanvasLayer

const PLAYER_GROUP: StringName = &"player_aircraft"
const WINDOW_FRAMES: int = 300
const TAP_FINGERS: int = 3

var stats: FrameStats = FrameStats.new(WINDOW_FRAMES)
var _label: Label
var _touches: Dictionary[int, bool] = {}


func _ready() -> void:
	if not enabled_in_build(OS.has_feature("debug")):
		print_verbose("DebugOverlay: removed (release build)")
		queue_free()
		return
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = Vector2(16.0, 60.0)
	_label.theme_type_variation = UiTheme.MONO
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	visible = false


## The overlay exists only in builds carrying the `debug` feature tag (editor and debug exports).
static func enabled_in_build(has_debug_feature: bool) -> bool:
	return has_debug_feature


func toggle() -> void:
	visible = not visible
	stats.clear()


func _process(delta: float) -> void:
	stats.push(delta * 1000.0)
	if visible:
		_label.text = report()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo and key.physical_keycode == KEY_F3:
			toggle()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			_touches[touch.index] = true
			if _touches.size() == TAP_FINGERS:
				toggle()
		else:
			_touches.erase(touch.index)


## Overlay text (also used by tests and perf logs).
func report() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(
		(
			"FPS %d   frame p50 %.1f ms  p95 %.1f ms"
			% [Engine.get_frames_per_second(), stats.percentile(50.0), stats.percentile(95.0)]
		)
	)
	(
		lines
		. append(
			(
				"draw calls %d   primitives %d   nodes %d"
				% [
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
					Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				]
			)
		)
	)
	lines.append(
		(
			"physics %.2f ms   process %.2f ms"
			% [
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			]
		)
	)
	var player: Aircraft = get_tree().get_first_node_in_group(PLAYER_GROUP) as Aircraft
	if player != null and player.flight != null:
		if player.definition != null:
			lines.append("Max " + EconomyDef.summary(player.definition))
		var f: FlightModel = player.flight
		(
			lines
			. append(
				(
					"speed %.1f m/s   heading %05.1f°   band %s%s"
					% [
						f.speed,
						f.heading,
						AltitudeBand.name_of(f.band),
						(
							(" → %s (%d%%)" % [AltitudeBand.name_of(f.target_band), int(f.band_transition * 100.0)])
							if f.is_transitioning()
							else ""
						),
					]
				)
			)
		)
	var hud: MissionHud = get_tree().get_first_node_in_group(MissionHud.GROUP) as MissionHud
	if hud != null and hud.frames_measured > 0:
		# M3-06 budget (HUD <= 1 ms/frame), readable on the emulator without the desktop probe.
		lines.append("hud %.3f ms mean   max %.3f ms" % [hud.cost_ms_mean(), hud.cost_usec_max / 1000.0])
	lines.append(AudioDirector.report())
	return "\n".join(lines)
