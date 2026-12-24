# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Riveted window with title plate, optional status plate, scrolling contents and a row of buttons at its
## foot (M8-15, source_assets/ui/screens/ui_neu_mp_*_design.jpg). DIALOG and ARCHIVE are the narrower windows
## of the pause menu, the results and the cinematics (M8-17), which are as tall as their contents.
##
## The control covers its parent; the frame is drawn in the middle of the safe area, as tall as its
## contents need between the height of the design and the height of the screen. Longer contents scroll.
class_name MenuWindow
extends Container

enum Style { FOOTER, TALL, OPEN, DIALOG, ARCHIVE }
## What stands beside the title.
enum Emblem { WINGS, LAUREL, NONE }

## Measures of the pictures in picture pixels: frame, title plate and status plate.
const WIDTH: float = 1675.0
const DIALOG_WIDTH: float = 1088.0
const HEIGHTS: Dictionary[Style, float] = {
	Style.FOOTER: 962.0, Style.TALL: 1047.0, Style.OPEN: 962.0, Style.DIALOG: 0.0, Style.ARCHIVE: 0.0
}
const ART: Dictionary[Style, String] = {
	Style.FOOTER: "window",
	Style.TALL: "window_tall",
	Style.OPEN: "window_open",
	Style.DIALOG: "window_open",
	Style.ARCHIVE: "window",
}
## Bottom of the header strip, title plate (top, height) and height of the footer strip.
const HEADER: Dictionary[Style, float] = {
	Style.FOOTER: 178.0, Style.TALL: 235.0, Style.OPEN: 178.0, Style.DIALOG: 178.0, Style.ARCHIVE: 178.0
}
const TITLE_PLATE: Dictionary[Style, Vector2] = {
	Style.FOOTER: Vector2(32, 148),
	Style.TALL: Vector2(45, 114),
	Style.OPEN: Vector2(32, 148),
	Style.DIALOG: Vector2(31, 140),
	Style.ARCHIVE: Vector2(31, 147),
}
const FOOTER: float = 228.0
const TITLE_WIDTH: float = 1085.0
## Plate of a DIALOG with a short title; longer ones take LONG_TITLE_WIDTH.
const DIALOG_TITLE_WIDTH: float = 684.0
const LONG_TITLE_WIDTH: float = 840.0
## Part of the title plate behind its slanted ends and screws.
const TITLE_INSET: float = 82.0
const WING: Vector2 = Vector2(116, 66)
const DIALOG_WING: Vector2 = Vector2(98, 56)
## Laurel of the results and its distance from the end of the plate.
const LAUREL: Vector2 = Vector2(72, 108)
const LAUREL_X: float = 96.0
## Small plate that hangs under the title of a DIALOG: overlap with the title plate, height.
const TAB: Vector2 = Vector2(28, 38)
## Tab drawn as a line, with its ends beside the text, and the winged star that hangs on the title plate.
const LINE_TAB_HEIGHT: float = 56.0
const STAR: Vector2 = Vector2(340, 62)
const STATUS_PLATE: Rect2 = Rect2(0, 159, 688, 79)
const SPINNER_SIZE: float = 48.0
## Distances of contents and buttons from the frame.
const SIDE: float = 95.0
const FOOT: float = 73.0
const COMPACT_OPEN_FOOT: float = 44.0
const GAP: float = 34.0
## Phones need the height for the 48 dp keys of the code page.
const COMPACT_GAP: float = 14.0
## Room under the header of a phone window with a small plate below its title.
const COMPACT_TAB_GAP: float = 32.0
## Keeps rounding from bringing up the scroll bar.
const SLACK: float = 4.0
## Smallest distance of the frame from the edge of the screen in units (large screens, phones).
const MARGINS: Vector2 = Vector2(40, 6)

var style: Style
var compact: bool
## Width of the title plate in picture pixels.
var title_width: float = TITLE_WIDTH
## Distance of the contents from the header strip and of the buttons from the lower edge, in picture pixels.
var head_gap: float
var foot: float
## Width of the frame and distance of its contents from the sides, in picture pixels.
var frame_width: float = WIDTH
var side: float = SIDE
## The wings stand next to the title and may reach over the slanted ends of the plate.
var close_wings: bool = false
## False when the title stands on the header strip itself (aircraft swap).
var title_plate: bool = true
var emblem: Emblem = Emblem.WINGS:
	set(value):
		emblem = value
		queue_sort()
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
## Second line on the title plate (results), and the text of the hanging tab.
var _subtitle: Label
var _tab: Label
var _tab_frame: FrameStyleBox
var _tab_is_line: bool = false
var _star: Texture2D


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
	head_gap = COMPACT_GAP if compact else GAP
	foot = COMPACT_OPEN_FOOT if style == Style.OPEN and compact else FOOT
	if is_dialog():
		title_width = DIALOG_TITLE_WIDTH
		frame_width = DIALOG_WIDTH
		close_wings = true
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


## Narrow window of the pause menu, results and cinematics.
func is_dialog() -> bool:
	return style in [Style.DIALOG, Style.ARCHIVE]


## Second line under the title, on the same plate.
func set_subtitle(key: String) -> void:
	if _subtitle == null:
		_subtitle = UiKit.label("", UiScreenTheme.small(UiDialogTheme.SUBTITLE, compact))
		_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_subtitle)
	_subtitle.text = key
	queue_sort()


## Picture beside the title, mirrored on the right.
func set_wing(art: String) -> void:
	_wing = UiScreenTheme.picture(art)


## Winged star on the lower edge of the title plate.
func set_star(shown: bool) -> void:
	_star = UiScreenTheme.picture("icon_finale_star") if shown else null
	queue_redraw()


## Text of the small tab under the title; `art` = "finale_tab" gives the line of the campaign report.
func set_tab(key: String, art: String = "title_tab") -> void:
	if _tab == null:
		_tab_is_line = art == "finale_tab"
		_tab_frame = UiWindowTheme.plate_frame(art, 0.0, UiDialogTheme.SCALE)
		_tab_frame.border_left = 50.0
		_tab_frame.border_right = 50.0
		_tab_frame.border_top = 0.0
		_tab_frame.border_bottom = 0.0
		_tab = UiKit.label("", UiDialogTheme.TAB_TEXT)
		if _tab_is_line:
			_tab_frame.border_left = 205.0
			_tab_frame.border_right = 205.0
			_tab.theme_type_variation = UiScreenTheme.small(UiReportTheme.TAB_LINE, compact)
		_tab.uppercase = true
		_tab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_tab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_tab)
		if _tab_is_line:
			head_gap = 88.0 if compact else 80.0
		elif compact:
			head_gap = COMPACT_TAB_GAP
	_tab.text = key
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
	var wanted: float = (HEADER[style] + head_gap + _gap()) * scaling + _foot_height() + SLACK
	wanted += _content_height()
	var frame_size: Vector2 = Vector2(minf(frame_width * UiWindowTheme.SCALE, area.size.x), 0.0)
	frame_size.y = minf(maxf(wanted, HEIGHTS[style] * scaling), area.size.y)
	return Rect2((area.get_center() - frame_size * 0.5).round(), frame_size)


func _content_height() -> float:
	var height: float = 0.0
	for child: Node in scroll.get_children():
		if child is Control and not child is ScrollBar:
			height += (child as Control).get_combined_minimum_size().y
	return height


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
	if title_plate:
		_plate.draw(get_canvas_item(), _title_rect(frame))
	if _tab != null:
		_tab_frame.draw(get_canvas_item(), _tab_rect(frame))
	if _star != null:
		var extent: Vector2 = STAR * unit_scale()
		var at: Vector2 = Vector2(frame.get_center().x, _title_rect(frame).end.y - 4.0 * unit_scale())
		draw_texture_rect(_star, Rect2(at - extent * 0.5, extent), false)
	if _wings_inside:
		_draw_wings()


func _draw_wings() -> void:
	if emblem == Emblem.NONE:
		return
	draw_texture_rect(_wing, _wing_rects[0], false)
	# A negative width mirrors the picture.
	var right: Rect2 = _wing_rects[1]
	draw_texture_rect(_wing, Rect2(right.position, Vector2(-right.size.x, right.size.y)), false)


func _gap() -> float:
	return COMPACT_GAP if compact else GAP


## Height of the footer strip; buttons with two lines of text need more than the picture has.
func _foot_height() -> float:
	var strip: float = FOOTER * unit_scale()
	if style == Style.DIALOG or (style == Style.OPEN and compact):
		strip = 0.0
	return maxf(strip, foot * unit_scale() + actions.get_combined_minimum_size().y + 4.0)


func _title_rect(frame: Rect2) -> Rect2:
	var scaling: float = unit_scale()
	var plate: Vector2 = TITLE_PLATE[style] * scaling
	var width: float = minf(title_width * UiWindowTheme.SCALE, frame.size.x * (0.8 if is_dialog() else 0.76))
	if not title_plate:
		width = frame.size.x * 0.9
	return Rect2(frame.get_center().x - width * 0.5, frame.position.y + plate.x, width, plate.y)


func _tab_rect(frame: Rect2) -> Rect2:
	var plate: Rect2 = _title_rect(frame)
	if _tab_is_line:
		return _line_tab_rect(frame, plate)
	var width: float = minf(_tab.get_minimum_size().x + 60.0, plate.size.x)
	# On phones the text needs more height than the frame's scale gives the tab.
	var height: float = maxf(TAB.y * UiWindowTheme.SCALE, _tab.get_minimum_size().y)
	var top: float = plate.end.y - (TAB.x if not compact else 8.0) * unit_scale()
	return Rect2(plate.get_center().x - width * 0.5, top, width, height)


func _line_tab_rect(frame: Rect2, plate: Rect2) -> Rect2:
	var ends: float = 2.0 * 205.0 * UiDialogTheme.SCALE
	var width: float = minf(_tab.get_minimum_size().x + ends, frame.size.x - 160.0 * unit_scale())
	var height: float = maxf(LINE_TAB_HEIGHT * UiDialogTheme.SCALE, _tab.get_minimum_size().y + 6.0)
	return Rect2(plate.get_center().x - width * 0.5, plate.end.y + 18.0 * unit_scale(), width, height)


func _status_rect(frame: Rect2) -> Rect2:
	var scaling: float = unit_scale()
	var width: float = maxf(STATUS_PLATE.size.x * scaling, _status_row.get_combined_minimum_size().x + 200.0 * scaling)
	var top: float = frame.position.y + STATUS_PLATE.position.y * scaling
	return Rect2(frame.get_center().x - width * 0.5, top, width, STATUS_PLATE.size.y * scaling)


func _arrange() -> void:
	var scaling: float = unit_scale()
	var frame: Rect2 = frame_rect()
	_arrange_title(_title_rect(frame))
	if _tab != null:
		fit_child_in_rect(_tab, _tab_rect(frame))
	if style == Style.TALL:
		fit_child_in_rect(_status_row, _status_rect(frame))
	var foot_height: float = _foot_height()
	var left: float = frame.position.x + side * scaling
	var width: float = frame.size.x - 2.0 * side * scaling
	var top: float = frame.position.y + (HEADER[style] + head_gap) * scaling
	# The scroll area is a little wider than its contents, so that glows and focus rings are not cut off.
	fit_child_in_rect(scroll, Rect2(left, top, width, frame.end.y - foot_height - _gap() * scaling - top))
	# Glowing frames reach beyond their controls: cut them only where the contents scroll.
	scroll.clip_contents = _content_height() > scroll.size.y
	var buttons: float = actions.get_combined_minimum_size().y
	fit_child_in_rect(actions, Rect2(left, frame.end.y - foot * scaling - buttons, width, buttons))


## The largest title that fits; long ones push the wings out over the ends of the plate, as in the design.
func _arrange_title(plate: Rect2) -> void:
	var scaling: float = unit_scale()
	var wing: Vector2 = (DIALOG_WING if close_wings else WING) * scaling
	var room: float = plate.size.x - 2.0 * TITLE_INSET * scaling
	if emblem == Emblem.LAUREL:
		room = plate.size.x - 2.0 * (LAUREL_X + LAUREL.x * 0.6) * scaling
	elif not title_plate:
		room = plate.size.x - 2.0 * (wing.x + 24.0 * scaling)
	var text_width: float = 0.0
	var sizes: Array[StringName] = [UiWindowTheme.TITLE, UiWindowTheme.TITLE_LONG, UiWindowTheme.TITLE_LONGEST]
	if is_dialog():
		sizes[0] = UiDialogTheme.TITLE
	for variation: StringName in sizes:
		_title.theme_type_variation = UiScreenTheme.small(variation, compact)
		text_width = _title.get_minimum_size().x
		if text_width <= room and (style != Style.TALL or variation != UiWindowTheme.TITLE):
			break
	var line: Rect2 = plate
	if _subtitle != null and _subtitle.text != "":
		line.size.y = plate.size.y * 0.68
		var below: Rect2 = plate.grow_individual(-TITLE_INSET * scaling, 0.0, -TITLE_INSET * scaling, 0.0)
		below.position.y = plate.position.y + plate.size.y * 0.58
		below.size.y = plate.size.y * 0.36
		fit_child_in_rect(_subtitle, below)
	fit_child_in_rect(_title, line)
	if emblem == Emblem.LAUREL:
		_place_laurels(plate)
		return
	var gap: float = (24.0 if close_wings else 40.0) * scaling
	# The wings of a dialog may stand on the slanted ends of its plate.
	var wing_room: float = plate.size.x - 2.0 * 14.0 * scaling if close_wings else room
	_wings_inside = text_width + 2.0 * (wing.x + gap) <= wing_room
	for side: int in 2:
		var direction: float = -1.0 if side == 0 else 1.0
		var offset: float = (
			text_width * 0.5 + gap + wing.x * 0.5 if _wings_inside else plate.size.x * 0.5 + 8.0 * scaling
		)
		var center: Vector2 = plate.get_center() + Vector2(direction * offset, 0.0)
		_wing_rects[side] = Rect2(center - wing * 0.5, wing)


func _place_laurels(plate: Rect2) -> void:
	_wing = UiScreenTheme.picture("icon_laurel")
	_wings_inside = true
	var laurel: Vector2 = LAUREL * unit_scale()
	for side: int in 2:
		var x: float = LAUREL_X * unit_scale()
		var center: Vector2 = Vector2(plate.position.x + x if side == 0 else plate.end.x - x, plate.get_center().y)
		_wing_rects[side] = Rect2(center - laurel * 0.5, laurel)
