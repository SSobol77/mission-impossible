# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Credits page of the main menu (M8-17, source_assets/ui/screens/ui_neu_credits_design.jpg): panel with golden
## corners, winged star, author and copyright line. The licence of the third-party aircraft model asks for its
## author's name, so one small line names them; the finale roll (`CreditsScreen`) has the full list.
class_name CreditsPage
extends InfoPage

## The author's name is the same in every language.
const AUTHOR: String = "Siergej Sobolewski"
const PANEL_WIDTH: float = 710.0
const BACK_WIDTH: float = 635.0


func _init() -> void:
	super()
	name = "CreditsPage"


func _build() -> void:
	_add_header("MENU_CREDITS", "CREDITS_SUBTITLE", "credits_wing")
	var column: VBoxContainer = UiKit.vbox(UiScreenTheme.small(UiDialogTheme.ABOUT, compact))
	var scaling: float = UiDialogTheme.SCALE * (0.6 if compact else 1.0)
	column.add_child(_icon("pilot_wings", scaling))
	var role: Label = _label("CREDITS_ROLE", UiDialogTheme.ROLE)
	role.uppercase = true
	column.add_child(role)
	var author: Label = _label(AUTHOR, UiDialogTheme.AUTHOR)
	author.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(author)
	column.add_child(_label("CREDITS_WORK", UiDialogTheme.WORK))
	column.add_child(_icon("credits_line", UiDialogTheme.SCALE * (0.8 if compact else 1.0)))
	column.add_child(_label("CREDITS_RIGHTS", UiDialogTheme.RIGHTS))
	column.add_child(_label("CREDITS_THIRD_PARTY", UiTheme.MENU_VERSION))
	var panel: PanelContainer = _panel(UiDialogTheme.ABOUT_BOX, column)
	panel.custom_minimum_size.x = PANEL_WIDTH
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	add_child(panel)
	_add_footer(BACK_WIDTH)
