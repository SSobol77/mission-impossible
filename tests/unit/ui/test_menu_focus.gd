# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
extends GdUnitTestSuite

var _root: Control


func before_test() -> void:
	_root = auto_free(Control.new())
	_root.size = Vector2(1000, 600)
	add_child(_root)


func test_arrows_follow_a_grid_and_turn_around_at_its_edges() -> void:
	for row: int in 2:
		for column: int in 3:
			_button("b%d%d" % [row, column], Rect2(100 + column * 200, 100 + row * 100, 150, 60))
	assert_str(_from("b00", Vector2.RIGHT)).is_equal("b01")
	assert_str(_from("b00", Vector2.DOWN)).is_equal("b10")
	assert_str(_from("b00", Vector2.LEFT)).is_equal("b02")
	assert_str(_from("b12", Vector2.RIGHT)).is_equal("b10")
	assert_str(_from("b01", Vector2.UP)).is_equal("b11")
	assert_str(_from("b11", Vector2.DOWN)).is_equal("b01")


func test_left_and_right_step_through_a_single_column() -> void:
	for i: int in 3:
		_button("b%d" % i, Rect2(100, 100 + i * 100, 300, 60))
	assert_str(_from("b0", Vector2.RIGHT)).is_equal("b1")
	assert_str(_from("b0", Vector2.LEFT)).is_equal("b2")
	assert_str(_from("b2", Vector2.RIGHT)).is_equal("b0")


func test_items_under_a_window_and_disabled_items_are_left_out() -> void:
	_button("under", Rect2(400, 200, 100, 60))
	var off: Button = _button("off", Rect2(10, 10, 100, 60))
	off.disabled = true
	_button("free", Rect2(800, 500, 100, 60))
	var window: ColorRect = ColorRect.new()
	window.position = Vector2(300, 100)
	window.size = Vector2(400, 300)
	_root.add_child(window)
	var inside: Button = Button.new()
	inside.name = "inside"
	inside.size = Vector2(100, 60)
	window.add_child(inside)
	var names: Array[String] = []
	for item: MenuFocus.Item in MenuFocus.items(_root):
		names.append(String(item.control.name))
	assert_array(names).contains_exactly(["free", "inside"])


func test_rows_scrolled_out_of_sight_come_before_the_buttons_below_the_list() -> void:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.position = Vector2(100, 0)
	scroll.size = Vector2(300, 150)
	_root.add_child(scroll)
	var list: VBoxContainer = VBoxContainer.new()
	scroll.add_child(list)
	for i: int in 5:
		var row: Button = Button.new()
		row.name = "row%d" % i
		row.custom_minimum_size = Vector2(250, 60)
		list.add_child(row)
	_button("back", Rect2(100, 160, 250, 60))
	await await_idle_frame()
	assert_str(_from("row1", Vector2.DOWN)).is_equal("row2")
	assert_str(_from("row3", Vector2.DOWN)).is_equal("row4")
	assert_str(_from("row4", Vector2.DOWN)).is_equal("back")
	assert_str(_from("back", Vector2.UP)).is_equal("row1")


func test_a_lonely_item_keeps_the_focus() -> void:
	_button("only", Rect2(0, 0, 100, 60))
	var items: Array[MenuFocus.Item] = MenuFocus.items(_root)
	assert_object(MenuFocus.next(items[0], Vector2.LEFT, items)).is_null()


func _button(title: String, rect: Rect2) -> Button:
	var out: Button = Button.new()
	out.name = title
	out.position = rect.position
	out.size = rect.size
	_root.add_child(out)
	return out


func _from(title: String, direction: Vector2) -> String:
	var items: Array[MenuFocus.Item] = MenuFocus.items(_root)
	var from: MenuFocus.Item = MenuFocus.find(_root.find_child(title, true, false) as Control, items)
	return String(MenuFocus.next(from, direction, items).control.name)
