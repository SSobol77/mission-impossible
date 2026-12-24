# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## UI theme (M3-12): the project uses the generated theme; fonts cover Polish, every character of
## every language file (Cyrillic, CJK via the Noto Sans SC subset, M7-08) and every symbol the UI
## renders (with fallbacks); every type variation in `UiTheme` exists.
extends GdUnitTestSuite

const POLISH: String = "ąćęłńóśźżĄĆĘŁŃÓŚŹŻ"
## Symbols rendered by HUD, menus, touch controls and the debug overlay.
const SYMBOLS: String = "▸✓✗★☆⚠∞·…◆✕°→▲▼—–"


func _theme() -> Theme:
	var theme: Theme = load(UiTheme.PATH)
	return theme


## True when `font` or one of its fallbacks (recursively) has the character.
static func covers(font: Font, code: int) -> bool:
	if font == null:
		return false
	var variation: FontVariation = font as FontVariation
	var base: Font = variation.base_font if variation != null else font
	if base != null and base.has_char(code):
		return true
	for fallback: Font in font.fallbacks:
		if covers(fallback, code):
			return true
	return false


static func missing(font: Font, text: String) -> String:
	var out: String = ""
	for i: int in text.length():
		if not covers(font, text.unicode_at(i)):
			out += text[i]
	return out


func _translated_chars() -> String:
	var chars: Dictionary[String, bool] = {}
	for tag: String in Localization.locales():
		var strings: Dictionary = Localization.strings_of(tag)
		for key: Variant in strings:
			var text: String = str(strings[key])
			for i: int in text.length():
				chars[text[i]] = true
	var out: String = ""
	for c: String in chars:
		if c.unicode_at(0) > 32:
			out += c
	return out


func test_project_uses_the_main_theme() -> void:
	assert_str(str(ProjectSettings.get_setting("gui/theme/custom"))).is_equal(UiTheme.PATH)
	var theme: Theme = _theme()
	assert_object(theme).is_not_null()
	assert_int(theme.default_font_size).is_equal(UiTheme.BODY_SIZE)


func test_every_variation_exists_with_its_base_type() -> void:
	var theme: Theme = _theme()
	for variation: StringName in UiTheme.LABELS:
		assert_str(String(theme.get_type_variation_base(variation))).is_equal("Label")
		assert_bool(theme.has_font(&"font", variation)).is_true()
	var bases: Dictionary[StringName, StringName] = {
		UiTheme.STEPPER: &"Button",
		UiTheme.HUD_PANEL: &"PanelContainer",
		UiTheme.MENU_BOX: &"VBoxContainer",
		UiTheme.WIDE_ROW: &"HBoxContainer",
		UiTheme.SCREEN_MARGIN: &"MarginContainer",
		UiTheme.MENU_COLUMN: &"VBoxContainer",
		UiTheme.MENU_COLUMN_TIGHT: &"VBoxContainer",
		UiTheme.MENU_COLUMN_SMALL: &"VBoxContainer",
		UiTheme.MENU_ROW: &"HBoxContainer",
		UiTheme.MENU_GLOBE: &"Button",
		UiTheme.MENU_CHOICE: &"Button",
	}
	for variation: StringName in bases:
		assert_str(String(theme.get_type_variation_base(variation))).is_equal(String(bases[variation]))


func test_fonts_cover_polish_symbols_and_all_translations() -> void:
	var theme: Theme = _theme()
	var text: String = POLISH + SYMBOLS + _translated_chars()
	assert_str(missing(theme.default_font, text)).is_empty()
	for variation: StringName in UiTheme.LABELS:
		assert_str(missing(theme.get_font(&"font", variation), POLISH + SYMBOLS)).is_empty()
	assert_str(missing(theme.get_font(&"font", &"Button"), POLISH + SYMBOLS)).is_empty()


func test_buttons_meet_the_touch_target_and_show_focus() -> void:
	var theme: Theme = _theme()
	var normal: StyleBox = theme.get_stylebox(&"normal", &"Button")
	var font: Font = theme.get_font(&"font", &"Button")
	var height: float = normal.get_minimum_size().y + font.get_height(theme.get_font_size(&"font_size", &"Button"))
	# 48 dp at the 1080p base: >= 48 viewport units (menu buttons also set a larger minimum size).
	assert_float(height).is_greater_equal(48.0)
	var focus: StyleBoxFlat = theme.get_stylebox(&"focus", &"Button")
	assert_bool(focus.draw_center).is_false()
	assert_int(focus.border_width_left).is_greater_equal(2)
	assert_float(UiKit.MIN_BUTTON.y).is_greater_equal(48.0)
	assert_float(UiKit.MIN_STEPPER.y).is_greater_equal(48.0)


func test_build_matches_the_saved_theme() -> void:
	var saved: Theme = _theme()
	var built: Theme = UiTheme.build()
	for type: StringName in [&"Label", &"Button", &"PanelContainer", UiTheme.HUD, UiTheme.HUD_PROMPT]:
		assert_array(Array(built.get_color_list(type))).contains_exactly_in_any_order(Array(saved.get_color_list(type)))
		for color: String in built.get_color_list(type):
			assert_that(built.get_color(color, type)).is_equal(saved.get_color(color, type))
