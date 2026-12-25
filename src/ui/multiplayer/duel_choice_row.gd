# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Caption and one toggle button per choice side by side; large text on a small screen puts the caption
## above the choices and lets those wrap. Used for the connection, side and map of a duel.
class_name DuelChoiceRow
extends HFlowContainer

var _choices: HFlowContainer = HFlowContainer.new()
var _group: ButtonGroup = ButtonGroup.new()


func _init(caption: String, art: String, compact: bool) -> void:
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
