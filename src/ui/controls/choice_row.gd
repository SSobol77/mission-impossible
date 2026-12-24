# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Framed row with a caption on the left and the chosen value on the right; the whole row opens the list of
## values (M8-17).
class_name ChoiceRow
extends OptionButton

const TEXT_X: float = 36.0

var _caption: Label


func _init(key: String, compact: bool) -> void:
	theme_type_variation = UiDialogTheme.CHOICE
	focus_mode = Control.FOCUS_ALL
	alignment = HORIZONTAL_ALIGNMENT_RIGHT
	custom_minimum_size = Vector2(0, UiKit.TOUCH_TARGET)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_caption = UiKit.label(key, UiScreenTheme.small(UiDialogTheme.SETTING, compact))
	_caption.name = "Caption"
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	resized.connect(_arrange)


func _arrange() -> void:
	var end: float = get_theme_stylebox(&"normal").content_margin_left
	_caption.position = Vector2(TEXT_X, 0.0)
	_caption.size = Vector2(end - TEXT_X - 8.0, size.y)
