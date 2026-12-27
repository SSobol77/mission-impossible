# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func _overlay() -> CanvasLayer:
	return get_tree().root.get_node("DebugOverlay") as CanvasLayer


func test_present_and_hidden_by_default_in_debug_builds() -> void:
	assert_bool(OS.has_feature("debug")).is_true()
	assert_object(_overlay()).is_not_null()
	assert_bool(_overlay().visible).is_false()


func test_release_builds_disable_overlay() -> void:
	var script: GDScript = load("res://src/ui/debug/debug_overlay.gd")
	assert_bool(script.call("enabled_in_build", false)).is_false()
	assert_bool(script.call("enabled_in_build", true)).is_true()


func test_f3_toggles() -> void:
	var overlay: CanvasLayer = _overlay()
	var key: InputEventKey = InputEventKey.new()
	key.physical_keycode = KEY_F3
	key.pressed = true
	overlay.call("_unhandled_input", key)
	assert_bool(overlay.visible).is_true()
	overlay.call("_unhandled_input", key)
	assert_bool(overlay.visible).is_false()


func test_three_finger_tap_toggles() -> void:
	var overlay: CanvasLayer = _overlay()
	for i: int in 3:
		var t: InputEventScreenTouch = InputEventScreenTouch.new()
		t.index = i
		t.pressed = true
		overlay.call("_unhandled_input", t)
	assert_bool(overlay.visible).is_true()
	for i: int in 3:
		var t: InputEventScreenTouch = InputEventScreenTouch.new()
		t.index = i
		t.pressed = false
		overlay.call("_unhandled_input", t)
	overlay.visible = false


func test_report_lists_frame_render_and_flight_values() -> void:
	var sandbox: FlightSandbox = (load("res://src/flight/flight_sandbox.tscn") as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	var text: String = _overlay().call("report")
	for token: String in ["FPS", "p50", "p95", "draw calls", "physics", "speed 64.0 m/s", "heading", "band MID"]:
		assert_str(text).contains(token)


func test_report_shows_hud_cost_in_a_mission() -> void:
	var sandbox: FlightSandbox = (load("res://src/mission/mission_sandbox.tscn") as PackedScene).instantiate()
	sandbox.use_device_input = false
	add_child(sandbox)
	auto_free(sandbox)
	var hud: MissionHud = sandbox.get_node(^"MissionHud")
	assert_str(_overlay().call("report")).not_contains("hud ")
	hud._process(1.0 / 60.0)
	assert_int(hud.frames_measured).is_greater(0)
	assert_str(_overlay().call("report")).contains("hud ")
	assert_str(_overlay().call("report")).contains(" ms mean")
