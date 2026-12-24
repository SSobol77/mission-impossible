# SPDX-License-Identifier: GPL-2.0-only
## Riveted window with title plate, optional status plate, scrolling contents and a row of buttons at its
## foot (M8-15, source_assets/ui/screens/ui_neu_mp_*_design.jpg).
##
## The control covers its parent; the frame is drawn in the middle of the safe area, as tall as its
## contents need between the height of the design and the height of the screen. Longer contents scroll.
class_name MenuWindow
extends Container

enum Style { FOOTER, TALL, OPEN }

## Measures of the pictures in picture pixels: frame, title plate and status plate.
const WIDTH: float = 1675.0
const HEIGHTS: Dictionary[Style, float] = {Style.FOOTER: 962.0, Style.TALL: 1047.0, Style.OPEN: 962.0}
const ART: Dictionary[Style, String] = {Style.FOOTER: "window", Style.TALL: "window_tall", Style.OPEN: "window_open"}
## Bottom of the header strip, title plate (top, height) and height of the footer strip.
const HEADER: Dictionary[Style, float] = {Style.FOOTER: 178.0, Style.TALL: 235.0, Style.OPEN: 178.0}
const TITLE_PLATE: Dictionary[Style, Vector2] = {
	Style.FOOTER: Vector2(32, 148), Style.TALL: Vector2(45, 114), Style.OPEN: Vector2(32, 148)
}
const FOOTER: float = 228.0
const TITLE_WIDTH: float = 1085.0
## Part of the title plate behind its slanted ends and screws.
const TITLE_INSET: float = 82.0
const WING: Vector2 = Vector2(116, 66)
const STATUS_PLATE: Rect2 = Rect2(0, 159, 688, 79)
const SPINNER_SIZE: float = 48.0
## Distances of contents and buttons from the frame.
const SIDE: float = 95.0
const FOOT: float = 73.0
const COMPACT_OPEN_FOOT: float = 44.0
const GAP: float = 34.0
## Phones need the height for the 48 dp keys of the code page.
const COMPACT_GAP: float = 14.0
## Keeps rounding from bringing up the scroll bar.
const SLACK: float = 4.0
## Smallest distance of the frame from the edge of the screen in units (large screens, phones).
const MARGINS: Vector2 = Vector2(40, 6)

var style: Style
var compact: bool
var scroll: ScrollContainer
var actions: HBoxContainer

var _frame: FrameStyleBox
var _plate: FrameStyleBox
var _status_frame: FrameStyleBox
var _title: Label
var _wing: Texture2D
## Wings beside the title, and whether they lie on the plate or under its ends.
var _wing_rects: Array[Rect2] = [Rect2(), Rect2()]
var _wings_inside: bool = true
var _status_row: HBoxContainer
var _status: Label


func _init(p_style: Style, p_compact: bool) -> void:
	style = p_style
	compact = p_compact
	name = "MenuWindow"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var scaling: float = unit_scale()
	_frame = UiWindowTheme.window_frame(ART[style], scaling)
	_plate = UiWindowTheme.plate_frame("window_title", 120.0, scaling)
	_status_frame = UiWindowTheme.plate_frame("window_status", 110.0, scaling)
	_wing = UiScreenTheme.picture("icon_title_wing")
	_title = Label.new()
	_title.name = "Title"
	_title.uppercase = true
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title)
	if style == Style.TALL:
		_status_row = UiKit.hbox(UiScreenTheme.ROW)
		_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
		_status_row.add_child(Spinner.new(SPINNER_SIZE * scaling))
		_status = UiKit.label("", UiScreenTheme.small(UiWindowTheme.STATUS, compact))
		_status.uppercase = true
		_status_row.add_child(_status)
		add_child(_status_row)
	scroll = UiKit.scroll_area()
	add_child(scroll)
	actions = UiKit.hbox(UiWindowTheme.ACTIONS)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(actions)


func _enter_tree() -> void:
	SafeArea.notifier().insets_changed.connect(queue_sort)


func _exit_tree() -> void:
	SafeArea.notifier().insets_changed.disconnect(queue_sort)


## Viewport units per picture pixel.
func unit_scale() -> float:
	return UiWindowTheme.COMPACT_SCALE if compact else UiWindowTheme.SCALE


func set_title(key: String) -> void:
	_title.text = key
	queue_sort()


## Text on the second plate of a TALL window.
func set_status(key: String) -> void:
	_status.text = key


func set_content(content: Control) -> void:
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	content.minimum_size_changed.connect(queue_sort)


## Rectangle of the frame, without its shadow.
func frame_rect() -> Rect2:
	var scaling: float = unit_scale()
	var window: Vector2 = Vector2(DisplayServer.window_get_size())
	var area: Rect2 = SafeArea.rect_in(size, window).grow(-(MARGINS.y if compact else MARGINS.x))
	var wanted: float = (HEADER[style] + 2.0 * _gap()) * scaling + _foot_height() + SLACK
	for child: Node in scroll.get_children():
		if child is Control and not child is ScrollBar:
			wanted += (child as Control).get_combined_minimum_size().y
	var frame_size: Vector2 = Vector2(minf(WIDTH * UiWindowTheme.SCALE, area.size.x), 0.0)
	frame_size.y = minf(maxf(wanted, HEIGHTS[style] * scaling), area.size.y)
	return Rect2((area.get_center() - frame_size * 0.5).round(), frame_size)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_SORT_CHILDREN:
			_arrange()
			queue_redraw()
		NOTIFICATION_TRANSLATION_CHANGED, NOTIFICATION_THEME_CHANGED:
			queue_sort()


func _draw() -> void:
	var frame: Rect2 = frame_rect()
	_frame.draw(get_canvas_item(), frame)
	if style == Style.TALL:
		_status_frame.draw(get_canvas_item(), _status_rect(frame))
	if not _wings_inside:
		_draw_wings()
	_plate.draw(get_canvas_item(), _title_rect(frame))
	if _wings_inside:
		_draw_wings()


func _draw_wings() -> void:
	draw_texture_rect(_wing, _wing_rects[0], false)
	# A negative width mirrors the picture.
	var right: Rect2 = _wing_rects[1]
	draw_texture_rect(_wing, Rect2(right.position, Vector2(-right.size.x, right.size.y)), false)


func _foot() -> float:
	return COMPACT_OPEN_FOOT if style == Style.OPEN and compact else FOOT


func _gap() -> float:
	return COMPACT_GAP if compact else GAP


## Height of the footer strip; buttons with two lines of text need more than the picture has.
func _foot_height() -> float:
	var strip: float = 0.0 if style == Style.OPEN and compact else FOOTER * unit_scale()
	return maxf(strip, _foot() * unit_scale() + actions.get_combined_minimum_size().y + 4.0)


func _title_rect(frame: Rect2) -> Rect2:
	var scaling: float = unit_scale()
	var plate: Vector2 = TITLE_PLATE[style] * scaling
	var width: float = minf(TITLE_WIDTH * UiWindowTheme.SCALE, frame.size.x * 0.76)
	return Rect2(frame.get_center().x - width * 0.5, frame.position.y + plate.x, width, plate.y)


func _status_rect(frame: Rect2) -> Rect2:
	var scaling: float = unit_scale()
	var width: float = maxf(STATUS_PLATE.size.x * scaling, _status_row.get_combined_minimum_size().x + 200.0 * scaling)
	var top: float = frame.position.y + STATUS_PLATE.position.y * scaling
	return Rect2(frame.get_center().x - width * 0.5, top, width, STATUS_PLATE.size.y * scaling)


func _arrange() -> void:
	var scaling: float = unit_scale()
	var frame: Rect2 = frame_rect()
	_arrange_title(_title_rect(frame))
	if style == Style.TALL:
		fit_child_in_rect(_status_row, _status_rect(frame))
	var foot: float = _foot_height()
	var left: float = frame.position.x + SIDE * scaling
	var width: float = frame.size.x - 2.0 * SIDE * scaling
	var top: float = frame.position.y + (HEADER[style] + _gap()) * scaling
	# The scroll area is a little wider than its contents, so that glows and focus rings are not cut off.
	fit_child_in_rect(scroll, Rect2(left, top, width, frame.end.y - foot - _gap() * scaling - top))
	var buttons: float = actions.get_combined_minimum_size().y
	fit_child_in_rect(actions, Rect2(left, frame.end.y - _foot() * scaling - buttons, width, buttons))


## The largest title that fits; long ones push the wings out over the ends of the plate, as in the design.
func _arrange_title(plate: Rect2) -> void:
	var scaling: float = unit_scale()
	var wing: Vector2 = WING * scaling
	var room: float = plate.size.x - 2.0 * TITLE_INSET * scaling
	var text_width: float = 0.0
	for variation: StringName in [UiWindowTheme.TITLE, UiWindowTheme.TITLE_LONG, UiWindowTheme.TITLE_LONGEST]:
		_title.theme_type_variation = UiScreenTheme.small(variation, compact)
		text_width = _title.get_minimum_size().x
		if text_width <= room and (style != Style.TALL or variation != UiWindowTheme.TITLE):
			break
	fit_child_in_rect(_title, plate)
	var gap: float = 40.0 * scaling
	_wings_inside = text_width + 2.0 * (wing.x + gap) <= room
	for side: int in 2:
		var direction: float = -1.0 if side == 0 else 1.0
		var offset: float = (
			text_width * 0.5 + gap + wing.x * 0.5 if _wings_inside else plate.size.x * 0.5 + 8.0 * scaling
		)
		var center: Vector2 = plate.get_center() + Vector2(direction * offset, 0.0)
		_wing_rects[side] = Rect2(center - wing * 0.5, wing)
