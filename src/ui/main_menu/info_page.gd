# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Page of the main menu with a winged title, contents, a wide Back button and the version line (M8-17):
## base of Help and Credits.
class_name InfoPage
extends VBoxContainer

signal closed

const WIDTH: float = 756.0
const BACK_HEIGHT: float = 84.0

var back_button: DialogButton
var compact: bool = false


func _init() -> void:
	visible = false
	custom_minimum_size.x = WIDTH
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Builds the page again for the size of the screen and the language of now.
func open() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	compact = UiScreenTheme.is_compact(get_viewport_rect().size)
	theme_type_variation = UiScreenTheme.small(UiDialogTheme.PAGE, compact)
	_build()
	show()
	back_button.grab_focus(true)


func close() -> void:
	closed.emit()


## Every text of the page (tests).
func texts() -> PackedStringArray:
	var out: PackedStringArray = []
	for node: Node in find_children("*", "", true, false):
		if node is Label:
			out.append(tr((node as Label).text))
		elif node is RichTextLabel:
			out.append((node as RichTextLabel).get_parsed_text())
	return out


## Contents of the page; subclasses override it.
func _build() -> void:
	pass


func _add_header(title: String, subtitle: String, wing_name: String) -> void:
	var line: HBoxContainer = UiKit.hbox(UiDialogTheme.HEADER_ROW)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	var wing: Texture2D = UiScreenTheme.picture("icon_" + wing_name)
	var extent: Vector2 = wing.get_size() * UiDialogTheme.PAGE_SCALE * (0.65 if compact else 1.0)
	line.add_child(UiScreenTheme.image(wing, extent))
	var heading: Label = _label(title, UiDialogTheme.PAGE_TITLE)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	heading.uppercase = true
	line.add_child(heading)
	var right: TextureRect = UiScreenTheme.image(wing, extent)
	right.flip_h = true
	line.add_child(right)
	add_child(line)
	var below: Label = _label(subtitle, UiDialogTheme.PAGE_SUBTITLE)
	below.uppercase = true
	add_child(below)


func _add_footer(width: float) -> void:
	back_button = DialogButton.make("CAMPAIGN_BACK", close, UiSounds.BACK, UiDialogTheme.PAGE_BUTTON, "back")
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(width, UiKit.TOUCH_TARGET if compact else BACK_HEIGHT)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(back_button)
	var version: Label = UiKit.label(MainMenu.version_text(), UiTheme.MENU_VERSION)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(version)


## Centred label that wraps.
func _label(key: String, variation: StringName) -> Label:
	var out: Label = UiScreenTheme.label(key, UiScreenTheme.small(variation, compact))
	out.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return out


func _panel(variation: StringName, content: Control) -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.theme_type_variation = UiScreenTheme.small(variation, compact)
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.add_child(content)
	return panel


func _icon(icon_name: String, scale_factor: float) -> TextureRect:
	var picture: Texture2D = UiScreenTheme.picture("icon_" + icon_name)
	return UiScreenTheme.image(picture, picture.get_size() * scale_factor)
