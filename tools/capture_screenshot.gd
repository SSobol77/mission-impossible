# SPDX-License-Identifier: GPL-2.0-only
## Renders a scene and saves a screenshot (PR evidence for visual issues). Needs a renderer:
##   PROBE_SCENE=res://src/flight/flight_sandbox.tscn PROBE_SCREENSHOT=/tmp/shot.png \
##   xvfb-run -a godot --rendering-driver opengl3 --resolution 2340x1080 --path . \
##     res://tools/capture_screenshot.tscn -- --touch
## PROBE_FRAMES (default 90) frames are rendered first. With PROBE_TOUCH_DEMO=1 three fingers are
## injected into the touch controls (stick deflected, FIRE and altitude-up held) before capture.
## With PROBE_DEBUG_OVERLAY=1 the debug overlay (F3) is shown.
extends Node

var _frames: int = 0
var _target_frames: int = 90
var _to_window: Vector2 = Vector2.ONE


func _ready() -> void:
	var scene_path: String = OS.get_environment("PROBE_SCENE")
	if scene_path == "":
		scene_path = "res://src/flight/flight_sandbox.tscn"
	var frames: String = OS.get_environment("PROBE_FRAMES")
	if frames.is_valid_int():
		_target_frames = frames.to_int()
	var scene: Node = (load(scene_path) as PackedScene).instantiate()
	if scene is FlightSandbox:
		(scene as FlightSandbox).use_device_input = false
	add_child(scene)
	if OS.get_environment("PROBE_DEBUG_OVERLAY") == "1":
		var overlay: Node = get_tree().root.get_node_or_null("DebugOverlay")
		if overlay != null:
			overlay.call("toggle")


func _process(_delta: float) -> void:
	_frames += 1
	if _frames == _target_frames - 10 and OS.get_environment("PROBE_TOUCH_DEMO") == "1":
		_inject_touches()
	if _frames < _target_frames:
		return
	var path: String = OS.get_environment("PROBE_SCREENSHOT")
	if path == "":
		path = "user://screenshot.png"
	var err: Error = get_viewport().get_texture().get_image().save_png(path)
	print("screenshot: %s (%s) %s" % [path, get_viewport().get_visible_rect().size, error_string(err)])
	get_tree().quit(0 if err == OK else 1)


func _inject_touches() -> void:
	var found: Array[Node] = find_children("*", "TouchControls", true, false)
	if found.is_empty():
		push_warning("capture: no TouchControls in the scene (pass -- --touch)")
		return
	var layout: TouchLayout = (found[0] as TouchControls).layout
	# Layout is in viewport units; injected events are in window pixels (stretch mode scales them).
	_to_window = Vector2(DisplayServer.window_get_size()) / get_viewport().get_visible_rect().size
	var stick: Vector2 = layout.stick_zone.get_center() + Vector2(0.0, layout.stick_zone.size.y * 0.2)
	_touch(0, stick, true)
	_drag(0, stick + Vector2(layout.stick_radius * 0.7, -layout.stick_radius * 0.4))
	_touch(1, layout.centers[TouchLayout.TouchButton.FIRE], true)
	_touch(2, layout.centers[TouchLayout.TouchButton.ALTITUDE_UP], true)


func _touch(index: int, position: Vector2, pressed: bool) -> void:
	var e: InputEventScreenTouch = InputEventScreenTouch.new()
	e.index = index
	e.position = position * _to_window
	e.pressed = pressed
	Input.parse_input_event(e)


func _drag(index: int, position: Vector2) -> void:
	var e: InputEventScreenDrag = InputEventScreenDrag.new()
	e.index = index
	e.position = position * _to_window
	Input.parse_input_event(e)
