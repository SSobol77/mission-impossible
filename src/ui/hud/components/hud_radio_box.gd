# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI-HUD-RADIO (M3-12): radio message box with the speaker's icon and the subtitle text; queued
## messages are shown one after another, each for its duration (4 s default in mission data).
## M7-07: every line is framed by the radio squelch (key-up / un-key on the Voice bus) and plays its
## voice recording when one exists (`RadioChatterDef.voice_path`, current locale; the line then lasts at
## least as long as the recording). The accessibility setting `subtitles` hides the text box; the
## queue, timing and sounds stay the same.
## On small screens a long line with enlarged text (accessibility text scale) would reach the player's
## aircraft: `max_height` makes the text smaller until the box fits, but never below its normal size.
class_name HudRadioBox
extends PanelContainer

const ICON_SIZE: Vector2 = Vector2(40, 40)
## i18n keys of the speaker names, indexed by ShowMessageActionDef.Speaker.
const SPEAKER_KEYS: Array[StringName] = [
	&"RADIO_SPEAKER_COMMAND", &"RADIO_SPEAKER_WINGMAN", &"RADIO_SPEAKER_GROUND", &"RADIO_SPEAKER_RED"
]
## Voice wave on the glass panel (M8-21): room, bars and the level (dB) below which the bus counts as silent.
const WAVE_SIZE: Vector2 = Vector2(130, 26)
## A long line on a small phone may shrink to this share of the normal text size, rather than cover the aircraft.
const SMALLEST_SHARE: float = 0.8
const WAVE_BARS: int = 40
const WAVE_FLOOR_DB: float = -48.0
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
## Largest height of the box, viewport units (0 = no limit); set by the HUD layout.
var max_height: float = 0.0:
	set(value):
		if is_equal_approx(value, max_height):
			return
		max_height = value
		_fit_text()

## On a glass panel with a headset, the speaker in colour and the wave of the voice channel.
var glass: bool = false:
	set(value):
		glass = value
		_dress()

## Smaller text for phones.
var small: bool = false:
	set(value):
		small = value
		_dress()

var _speaker: Label
var _wave: Control
var _batch: TriangleBatch = TriangleBatch.new()
var _queue: Array[ShowMessageActionDef] = []
var _left: float = 0.0
var _icon: TextureRect
var _label: Label
var _fitted_width: float = -1.0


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
	# The speaker's name again, in its colour, exactly over the start of the line.
	_speaker = Label.new()
	_speaker.theme_type_variation = UiFlightTheme.PILOT_SPEAKER
	_label.add_child(_speaker)
	_wave = Control.new()
	_wave.custom_minimum_size = WAVE_SIZE
	_wave.size_flags_vertical = Control.SIZE_SHRINK_END
	_wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave.draw.connect(_draw_wave)
	row.add_child(_wave)
	_dress()
	resized.connect(_on_resized)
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


## Font size of the subtitle now.
func text_size() -> int:
	return _label.get_theme_font_size(&"font_size")


func _on_resized() -> void:
	if not is_equal_approx(size.x, _fitted_width):
		_fit_text()


## Picks the largest font size, from the theme's (scaled) one down to SMALLEST_SHARE of the unscaled one, with which the
## box is at most `max_height` tall.
func _fit_text() -> void:
	if _label == null:
		return
	_fitted_width = size.x
	for label: Label in [_label, _speaker]:
		label.remove_theme_font_size_override(&"font_size")
	if max_height <= 0.0 or _label.text == "":
		return
	var wanted: int = _label.get_theme_font_size(&"font_size")
	var smallest: int = mini(wanted, roundi(wanted * SMALLEST_SHARE / Accessibility.text_scale))
	var fitted: int = wanted
	while fitted > smallest and _height_with(fitted) > max_height:
		fitted -= 1
	if fitted < wanted:
		for label: Label in [_label, _speaker]:
			label.add_theme_font_size_override(&"font_size", fitted)


## Height of the box when its text is drawn at `font_size`.
func _height_with(font_size: int) -> float:
	var row: HBoxContainer = _label.get_parent() as HBoxContainer
	var frame: Vector2 = get_theme_stylebox(&"panel").get_minimum_size()
	var width: float = size.x - frame.x - ICON_SIZE.x - row.get_theme_constant(&"separation")
	if glass:
		width -= WAVE_SIZE.x + row.get_theme_constant(&"separation")
	var paragraph: TextParagraph = TextParagraph.new()
	paragraph.width = maxf(width, 1.0)
	paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var font: Font = _label.get_theme_font(&"font")
	paragraph.add_string(_label.text, font, font_size)
	# Label counts every line with the tallest fallback font.
	var lines: int = paragraph.get_line_count()
	var spacing: float = _label.get_theme_constant(&"line_spacing") * (lines - 1)
	return maxf(font.get_height(font_size) * lines + spacing, ICON_SIZE.y) + frame.y


## Voice recording of `key` in the current UI language, or null.
static func voice_stream(key: StringName) -> AudioStream:
	var locale: String = TranslationServer.get_locale().get_slice("_", 0)
	var path: String = RadioChatterDef.voice_path(locale, key)
	return load(path) as AudioStream if ResourceLoader.exists(path) else null


func _dress() -> void:
	if _label == null:
		return
	theme_type_variation = UiFlightTheme.GLASS if glass else UiTheme.HUD_PANEL
	var plain: StringName = UiFlightTheme.PHONE_RADIO if small else UiFlightTheme.TOUCH_RADIO
	_label.theme_type_variation = UiFlightTheme.PILOT_RADIO if glass else plain
	_speaker.visible = glass
	_wave.visible = glass
	if on_air != null:
		_show_icon()
	_fit_text()


func _show_icon() -> void:
	if glass:
		_icon.texture = UiFlightTheme.picture("headset")
		return
	var icon: Array = SPEAKER_ICONS[clampi(on_air.speaker, 0, SPEAKER_ICONS.size() - 1)]
	var unit: StringName = icon[0]
	var ally: bool = icon[1]
	_icon.texture = IconSet.unit_icon(unit, ally)


## Loudness of the voice channel now, 0..1.
static func voice_level() -> float:
	var bus: int = AudioServer.get_bus_index(AudioDirector.BUS_VOICE)
	if bus < 0:
		return 0.0
	return clampf(inverse_lerp(WAVE_FLOOR_DB, 0.0, AudioServer.get_bus_peak_volume_left_db(bus, 0)), 0.0, 1.0)


func _draw_wave() -> void:
	var level: float = voice_level()
	var step: float = _wave.size.x / WAVE_BARS
	_batch.clear()
	for i: int in WAVE_BARS:
		var along: float = float(i) / WAVE_BARS
		var swell: float = absf(sin(along * 17.0 + _left * 9.0) * sin(along * 41.0 - _left * 13.0))
		var height: float = maxf(2.0, (0.12 + 0.88 * level) * swell * sin(along * PI) * _wave.size.y)
		var bar: Rect2 = Rect2(i * step, (_wave.size.y - height) * 0.5, step * 0.5, height)
		_batch.add_rect(bar, Color(UiFlightTheme.WHITE, 0.75))
	_batch.submit(_wave)


func _process(delta: float) -> void:
	_left -= delta
	if glass and visible:
		_wave.queue_redraw()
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
	_speaker.text = "%s:" % tr(SPEAKER_KEYS[speaker])
	_fit_text()
	_show_icon()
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
