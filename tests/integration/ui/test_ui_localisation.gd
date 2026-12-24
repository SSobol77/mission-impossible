# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M8-09: screens that used to show hardcoded English follow the active language (Polish here).
extends GdUnitTestSuite

const TEMPLATE: String = "res://content/missions/_template/mission.tres"

var _locale: String


func before_test() -> void:
	_locale = TranslationServer.get_locale()
	TranslationServer.set_locale("pl")


func after_test() -> void:
	TranslationServer.set_locale(_locale)


func _result(succeeded: bool) -> MissionResult:
	var r: MissionResult = MissionResult.new()
	r.outcome = MissionResult.Outcome.SUCCESS if succeeded else MissionResult.Outcome.FAILURE
	r.reason = MissionResult.Reason.PRIMARY_COMPLETED if succeeded else MissionResult.Reason.OUT_OF_LIVES
	r.stars = 3 if succeeded else 0
	r.kills = 7
	r.time_s = 125.0
	r.credits = 340
	if succeeded:
		r.star_reasons = PackedStringArray(
			["primary objective completed", "all secondary objectives completed", "bonus objective completed"]
		)
	return r


func test_results_lines_are_polish() -> void:
	var lines: PackedStringArray = ResultsScreen.result_lines(_result(true))
	assert_str(lines[0]).is_equal("MISJA WYKONANA")
	assert_str(lines[1]).is_equal("Główny cel wykonany")
	assert_str(lines[3]).is_equal("★ Główny cel wykonany")
	assert_str(lines[4]).is_equal("★ Wszystkie cele dodatkowe wykonane")
	assert_str(lines[5]).is_equal("★ Cel bonusowy wykonany")
	assert_str(lines[6]).is_equal("Zestrzelenia 7")
	assert_str(lines[7]).is_equal("Czas 02:05")
	assert_str(lines[8]).is_equal("Kredyty +340")
	var loss: PackedStringArray = ResultsScreen.result_lines(_result(false))
	assert_str(loss[0]).is_equal("MISJA NIEUDANA")
	assert_str(loss[1]).is_equal("Utracono wszystkie samoloty")


func test_unknown_star_reason_falls_back_to_capitalised_text() -> void:
	assert_str(ResultsScreen.star_reason_text("custom reason")).is_equal("Custom Reason")


func test_briefing_role_line_is_polish() -> void:
	var def: MissionDef = load(TEMPLATE)
	assert_str(BriefingScreen.aircraft_line(def)).starts_with("Zalecana rola: ")
	assert_str(tr(BriefingScreen.role_key(AircraftDef.Role.BOMBER))).is_equal("Bombowiec")


func test_hangar_weapons_and_performance_are_polish() -> void:
	var def: AircraftDef = load("res://content/aircraft/blue_fighter_t1.tres")
	assert_str(HangarScreen.weapons_line(def)).contains("Flary ×")
	assert_str(HangarScreen.performance_text(def)).contains("moc 100%")


func test_every_role_and_difficulty_has_a_key() -> void:
	for role: String in AircraftDef.Role.keys():
		assert_str(tr("ROLE_" + role)).is_not_equal("ROLE_" + role)
	for level: String in Difficulty.Level.keys():
		assert_str(tr("DIFFICULTY_" + level)).is_not_equal("DIFFICULTY_" + level)


func test_briefing_map_numbers_objectives_instead_of_marker_ids() -> void:
	var preview: MapPreview = MapPreview.new()
	auto_free(preview)
	var mission: MissionDef = load(TEMPLATE)
	preview.set_mission(mission)
	assert_bool(preview.highlighted.is_empty()).is_false()
	for i: int in preview.highlighted.size():
		assert_str(preview.label_of(preview.highlighted[i])).is_equal(str(i + 1))
	assert_str(preview.label_of(&"spawn_blue_player")).is_equal("")
