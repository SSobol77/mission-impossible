# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Screens after the owner's pictures (M8-14): every mission and Blue aircraft has its briefing picture, the
## tactical map shows real mission data, and the hangar's turntable, lamps and layout work.
extends GdUnitTestSuite

const HANGAR: String = "res://src/ui/mission/hangar.tscn"
const BRIEFING: String = "res://src/ui/mission/briefing.tscn"
const AIRCRAFT_DIR: String = "res://content/aircraft/"
const M01: String = "res://content/missions/m01/mission.tres"
const M04: String = "res://content/missions/m04/mission.tres"


func before_test() -> void:
	TranslationServer.set_locale("en")
	InputActions.install()


func after_test() -> void:
	SceneRouter.current_params = {}


func _open(path: String, params: Dictionary) -> Control:
	SceneRouter.current_params = params
	var screen: Control = (load(path) as PackedScene).instantiate()
	screen.set(&"navigate", false)
	add_child(screen)
	auto_free(screen)
	return screen


func test_every_mission_and_blue_aircraft_has_its_briefing_picture() -> void:
	var missions: int = 0
	for id: String in DirAccess.get_directories_at("res://content/missions"):
		var path: String = "res://content/missions/%s/mission.tres" % id
		if not id.match("m??") or not ResourceLoader.exists(path):
			continue
		missions += 1
		(
			assert_bool(ResourceLoader.exists(MapPreview.picture_path(path)))
			. override_failure_message("no briefing picture of %s: run tools/gen_briefing_art.tscn" % id)
			. is_true()
		)
	assert_int(missions).is_greater_equal(25)
	for file: String in ResourceLoader.list_directory(AIRCRAFT_DIR):
		var def: AircraftDef = load(AIRCRAFT_DIR + file) as AircraftDef
		if def != null and def.team == Team.Faction.BLUE:
			assert_object(BriefingScreen.side_view(def)).override_failure_message(file).is_not_null()


func test_targets_of_a_mission_are_its_objective_places() -> void:
	var mission: MissionDef = load(M01)
	var targets: Array[StringName] = MapPreview.targets_of(mission)
	assert_int(targets.size()).is_greater(0)
	var unique: Dictionary[StringName, bool] = {}
	for target: StringName in targets:
		unique[target] = true
	assert_int(unique.size()).is_equal(targets.size())


func test_route_visits_every_stop_once_from_the_start() -> void:
	var stops: Array[Vector2] = [Vector2(300, 0), Vector2(100, 0), Vector2(200, 0)]
	var route: PackedVector2Array = MapPreview.route(Vector2.ZERO, stops)
	assert_int(route.size()).is_equal(4)
	assert_vector(route[0]).is_equal(Vector2.ZERO)
	for stop: Vector2 in stops:
		assert_bool(route.has(stop)).is_true()


func test_ruler_steps_are_round_numbers_that_fit() -> void:
	for half: float in [180.0, 900.0, 1600.0, 3000.0, 9000.0]:
		var step: float = MapPreview.ruler_step(half)
		assert_bool(MapPreview.RULER_STEPS_M.has(step)).is_true()
		assert_float(step).is_less(half)


func test_map_frame_keeps_its_shape_inside_any_view() -> void:
	for view: Vector2 in [Vector2(900, 1000), Vector2(400, 700), Vector2(1200, 500)]:
		var frame: Rect2 = MapPreview.frame_rect(view)
		assert_bool(Rect2(Vector2.ZERO, view).grow(0.5).encloses(frame)).is_true()
		assert_float(frame.size.aspect()).is_equal_approx(MapPreview.FRAME_ASPECT, 0.02)
		assert_bool(frame.encloses(MapPreview.opening(view))).is_true()


func test_bar_segments_fill_the_width_without_overlap() -> void:
	var pieces: Array[Rect2] = SegmentStyleBox.segments(Rect2(10, 0, 250, 12), 100.0, 4.0)
	assert_int(pieces.size()).is_equal(3)
	assert_float(pieces[0].position.x).is_equal(10.0)
	assert_float(pieces[-1].end.x).is_equal_approx(260.0, 0.01)
	for i: int in range(1, pieces.size()):
		assert_float(pieces[i].position.x - pieces[i - 1].end.x).is_equal_approx(4.0, 0.01)


func test_brackets_stay_inside_and_can_be_one_sided() -> void:
	var rect: Rect2 = Rect2(0, 0, 200, 80)
	var both: Array[Rect2] = BracketStyleBox.pieces(rect, 20.0, 3.0)
	var right: Array[Rect2] = BracketStyleBox.pieces(rect, 20.0, 3.0, false, true)
	assert_int(both.size()).is_equal(right.size() * 2)
	for piece: Rect2 in both:
		assert_bool(rect.encloses(piece)).is_true()
	for piece: Rect2 in right:
		assert_float(piece.position.x).is_greater(100.0)


func test_turntable_turns_zooms_and_spins() -> void:
	var screen: HangarScreen = _open(HANGAR, {HangarScreen.PARAMS_KEY: M04})
	var stage: HangarStage = screen.find_child("Preview", true, false)
	assert_object(stage.model).is_not_null()
	# The containers place the panels around the model first.
	for i: int in 3:
		await await_idle_frame()
	var start: float = stage.yaw()
	stage.turn(50.0)
	assert_float(absf(angle_difference(start, stage.yaw()))).is_equal_approx(
		deg_to_rad(50.0 * HangarStage.DRAG_DEG_PER_UNIT), 0.001
	)
	for i: int in 20:
		stage.zoom_by(HangarStage.ZOOM_STEP)
	assert_float(stage.zoom).is_equal_approx(stage.zoom_limit(), 0.001)
	assert_float(stage.zoom).is_greater(1.0)
	_assert_model_is_whole(stage)
	for i: int in 40:
		stage.zoom_by(1.0 / HangarStage.ZOOM_STEP)
	assert_float(stage.zoom).is_equal(HangarStage.ZOOM_MIN)
	stage.toggle_spin()
	assert_bool(stage.spinning).is_true()
	stage.turn(1.0)
	assert_bool(stage.spinning).is_false()


## At the largest zoom no part of the turning aircraft leaves the 3D view, which is as large as the screen (M8-23).
func _assert_model_is_whole(stage: HangarStage) -> void:
	assert_vector(stage.size).is_equal(stage.get_parent_control().size)
	var camera: Camera3D = (stage.get_child(0) as SubViewport).get_camera_3d()
	var view: Rect2 = Rect2(Vector2.ZERO, stage.size).grow(2.0)
	for i: int in 12:
		stage.turn(30.0 / HangarStage.DRAG_DEG_PER_UNIT)
		for node: Node in stage.model.find_children("*", "MeshInstance3D", true, false):
			var part: MeshInstance3D = node as MeshInstance3D
			if String(part.name).match(HangarStage.PROPELLER):
				continue
			for corner: int in 8:
				var at: Vector2 = camera.unproject_position(
					part.global_transform * part.get_aabb().get_endpoint(corner)
				)
				assert_bool(view.has_point(at)).is_true()


## On a phone the aircraft stays between the panels at the largest zoom (M8-25).
func test_a_confined_model_stays_in_the_free_space() -> void:
	var parent: Control = auto_free(Control.new())
	parent.size = Vector2(1170, 540)
	add_child(parent)
	var stage: HangarStage = HangarStage.new()
	stage.confined = true
	parent.add_child(stage)
	var free: Rect2 = Rect2(308, 128, 450, 230)
	stage.arrange(free)
	# The 3D view takes the size of its container first.
	for i: int in 3:
		await await_idle_frame()
	var room: Rect2 = free.grow(HangarStage.CONFINED_GAP + 1.0)
	for id: String in ["scout_t1", "scout_t3", "fighter_t1", "fighter_t2", "bomber_t1", "bomber_t3"]:
		var def: AircraftDef = load("res://content/aircraft/blue_%s.tres" % id)
		stage.show_model(def.model_scene, def.gear_scene, def.parked_pitch_deg)
		var wheels: Node = stage.model.find_child(String(AircraftVisual.GEAR_NAME), true, false)
		assert_bool(wheels != null).is_equal(def.gear_scene != null)
		for i: int in 20:
			stage.zoom_by(HangarStage.ZOOM_STEP)
		# Projection follows the interpolated camera, which arrives a few physics ticks later.
		for i: int in 3:
			await get_tree().physics_frame
		var camera: Camera3D = (stage.get_child(0) as SubViewport).get_camera_3d()
		var outside: int = 0
		for turn: int in 12:
			stage.turn(30.0 / HangarStage.DRAG_DEG_PER_UNIT)
			for node: Node in stage.model.find_children("*", "MeshInstance3D", true, false):
				var part: MeshInstance3D = node as MeshInstance3D
				if String(part.name).match(HangarStage.PROPELLER):
					continue
				for point: Vector3 in part.mesh.get_faces():
					if not room.has_point(camera.unproject_position(part.global_transform * point)):
						outside += 1
		assert_int(outside).override_failure_message("%s: %d points outside" % [id, outside]).is_equal(0)


func test_hangar_picture_covers_the_screen_wherever_the_turntable_goes() -> void:
	for screen: Vector2 in [Vector2(1500, 675), Vector2(2100, 1080), Vector2(1675, 1256)]:
		for wanted: Vector2 in [Vector2.ZERO, screen * 0.5, screen]:
			var picture: Rect2 = HangarStage.picture_rect(screen, wanted)
			assert_bool(picture.grow(0.5).encloses(Rect2(Vector2.ZERO, screen))).is_true()


func test_upgrade_lamps_follow_the_level() -> void:
	var campaign: CampaignService = CampaignService.new()
	var result: MissionResult = MissionResult.new()
	result.mission_id = &"m00"
	result.stars = 3
	result.outcome = MissionResult.Outcome.SUCCESS
	result.reason = MissionResult.Reason.PRIMARY_COMPLETED
	result.credits = 5000
	assert_int(campaign.apply_mission_result(result, [] as Array[StringName])).is_equal(OK)
	var screen: HangarScreen = _open(HANGAR, {HangarScreen.PARAMS_KEY: M04, CampaignService.PARAM: campaign})
	for track: String in screen.upgrade_buttons:
		assert_int(_lit(screen.upgrade_buttons[track])).is_equal(0)
	var first: String = screen.upgrade_buttons.keys()[0]
	screen.upgrade_buttons[first].pressed.emit()
	await await_idle_frame()
	assert_int(_lit(screen.upgrade_buttons[first])).is_equal(1)


func _lit(button: Button) -> int:
	var count: int = 0
	for lamp: Node in button.find_children("*", "Panel", true, false):
		count += 1 if (lamp as Panel).theme_type_variation == UiScreenTheme.LAMP_ON else 0
	return count


func test_briefing_shows_picture_objectives_and_both_buttons() -> void:
	var screen: BriefingScreen = _open(BRIEFING, {BriefingScreen.PARAMS_KEY: M01})
	await await_idle_frame()
	await await_idle_frame()
	var bounds: Rect2 = screen.get_global_rect()
	for button: Button in [screen.start_button, screen.back_button]:
		assert_bool(bounds.encloses(button.get_global_rect())).is_true()
		assert_float(button.size.y).is_greater_equal(UiKit.TOUCH_TARGET)
	var mission: MissionDef = load(M01)
	assert_int(BriefingScreen.shown_objectives(mission).size()).is_greater(0)


func test_campaign_map_grows_taller_on_narrow_phones() -> void:
	for view: Vector2 in [Vector2(1400, 875), Vector2(700, 560), Vector2(700, 480)]:
		var map: Rect2 = CampaignMapView.fit_rect(view)
		assert_bool(Rect2(Vector2.ZERO, view).grow(0.5).encloses(map)).is_true()
		assert_float(map.size.aspect()).is_between(CampaignMapView.MIN_ASPECT - 0.01, CampaignMapView.MAP_ASPECT + 0.01)


func test_layout_audit_accepts_pictures_cropped_on_purpose() -> void:
	var scene: Control = auto_free(Control.new())
	var picture: TextureRect = TextureRect.new()
	scene.add_child(picture)
	assert_bool(LayoutAudit.is_cropped_picture(picture)).is_false()
	scene.clip_contents = true
	assert_bool(LayoutAudit.is_cropped_picture(picture)).is_true()
	var button: Button = Button.new()
	scene.add_child(button)
	assert_bool(LayoutAudit.is_cropped_picture(button)).is_false()
