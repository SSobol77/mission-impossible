# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite


func test_steppers_clamp_and_emit_params() -> void:
	var setup: DogfightSetup = auto_free(DogfightSetup.new())
	add_child(setup)
	setup.open()
	var down: Button = setup.find_child("DifficultyDown", true, false)
	var up: Button = setup.find_child("DifficultyUp", true, false)
	var fighters_up: Button = setup.find_child("EnemyfightersUp", true, false)
	var aa_down: Button = setup.find_child("AAgunsDown", true, false)
	(setup.find_child("SideUp", true, false) as Button).pressed.emit()
	(setup.find_child("MapUp", true, false) as Button).pressed.emit()
	for i: int in 5:
		up.pressed.emit()
		fighters_up.pressed.emit()
		aa_down.pressed.emit()
	down.pressed.emit()
	var emitted: Array[Dictionary] = []
	setup.start_requested.connect(func(p: Dictionary) -> void: emitted.append(p))
	(setup.find_child("Start", true, false) as Button).pressed.emit()
	assert_int(emitted.size()).is_equal(1)
	var expected: Dictionary = {
		"side": "red", "map": "green_plateau", "fighters": 8, "aa_guns": 0, "difficulty": Difficulty.Level.PILOT
	}
	assert_dict(emitted[0]).is_equal(expected)


func test_main_menu_has_dogfight_entry() -> void:
	var runner: GdUnitSceneRunner = scene_runner("res://src/ui/main_menu/main_menu.tscn")
	await runner.simulate_frames(2)
	var button: Button = runner.find_child("DogfightButton") as Button
	var setup: DogfightSetup = runner.find_child("DogfightSetup") as DogfightSetup
	assert_bool(setup.visible).is_false()
	button.pressed.emit()
	assert_bool(setup.visible).is_true()
	setup.closed.emit()
	assert_bool(setup.visible).is_false()
