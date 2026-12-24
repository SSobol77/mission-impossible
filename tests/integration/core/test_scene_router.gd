# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

const MAIN_MENU: String = "res://src/ui/main_menu/main_menu.tscn"


func test_goto_loads_scene_async_and_passes_params() -> void:
	var router: Node = get_tree().root.get_node("SceneRouter")
	var err: Error = router.call("goto", MAIN_MENU, {"from": "test"})
	assert_int(err).is_equal(OK)
	assert_bool(router.call("is_loading")).is_true()
	await assert_signal(router).wait_until(5000).is_emitted("scene_changed", [MAIN_MENU])
	assert_bool(router.call("is_loading")).is_false()
	var params: Dictionary = router.get("current_params")
	assert_str(params["from"]).is_equal("test")


func test_goto_missing_scene_fails() -> void:
	var router: Node = get_tree().root.get_node("SceneRouter")
	var err: Error = router.call("goto", "res://does/not/exist.tscn")
	assert_int(err).is_equal(ERR_FILE_NOT_FOUND)
