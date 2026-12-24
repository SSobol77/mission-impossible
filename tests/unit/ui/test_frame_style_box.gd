# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Nine-patch frame of the main menu buttons (M8-13): borders keep their size in viewport units, only the
## middle stretches, and small controls shrink the borders instead of overlapping them.
extends GdUnitTestSuite


func test_borders_keep_their_size_and_the_middle_stretches() -> void:
	var edges: PackedFloat32Array = FrameStyleBox.spans(100.0, 500.0, 40.0, 60.0, 0.5)
	assert_array(Array(edges)).is_equal([100.0, 120.0, 570.0, 600.0])


func test_borders_shrink_together_in_a_small_control() -> void:
	var edges: PackedFloat32Array = FrameStyleBox.spans(0.0, 50.0, 40.0, 60.0, 1.0)
	assert_array(Array(edges)).is_equal([0.0, 20.0, 20.0, 50.0])


func test_every_menu_frame_has_room_for_its_borders() -> void:
	for variation: StringName in UiTheme.MENU_FRAMES:
		var spec: Array = UiTheme.MENU_FRAMES[variation]
		var texture: Texture2D = load(UiTheme.MENU_FRAME_PATH % spec[0])
		var left: int = spec[1]
		var right: int = spec[2]
		assert_int(left + right).is_less(texture.get_width())
