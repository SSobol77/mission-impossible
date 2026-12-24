# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Replay list of the campaign cinematics the player has seen (M7-11, look of M8-17), opened from the campaign map.
## One button per cinematic in story order (its translated title); Back (or Esc / gamepad B) closes.
## The list scrolls on short screens.
class_name CinematicGallery
extends Control

signal chosen(id: StringName)
signal closed

const BACK_WIDTH: float = 298.0

var ids: Array[StringName] = []
## Replay buttons in list order, then Back.
var buttons: Array[Button] = []
var back_button: Button
var window: MenuWindow


func _init(p_ids: Array[StringName]) -> void:
	ids = p_ids.duplicate()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	name = "CinematicGallery"
	var compact: bool = UiScreenTheme.is_compact(get_viewport_rect().size)
	window = MenuWindow.new(MenuWindow.Style.ARCHIVE, compact)
	window.title_width = MenuWindow.LONG_TITLE_WIDTH
	window.set_title("CAMPAIGN_CINEMATICS")
	var list: VBoxContainer = UiKit.vbox(UiScreenTheme.small(UiDialogTheme.COLUMN, compact))
	list.add_child(ArchiveHeading.new())
	for id: StringName in ids:
		var button: FilmButton = FilmButton.new(title_of(id))
		button.name = "Replay_%s" % id
		button.pressed.connect(UiSounds.play.bind(UiSounds.CONFIRM))
		button.pressed.connect(chosen.emit.bind(id))
		list.add_child(button)
		buttons.append(button)
	window.set_content(list)
	back_button = DialogButton.make("CAMPAIGN_BACK", close, UiSounds.BACK, UiDialogTheme.PLAIN_BUTTON, "back")
	back_button.name = "BackButton"
	back_button.custom_minimum_size.x = BACK_WIDTH
	window.actions.add_child(back_button)
	add_child(window)
	var chain: Array[Button] = buttons.duplicate()
	chain.append(back_button)
	UiKit.focus_chain(chain, true)


## Translated title of a cinematic (its id when the file is missing).
static func title_of(id: StringName) -> String:
	var path: String = CinematicSchedule.path(id)
	if not ResourceLoader.exists(path):
		return String(id)
	var def: CinematicDef = load(path) as CinematicDef
	if def == null or def.title_key == &"":
		return String(id)
	return TranslationServer.translate(def.title_key)


func close() -> void:
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(InputActions.PAUSE):
		get_viewport().set_input_as_handled()
		close()


## Ornament line with the caption of the list in its middle.
class ArchiveHeading:
	extends Control

	const HEIGHT: float = 44.0
	const GAP: float = 14.0

	var _caption: Label
	var _line: Texture2D = UiScreenTheme.picture("icon_archive_line")

	func _init() -> void:
		custom_minimum_size.y = HEIGHT
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_caption = UiKit.label("CINEMATICS_SELECT", UiDialogTheme.ARCHIVE)
		_caption.uppercase = true
		_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_caption.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(_caption)

	func _draw() -> void:
		var extent: Vector2 = _line.get_size() * UiDialogTheme.SCALE
		extent.x = minf(extent.x, (size.x - _caption.get_minimum_size().x) * 0.5 - GAP)
		if extent.x <= 0.0:
			return
		var y: float = (size.y - extent.y) * 0.5
		draw_texture_rect(_line, Rect2(0.0, y, extent.x, extent.y), false)
		draw_texture_rect(_line, Rect2(size.x - extent.x, y, -extent.x, extent.y), false)


## Row of one film: golden with its play caption while it has the focus.
class FilmButton:
	extends DialogButton

	const FILM_X: float = 57.0
	const PILL_RIGHT: float = 27.0

	var _pill: PanelContainer

	func _init(title: String) -> void:
		text = title
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		focus_mode = Control.FOCUS_ALL
		custom_minimum_size = Vector2(0, UiKit.TOUCH_TARGET)
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		left_x = FILM_X
		_pill = PanelContainer.new()
		_pill.theme_type_variation = UiDialogTheme.PILL
		_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var row: HBoxContainer = UiKit.hbox(UiWindowTheme.CARD_ITEM)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var play: Texture2D = UiScreenTheme.picture("icon_play")
		row.add_child(UiScreenTheme.image(play, play.get_size() * 0.36))
		var caption: Label = UiKit.label("CINEMATICS_PLAY", UiDialogTheme.PLAY)
		caption.uppercase = true
		row.add_child(caption)
		_pill.add_child(row)
		add_child(_pill)
		focus_entered.connect(_show_choice.bind(true))
		focus_exited.connect(_show_choice.bind(false))
		resized.connect(_place_pill)
		_pill.minimum_size_changed.connect(_place_pill)
		_show_choice(false)

	func _show_choice(chosen: bool) -> void:
		theme_type_variation = UiDialogTheme.FILM_ON if chosen else UiDialogTheme.FILM
		left_icon = UiScreenTheme.picture("icon_film_gold" if chosen else "icon_film_steel")
		_pill.visible = chosen
		queue_redraw()

	func _place_pill() -> void:
		var extent: Vector2 = _pill.get_combined_minimum_size()
		_pill.size = extent
		_pill.position = Vector2(size.x - PILL_RIGHT - extent.x, (size.y - extent.y) * 0.5)
