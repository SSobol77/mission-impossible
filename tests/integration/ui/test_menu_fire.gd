# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M8-46: fire and sparks behind the menus.
extends GdUnitTestSuite

const SCENES: PackedStringArray = [
	"res://src/ui/main_menu/main_menu.tscn",
	"res://src/ui/multiplayer/multiplayer.tscn",
	"res://src/ui/campaign/credits.tscn",
]


func after_test() -> void:
	Settings.set_value(&"accessibility", &"reduce_flashes", false)
	Quality.set_session_tier(-1)


func _fire_of(root: Node) -> MenuFire:
	for node: Node in root.find_children("*", "ColorRect", true, false):
		if node is MenuFire:
			return node as MenuFire
	return null


func test_every_menu_background_burns_without_taking_input() -> void:
	for path: String in SCENES:
		var screen: Control = auto_free((load(path) as PackedScene).instantiate())
		add_child(screen)
		await get_tree().process_frame
		var fire: MenuFire = _fire_of(screen)
		assert_object(fire).override_failure_message(path).is_not_null()
		assert_int(fire.mouse_filter).is_equal(Control.MOUSE_FILTER_IGNORE)
		assert_vector(fire.size).is_equal(screen.size)
		assert_int(fire.focus_mode).is_equal(Control.FOCUS_NONE)
		remove_child(screen)


func test_fire_lies_behind_emblem_and_buttons() -> void:
	var menu: Control = auto_free((load(SCENES[0]) as PackedScene).instantiate())
	add_child(menu)
	var fire: int = _fire_of(menu).get_index()
	assert_int(fire).is_greater(menu.get_node("Skin").get_index())
	assert_int(fire).is_less(menu.get_node("Logo").get_index())
	assert_int(fire).is_less(menu.get_node("PagesScroll").get_index())


func test_low_quality_draws_fewer_sheets_of_sparks() -> void:
	var fire: MenuFire = auto_free(MenuFire.new())
	add_child(fire)
	var material: ShaderMaterial = fire.material as ShaderMaterial
	Quality.set_session_tier(QualityProfile.Tier.LOW)
	var low: int = material.get_shader_parameter(&"sheets")
	Quality.set_session_tier(QualityProfile.Tier.HIGH)
	var high: int = material.get_shader_parameter(&"sheets")
	assert_int(low).is_greater(0).is_less(high)


func test_reduce_flashes_stops_the_flicker() -> void:
	var fire: MenuFire = auto_free(MenuFire.new())
	add_child(fire)
	var material: ShaderMaterial = fire.material as ShaderMaterial
	Settings.set_value(&"accessibility", &"reduce_flashes", false)
	assert_that(material.get_shader_parameter(&"flicker")).is_equal(1.0)
	Settings.set_value(&"accessibility", &"reduce_flashes", true)
	assert_that(material.get_shader_parameter(&"flicker")).is_equal(0.0)
