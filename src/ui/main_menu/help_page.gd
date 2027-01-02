# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Help page of the main menu (M8-17, source_assets/ui/screens/ui_neu_help_design.jpg): golden strip with the
## first step and one framed panel per way of control.
class_name HelpPage
extends InfoPage

## Pictogram and text key of each panel. The texts have the form "Heading • text".
const PANELS: Array[Array] = [
	["keyboard", "HELP_KEYS"],
	["gamepad", "HELP_PAD"],
	["radar", "HELP_RADAR"],
]
## Panels for touch screens, and for computers.
const TOUCH_PANELS: Array[Array] = [["touch", "HELP_TOUCH"]]
const COMPUTER_PANELS: Array[Array] = [["gamepad", "HELP_JOYSTICK"], ["info", "HELP_MOUSE"]]
## Texts for the flight without helpers.
const REAL_TEXTS: Dictionary[String, String] = {
	"HELP_KEYS": "HELP_KEYS_REAL", "HELP_PAD": "HELP_PAD_REAL", "HELP_JOYSTICK": "HELP_JOYSTICK_REAL"
}
const SEPARATOR: String = " • "
const ICON_WIDTH: float = 62.0


func _init() -> void:
	super()
	name = "HelpPage"


func _build() -> void:
	_add_header("MENU_HELP", "HELP_SUBTITLE", "help_wing")
	var strip: HBoxContainer = UiKit.hbox(UiScreenTheme.ROW)
	strip.add_child(_icon("info", UiDialogTheme.PAGE_SCALE))
	strip.add_child(UiScreenTheme.label("HELP_START", UiScreenTheme.small(UiDialogTheme.INFO, compact)))
	add_child(_panel(UiDialogTheme.INFO_STRIP, strip))
	var panels: Array[Array] = TOUCH_PANELS + PANELS if TouchControls.touch_mode_requested() else PANELS
	if not OS.has_feature("mobile"):
		panels = panels + COMPUTER_PANELS
	for entry: Array in panels:
		var icon_name: String = entry[0]
		var key: String = entry[1]
		if REAL_TEXTS.has(key) and not SlimBuild.has_flight_aids():
			key = REAL_TEXTS[key]
		add_child(_help_panel(icon_name, tr(key)))
	_add_footer(WIDTH)


func _help_panel(icon_name: String, text: String) -> PanelContainer:
	var row: HBoxContainer = UiKit.hbox(UiDialogTheme.ROW)
	var picture: TextureRect = _icon(icon_name, UiDialogTheme.PAGE_SCALE)
	picture.custom_minimum_size.x = ICON_WIDTH
	row.add_child(picture)
	var body: RichTextLabel = RichTextLabel.new()
	body.theme_type_variation = UiScreenTheme.small(UiDialogTheme.HELP_TEXT, compact)
	body.fit_content = true
	body.scroll_active = false
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var heading: String = text.get_slice(SEPARATOR, 0) if text.contains(SEPARATOR) else ""
	if heading != "":
		body.push_bold()
		body.add_text(heading)
		body.pop()
	body.add_text(text.substr(heading.length()))
	row.add_child(body)
	return _panel(UiDialogTheme.HELP_BOX, row)
