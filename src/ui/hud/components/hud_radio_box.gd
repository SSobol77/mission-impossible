# SPDX-License-Identifier: GPL-2.0-only
## UI-HUD-RADIO (M3-12): radio message box with the speaker's icon and the subtitle text; queued
## messages are shown one after another, each for its duration (4 s default in mission data).
## M7-07: every line is framed by the radio squelch (key-up / un-key on the Voice bus) and plays its
## voice recording when one exists (`RadioChatterDef.voice_path`, current locale; the line then lasts at
## least as long as the recording). The accessibility setting `subtitles` hides the text box; the
## queue, timing and sounds stay the same.
class_name HudRadioBox
extends PanelContainer

const ICON_SIZE: Vector2 = Vector2(40, 40)
## i18n keys of the speaker names, indexed by ShowMessageActionDef.Speaker.
const SPEAKER_KEYS: Array[StringName] = [
	&"RADIO_SPEAKER_COMMAND", &"RADIO_SPEAKER_WINGMAN", &"RADIO_SPEAKER_GROUND", &"RADIO_SPEAKER_RED"
]
## Extra time on air after a voice recording ends.
const VOICE_TAIL_S: float = 0.3
## Speaker -> [unit icon, ally].
const SPEAKER_ICONS: Array[Array] = [[&"hq", true], [&"fighter", true], [&"tank", true], [&"fighter", false]]

## False: no squelch or voice (tests, tools).
var sounds_enabled: bool = true
## Settings source for the subtitles toggle (tests may swap it).
var settings_store: Node
## Line on air (null when idle) and whether its text is shown.
var on_air: ShowMessageActionDef
var subtitles_shown: bool = false

var _queue: Array[ShowMessageActionDef] = []
var _left: float = 0.0
var _icon: TextureRect
var _label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme_type_variation = UiTheme.HUD_PANEL
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = ICON_SIZE
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_icon)
	_label = Label.new()
	_label.theme_type_variation = UiTheme.HUD_SMALL
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_label)
	visible = false
	set_process(false)


func enqueue(message: ShowMessageActionDef) -> void:
	_queue.append(message)
	if _left <= 0.0:
		_next()


## Text shown now ("" when hidden or subtitles are off).
func current_text() -> String:
	return _label.text if visible else ""


func subtitles_enabled() -> bool:
	var store: Node = settings_store if settings_store != null else Settings
	return store.call(&"get_value", &"accessibility", &"subtitles") != false


## Voice recording of `key` in the current UI language, or null.
static func voice_stream(key: StringName) -> AudioStream:
	var locale: String = TranslationServer.get_locale().get_slice("_", 0)
	var path: String = RadioChatterDef.voice_path(locale, key)
	return load(path) as AudioStream if ResourceLoader.exists(path) else null


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		_next()


func _next() -> void:
	if on_air != null and sounds_enabled:
		SfxBank.play_flat(SfxBank.RADIO_SQUELCH_OFF)
	if _queue.is_empty():
		visible = false
		on_air = null
		subtitles_shown = false
		_left = 0.0
		set_process(false)
		return
	var message: ShowMessageActionDef = _queue.pop_front()
	on_air = message
	var speaker: int = clampi(message.speaker, 0, SPEAKER_KEYS.size() - 1)
	_label.text = "%s: %s" % [tr(SPEAKER_KEYS[speaker]), tr(message.text_key)]
	var icon: Array = SPEAKER_ICONS[speaker]
	var unit: StringName = icon[0]
	var ally: bool = icon[1]
	_icon.texture = IconSet.unit_icon(unit, ally)
	subtitles_shown = subtitles_enabled()
	visible = subtitles_shown
	_left = message.duration_s
	if sounds_enabled:
		SfxBank.play_flat(SfxBank.RADIO_SQUELCH_ON)
		var voice: AudioStream = voice_stream(message.text_key)
		if voice != null:
			AudioDirector.play_2d(voice, AudioDirector.Priority.PLAYER, AudioDirector.BUS_VOICE)
			_left = maxf(_left, voice.get_length() + VOICE_TAIL_S)
	set_process(true)
