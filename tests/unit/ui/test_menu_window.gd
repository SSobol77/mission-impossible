# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Riveted window of the Multiplayer pages and the save cards (M8-15): frame, title and buttons keep
## their places on every screen shape.
extends GdUnitTestSuite

const DESIGN: Vector2 = Vector2(1920, 1080)
const PHONE: Vector2 = Vector2(1309, 589)


func _window(style: MenuWindow.Style, view: Vector2, content_height: float = 100.0) -> MenuWindow:
	var parent: Control = auto_free(Control.new())
	add_child(parent)
	parent.size = view
	var window: MenuWindow = MenuWindow.new(style, UiScreenTheme.is_compact(view))
	var content: Control = Control.new()
	content.custom_minimum_size.y = content_height
	window.set_title("MP_HOST_TITLE")
	window.set_content(content)
	var button: Button = Button.new()
	button.custom_minimum_size = Vector2(200, UiKit.TOUCH_TARGET)
	window.actions.add_child(button)
	parent.add_child(window)
	window.size = view
	return window


func test_short_pages_have_the_height_of_the_design() -> void:
	var window: MenuWindow = _window(MenuWindow.Style.FOOTER, DESIGN)
	var frame: Rect2 = window.frame_rect()
	assert_vector(frame.size).is_equal_approx(Vector2(1239, 711.6), Vector2(1, 1))
	assert_vector(frame.get_center()).is_equal_approx(DESIGN * 0.5, Vector2(1, 1))


func test_long_pages_scroll_inside_the_screen() -> void:
	for view: Vector2 in [DESIGN, PHONE]:
		for style: MenuWindow.Style in MenuWindow.HEIGHTS:
			var window: MenuWindow = _window(style, view, 3000.0)
			await await_idle_frame()
			var frame: Rect2 = window.frame_rect()
			assert_bool(Rect2(Vector2.ZERO, view).encloses(frame)).is_true()
			assert_bool(frame.encloses(window.scroll.get_rect())).is_true()
			assert_bool(frame.encloses(window.actions.get_rect())).is_true()
			assert_float(window.scroll.get_rect().end.y).is_less_equal(window.actions.position.y)


func test_code_entry_takes_the_characters_of_its_alphabet() -> void:
	var entry: CodeEntry = auto_free(CodeEntry.new(true))
	add_child(entry)
	for character: String in "o1!u":
		entry.append_character(character)
	assert_str(entry.text).is_equal("01")
	assert_int(entry._keys.get_child_count()).is_equal(33)
	assert_int(entry._slots.length).is_equal(RoomCode.LENGTH)
	assert_str(entry._slots.text).is_equal("01")


func test_empty_and_unreadable_slots_are_steel_and_differ() -> void:
	var info: SlotPicker.SlotInfo = SlotPicker.SlotInfo.new()
	info.text = "Empty"
	var empty: SlotCard = auto_free(SlotCard.new(1, info, false))
	assert_that(empty.theme_type_variation).is_equal(UiWindowTheme.CARD_EMPTY)
	assert_bool(empty.disabled).is_false()
	info.is_readable = false
	var broken: SlotCard = auto_free(SlotCard.new(2, info, false))
	assert_bool(broken.disabled).is_true()
	var saved: SlotCard = auto_free(SlotCard.new(3, SlotPicker.SlotInfo.new(), false))
	assert_that(saved.theme_type_variation).is_equal(UiWindowTheme.CARD)
