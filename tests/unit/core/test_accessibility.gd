# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Accessibility (M7-09): colour-blind palette by role, theme text scale without compounding, and
## Settings pushes `accessibility/*` changes at once.
extends GdUnitTestSuite

const SettingsScript := preload("res://src/core/settings.gd")
const TEST_PATH: String = "user://test_accessibility.cfg"

var _colorblind: bool
var _scale: float


func before_test() -> void:
	_colorblind = Accessibility.colorblind
	_scale = Accessibility.text_scale


func after_test() -> void:
	Accessibility.colorblind = _colorblind
	Accessibility.set_text_scale(_scale)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))


func test_pick_keeps_normal_colours_until_enabled() -> void:
	var red: Color = Color(1.0, 0.3, 0.2, 0.5)
	Accessibility.colorblind = false
	assert_object(Accessibility.pick(red, Accessibility.Role.RED)).is_equal(red)
	assert_bool(Accessibility.shapes_enabled()).is_false()
	Accessibility.colorblind = true
	var orange: Color = Accessibility.pick(red, Accessibility.Role.RED)
	assert_float(orange.r).is_equal_approx(0.835, 0.001)
	assert_float(orange.a).is_equal_approx(0.5, 0.001)
	assert_bool(Accessibility.shapes_enabled()).is_true()


func test_every_team_view_follows_the_palette() -> void:
	Accessibility.colorblind = true
	var orange: Color = Accessibility.COLORBLIND[Accessibility.Role.RED]
	var blue: Color = Accessibility.COLORBLIND[Accessibility.Role.BLUE]
	assert_object(HudContacts.color(HudContacts.Kind.ENEMY)).is_equal(orange)
	assert_object(HudContacts.color(HudContacts.Kind.ALLY)).is_equal(blue)
	assert_object(MapMarkers.team_color(Team.Faction.RED)).is_equal(orange)
	assert_object(MapMarkers.team_color(Team.Faction.BLUE)).is_equal(blue)
	Accessibility.colorblind = false
	assert_object(HudContacts.color(HudContacts.Kind.ENEMY)).is_equal(HudContacts.COLORS[HudContacts.Kind.ENEMY])


func test_text_scale_multiplies_theme_fonts_without_compounding() -> void:
	var theme: Theme = Theme.new()
	theme.default_font_size = 20
	theme.set_font_size(&"font_size", &"Label", 30)
	Accessibility.scale_theme_fonts(theme, 1.5)
	assert_int(theme.default_font_size).is_equal(30)
	assert_int(theme.get_font_size(&"font_size", &"Label")).is_equal(45)
	Accessibility.scale_theme_fonts(theme, 1.25)
	assert_int(theme.get_font_size(&"font_size", &"Label")).is_equal(38)
	Accessibility.scale_theme_fonts(theme, 1.0)
	assert_int(theme.default_font_size).is_equal(20)
	assert_int(theme.get_font_size(&"font_size", &"Label")).is_equal(30)


func test_headings_and_map_nodes_keep_their_size() -> void:
	var theme: Theme = Theme.new()
	theme.set_font_size(&"font_size", &"TitleLabel", 72)
	theme.set_font_size(&"font_size", &"HeadingLabel", 40)
	theme.set_font_size(&"font_size", &"MapNodeButton", 24)
	Accessibility.scale_theme_fonts(theme, 1.5)
	assert_int(theme.get_font_size(&"font_size", &"TitleLabel")).is_equal(72)
	assert_int(theme.get_font_size(&"font_size", &"HeadingLabel")).is_equal(Accessibility.SCALE_CAP_SIZE)
	assert_int(theme.get_font_size(&"font_size", &"MapNodeButton")).is_equal(24)
	assert_str(String(UiTheme.MAP_NODE)).is_equal(String(Accessibility.FIXED_SIZE_TYPES[0]))


func test_text_scale_is_clamped() -> void:
	var theme: Theme = Theme.new()
	theme.default_font_size = 20
	Accessibility.set_text_scale(4.0, theme)
	assert_float(Accessibility.text_scale).is_equal(Accessibility.TEXT_SCALE_MAX)
	assert_int(theme.default_font_size).is_equal(30)


func test_settings_apply_changes_immediately() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	var store: Node = auto_free(SettingsScript.new())
	store.set("settings_path", TEST_PATH)
	store.call("load_settings")
	store.call("set_value", &"accessibility", &"colorblind_mode", true)
	assert_bool(Accessibility.colorblind).is_true()
	store.call("set_value", &"accessibility", &"text_scale", 1.25)
	assert_float(Accessibility.text_scale).is_equal_approx(1.25, 0.001)
	var project: Theme = ThemeDB.get_project_theme()
	var base: int = project.get_meta(Accessibility.BASE_DEFAULT_META)
	assert_int(project.default_font_size).is_equal(roundi(base * 1.25))
	store.call("set_value", &"accessibility", &"colorblind_mode", false)
	assert_bool(Accessibility.colorblind).is_false()


func test_radar_enemy_triangle_shape() -> void:
	var tri: PackedVector2Array = RadarView.enemy_triangle(Vector2(10, 10), 5.0)
	assert_int(tri.size()).is_equal(3)
	assert_float(tri[0].y).is_less(10.0)
