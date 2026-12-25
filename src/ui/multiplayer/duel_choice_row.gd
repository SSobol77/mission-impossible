# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Caption and one toggle button per choice side by side; large text on a small screen puts the caption
## above the choices and lets those wrap. Used for the connection, side and map of a duel.
class_name DuelChoiceRow
extends HFlowContainer

## Smallest button with a picture, viewport units.
const PICTURE_SIZE: Vector2 = Vector2(230.0, 170.0)
const COMPACT_PICTURE_SIZE: Vector2 = Vector2(150.0, 134.0)

var _compact: bool
var _choices: HFlowContainer = HFlowContainer.new()
var _group: ButtonGroup = ButtonGroup.new()


func _init(caption: String, art: String, compact: bool) -> void:
	_compact = compact
	theme_type_variation = UiWindowTheme.LINK_FLOW
	alignment = FlowContainer.ALIGNMENT_CENTER
	var heading: HBoxContainer = UiKit.hbox()
	add_child(heading)
	var texture: Texture2D = UiScreenTheme.picture(art)
	var scaling: float = UiWindowTheme.COMPACT_SCALE if compact else UiWindowTheme.SCALE
	var icon: TextureRect = UiScreenTheme.image(texture, texture.get_size() * scaling)
	icon.self_modulate = UiWindowTheme.GREY
	heading.add_child(icon)
	var label: Label = UiKit.label(caption, UiScreenTheme.small(UiWindowTheme.CAPTION, compact))
	label.uppercase = true
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(label)
	heading.add_child(VSeparator.new())
	_choices.theme_type_variation = UiWindowTheme.LINK_FLOW
	_choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_choices)


## The button is named after its text key.
func add(key: String, icon: Texture2D, chosen: bool, on_chosen: Callable) -> Button:
	var choice: Button = Button.new()
	choice.name = key
	choice.text = key
	choice.icon = icon
	choice.theme_type_variation = UiWindowTheme.LINK_BUTTON
	choice.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	choice.custom_minimum_size.y = UiKit.TOUCH_TARGET
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	choice.toggle_mode = true
	choice.button_group = _group
	choice.button_pressed = chosen
	choice.pressed.connect(on_chosen)
	_choices.add_child(choice)
	return choice


## Like `add`, but the button shows a picture of the choice (a map) with the name below it.
func add_picture(key: String, picture: Texture2D, chosen: bool, on_chosen: Callable) -> Button:
	var choice: Button = add(key, null, chosen, on_chosen)
	choice.text = ""
	choice.custom_minimum_size = COMPACT_PICTURE_SIZE if _compact else PICTURE_SIZE
	var margin: MarginContainer = MarginContainer.new()
	margin.theme_type_variation = UiWindowTheme.PICTURE_MARGIN
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	choice.add_child(margin)
	var column: VBoxContainer = UiKit.vbox(UiScreenTheme.TIGHT_COLUMN)
	margin.add_child(column)
	var image: TextureRect = TextureRect.new()
	image.texture = picture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(image)
	var caption: Label = UiKit.label(key, UiScreenTheme.small(UiWindowTheme.PLATE, _compact))
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(caption)
	# Large text or a long name makes the button larger.
	column.minimum_size_changed.connect(_fit.bind(choice, margin))
	_fit(choice, margin)
	for part: Control in [margin, column, image, caption]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return choice


func _fit(choice: Button, margin: MarginContainer) -> void:
	var smallest: Vector2 = COMPACT_PICTURE_SIZE if _compact else PICTURE_SIZE
	choice.custom_minimum_size = smallest.max(margin.get_combined_minimum_size())
