# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Contents of the results window (M8-17, source_assets/ui/screens/ui_neu_results_design.jpg): plate with the
## earned stars, one golden row per star reason, box with kills and time, and the credits plate on its lower
## edge, or the reason why the progress could not be saved.
class_name ResultsBoard
extends VBoxContainer

const MAX_STARS: int = 3
## Colour of a star that was not earned.
const STAR_OFF: Color = Color(0.2, 0.24, 0.28, 0.75)
const LINE: Color = Color(0.4, 0.55, 0.64, 0.7)

var result: MissionResult

var _compact: bool


func _init(p_result: MissionResult, compact: bool) -> void:
	result = p_result
	_compact = compact
	theme_type_variation = UiScreenTheme.small(UiDialogTheme.COLUMN, compact)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(StarPlate.new(result.stars, compact))
	for reason: String in result.star_reasons:
		add_child(_reason_row(ResultsScreen.star_reason_text(reason)))
	var group: VBoxContainer = UiKit.vbox(UiDialogTheme.OVERLAP)
	group.add_child(_stats_box())
	add_child(group)
	if result.campaign_error == OK:
		group.add_child(_credits_plate())
	else:
		add_child(_warning())


## Value of a "Kills %d" line, split at its number: caption and value have their own looks.
static func caption_of(key: String) -> String:
	return String(TranslationServer.translate(key)).get_slice("%", 0).strip_edges()


func _reason_row(text: String) -> PanelContainer:
	var row: HBoxContainer = UiKit.hbox(UiDialogTheme.ROW)
	row.add_child(_icon("star_small"))
	row.add_child(UiScreenTheme.label(text, UiScreenTheme.small(UiDialogTheme.REASON, _compact)))
	return _panel(UiDialogTheme.REASON_BOX, row)


func _stats_box() -> PanelContainer:
	var stats: HBoxContainer = UiKit.hbox(UiDialogTheme.ROW)
	stats.add_child(_stat("kills", "RESULT_KILLS", str(result.kills)))
	var divider: ColorRect = ColorRect.new()
	divider.color = LINE
	divider.custom_minimum_size = Vector2(1, 0)
	stats.add_child(divider)
	stats.add_child(_stat("stopwatch", "RESULT_TIME", MissionHud.format_time(result.time_s)))
	var column: VBoxContainer = VBoxContainer.new()
	column.add_child(stats)
	# Room for the plate on the lower edge.
	var room: Control = Control.new()
	room.custom_minimum_size.y = 10.0 if _compact else 22.0
	column.add_child(room)
	return _panel(UiDialogTheme.STATS_BOX, column)


func _stat(icon_name: String, key: String, value: String) -> HBoxContainer:
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_icon(icon_name))
	row.add_child(UiKit.label(caption_of(key) + ":", UiScreenTheme.small(UiDialogTheme.STAT, _compact)))
	row.add_child(UiKit.label(value, UiScreenTheme.small(UiDialogTheme.STAT_VALUE, _compact)))
	return row


func _credits_plate() -> HBoxContainer:
	var credits: int = result.campaign_credits if result.campaign_credits >= 0 else result.credits
	var row: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	row.add_child(_icon("coin"))
	var text: String = tr("RESULT_CREDITS") % credits
	row.add_child(UiKit.label(text, UiScreenTheme.small(UiDialogTheme.CREDITS, _compact)))
	var line: HBoxContainer = UiKit.hbox(UiWindowTheme.CARD_ITEM)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(_icon("credits_mark"))
	line.add_child(_panel(UiDialogTheme.CREDITS_BOX, row))
	var right: TextureRect = _icon("credits_mark")
	right.flip_h = true
	line.add_child(right)
	return line


func _warning() -> PanelContainer:
	var text: String = tr("RESULT_NOT_SAVED") % error_string(result.campaign_error)
	var label: Label = UiScreenTheme.label(text, UiScreenTheme.small(UiDialogTheme.WARNING, _compact))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return _panel(UiDialogTheme.BOX, label)


func _panel(variation: StringName, content: Control) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = UiScreenTheme.small(variation, _compact)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.add_child(content)
	return panel


func _icon(icon_name: String) -> TextureRect:
	var picture: Texture2D = UiScreenTheme.picture("icon_" + icon_name)
	return UiScreenTheme.image(picture, picture.get_size() * UiDialogTheme.SCALE * (0.8 if _compact else 1.0))


## Trapezoid plate with three stars between two golden wings and two thin lines.
class StarPlate:
	extends Control

	## Plate (without its shadow rim), star and wing of the picture in picture pixels.
	const PLATE: Vector2 = Vector2(473, 115)
	const RIM: float = 10.0
	const BORDER: float = 110.0
	const PITCH: float = 110.0
	const STAR_Y: float = 54.0
	const WING_GAP: float = -36.0
	const WING_Y: float = 68.0
	const LINE_Y: float = 40.0

	var stars: int
	var _scale: float
	# Held here: a texture that only `_draw` knows is freed before the frame is drawn.
	var _wing: Texture2D = UiScreenTheme.picture("icon_stars_wing")
	var _star: Texture2D = UiScreenTheme.picture("icon_star_gold")
	var _frame: FrameStyleBox = FrameStyleBox.new()

	func _init(earned: int, compact: bool) -> void:
		stars = earned
		_scale = UiDialogTheme.SCALE * (0.72 if compact else 1.0)
		custom_minimum_size = Vector2(PLATE.x, PLATE.y + 6.0) * _scale
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_frame.texture = UiScreenTheme.picture("stars_plate")
		_frame.units_per_pixel = _scale
		_frame.rim = RIM
		_frame.border_left = BORDER
		_frame.border_right = BORDER

	func _draw() -> void:
		var middle: float = size.x * 0.5
		var plate: Rect2 = Rect2(middle - PLATE.x * _scale * 0.5, 0.0, PLATE.x * _scale, PLATE.y * _scale)
		var extent: Vector2 = _wing.get_size() * _scale
		var top: float = WING_Y * _scale - extent.y * 0.5
		var reach: float = plate.size.x * 0.5 + WING_GAP * _scale + extent.x
		draw_texture_rect(_wing, Rect2(middle - reach, top, extent.x, extent.y), false)
		draw_texture_rect(_wing, Rect2(middle + reach - extent.x, top, -extent.x, extent.y), false)
		var y: float = LINE_Y * _scale
		for side: float in [-1.0, 1.0]:
			var outer: float = middle + side * size.x * 0.5
			draw_line(Vector2(outer, y), Vector2(middle + side * (plate.size.x * 0.5 - 14.0 * _scale), y), LINE, 1.5)
			draw_line(Vector2(outer, y - 7.0), Vector2(outer, y + 7.0), LINE, 1.5)
		_frame.draw(get_canvas_item(), plate)
		var star_size: Vector2 = _star.get_size() * _scale
		for i: int in MAX_STARS:
			var center: Vector2 = Vector2(middle + (float(i) - 1.0) * PITCH * _scale, STAR_Y * _scale)
			var tint: Color = Color.WHITE if i < stars else STAR_OFF
			draw_texture_rect(_star, Rect2(center - star_size * 0.5, star_size), false, tint)
