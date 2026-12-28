# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Frames, tags and health bars of targets (M8-73).
extends GdUnitTestSuite

const VIEW: Vector2 = Vector2(1920, 1080)
const TANK: String = "res://content/units/red_heavy_tank.tres"
const SCENE: String = "res://src/mission/mission_sandbox.tscn"

var _sandbox: FlightSandbox
var _hud: MissionHud
var _marks: TargetMarks
var _camera: Camera3D
var _battle: GroundBattle
var _lines: TextCache


func before_test() -> void:
	TranslationServer.set_locale("en")
	SceneRouter.current_params = {}
	_sandbox = (load(SCENE) as PackedScene).instantiate()
	_sandbox.use_device_input = false
	add_child(_sandbox)
	auto_free(_sandbox)
	_hud = _sandbox.get_node(^"MissionHud")
	_hud.contacts.wanted_units.clear()
	_camera = auto_free(Camera3D.new())
	add_child(_camera)
	_battle = auto_free(GroundBattle.new())
	_battle.projectile_pool = _sandbox.aircraft.projectile_pool
	add_child(_battle)
	_battle.set_physics_process(false)
	_battle.setup(load("res://content/ground/battle_standard.tres") as GroundBattleDef, 1)
	var at: Vector3 = _sandbox.aircraft.flight.position
	_battle.add_lane([Vector3(at.x - 200.0, 0.0, at.z - 200.0), Vector3(at.x + 200.0, 0.0, at.z - 200.0)])
	_marks = TargetMarks.new()
	_marks.contacts = _hud.contacts
	_marks.camera = _camera
	_lines = TextCache.new(ThemeDB.fallback_font)
	_camera.global_position = Vector3(at.x, 60.0, at.z)
	_camera.look_at(Vector3(at.x, 0.0, at.z - 200.0))


func after_test() -> void:
	Accessibility.set_text_scale(1.0)


func _tank(distance: float) -> Health:
	return _battle.slot_health(_battle.spawn_unit(load(TANK) as GroundUnitDef, Team.Faction.RED, 0, distance))


func _draw(obstacles: Array[Rect2] = []) -> Array[TargetMarks.Mark]:
	var texts: Array[Array] = []
	_marks.refresh(VIEW)
	_marks.add(TriangleBatch.new(), texts, _lines, VIEW, obstacles)
	return _marks.shown


func test_vehicles_of_a_battle_have_a_name_a_number_and_a_percentage() -> void:
	_tank(150.0)
	_tank(250.0)
	var shown: Array[TargetMarks.Mark] = _draw()
	assert_int(shown.size()).is_equal(2)
	var titles: Array[String] = []
	for mark: TargetMarks.Mark in shown:
		titles.append(mark.title() + mark.percent())
		assert_bool(mark.tag.has_area()).is_true()
		assert_bool(mark.bar.has_area()).is_false()
	assert_array(titles).contains_exactly_in_any_order(["Tank 1 · 100%", "Tank 2 · 100%"])
	assert_that(shown[0].color).is_not_equal(shown[1].color)


func test_the_first_scratch_shows_a_health_bar() -> void:
	var tank: Health = _tank(200.0)
	tank.apply_damage(DamageInfo.new(11.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
	var mark: TargetMarks.Mark = _draw()[0]
	assert_str(mark.percent()).is_equal("99%")
	assert_bool(mark.bar.has_area()).is_true()
	assert_float(mark.bar.end.y).is_less(mark.frame.position.y)
	assert_that(TargetMarks.bar_color(0.99)).is_equal(TargetMarks.BAR_GOOD)
	assert_that(TargetMarks.bar_color(0.1)).is_equal(TargetMarks.BAR_POOR)


func test_a_target_keeps_its_number_when_another_one_dies() -> void:
	var first: Health = _tank(150.0)
	var second: Health = _tank(250.0)
	_draw()
	var numbers: Dictionary[Health, int] = {}
	for mark: TargetMarks.Mark in _marks.shown:
		numbers[mark.target.health] = mark.number
	first.apply_damage(DamageInfo.new(1e6, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
	var left: Array[TargetMarks.Mark] = _draw()
	assert_int(left.size()).is_equal(1)
	assert_int(left[0].number).is_equal(numbers[second])


func test_tags_move_below_and_never_cover_anything() -> void:
	_tank(200.0)
	var free: TargetMarks.Mark = _draw()[0]
	assert_float(free.tag.end.y).is_less(free.frame.position.y)
	var above: Rect2 = free.tag
	var moved: TargetMarks.Mark = _draw([above])[0]
	assert_float(moved.tag.position.y).is_greater(moved.frame.end.y)
	assert_bool(_draw([above, moved.tag])[0].tag.has_area()).is_false()
	for i: int in 6:
		_tank(180.0 + i * 8.0)
	var shown: Array[TargetMarks.Mark] = _draw()
	for a: TargetMarks.Mark in shown:
		for b: TargetMarks.Mark in shown:
			if a != b and a.tag.has_area():
				assert_bool(a.tag.intersects(b.tag)).is_false()
				assert_bool(a.tag.intersects(b.frame)).is_false()


func test_only_the_most_important_targets_are_marked() -> void:
	for i: int in 14:
		_tank(110.0 + i * 13.0)
	var hurt: Health = _tank(290.0)
	hurt.apply_damage(DamageInfo.new(60.0, DamageInfo.Type.EXPLOSIVE, Team.Faction.BLUE))
	var shown: Array[TargetMarks.Mark] = _draw()
	assert_int(shown.size()).is_equal(TargetMarks.MOST)
	assert_object(shown[0].target.health).is_same(hurt)


func test_friends_and_targets_beyond_the_radar_are_not_marked() -> void:
	_battle.spawn_unit(load("res://content/units/blue_light_tank.tres") as GroundUnitDef, Team.Faction.BLUE, 0, 200.0)
	assert_array(_draw()).is_empty()
	_tank(200.0)
	assert_int(_draw().size()).is_equal(1)
	var short: AircraftDef = _sandbox.aircraft.definition.duplicate()
	short.radar_range = 100.0
	_sandbox.aircraft.swap_definition(short)
	assert_array(_draw()).is_empty()


func test_targets_of_the_mission_are_red() -> void:
	var pool: ProjectilePool = _sandbox.aircraft.projectile_pool
	var at: Vector3 = _sandbox.aircraft.flight.position
	var gun: Node3D = auto_free(Node3D.new())
	add_child(gun)
	var health: Health = Health.new()
	gun.add_child(health)
	health.configure(80.0, 0.0, Team.Faction.RED)
	var target: CombatTarget = CombatTarget.new(health, 3.0, AltitudeBand.Band.LOW, Vector2(at.x, at.z - 200.0))
	target.is_ground = true
	pool.register_target(target)
	assert_that(_draw()[0].color).is_not_equal(TargetMarks.COLOR_WANTED)
	_hud.contacts.wanted_units.append(gun)
	assert_that(_draw()[0].color).is_equal(TargetMarks.COLOR_WANTED)


func test_every_kind_of_unit_has_a_short_name() -> void:
	for kind: GroundUnitDef.Kind in GroundUnitDef.Kind.values():
		assert_str(tr(TargetMarks.KINDS[kind])).is_not_equal(String(TargetMarks.KINDS[kind]))
	for role: AircraftDef.Role in AircraftDef.Role.values():
		assert_str(tr(TargetMarks.ROLES[role])).is_not_equal(String(TargetMarks.ROLES[role]))
