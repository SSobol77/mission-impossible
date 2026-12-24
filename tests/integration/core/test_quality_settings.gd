# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## M6-03: the detection result and the user override are persisted settings.
extends GdUnitTestSuite

const SettingsScript := preload("res://src/core/settings.gd")
const PATH: String = "user://test_quality_settings.cfg"


func after_test() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _store() -> Node:
	var store: Node = auto_free(SettingsScript.new())
	store.set("settings_path", PATH)
	store.call("load_settings")
	return store


func test_detected_tier_and_override_survive_a_restart() -> void:
	var store: Node = _store()
	assert_str(str(store.call("get_value", &"graphics", &"detected_tier"))).is_empty()
	assert_int(store.call("set_value", &"graphics", &"detected_tier", &"low")).is_equal(OK)
	assert_int(store.call("set_value", &"graphics", &"detected_adapter", "Mali-G52 MC2")).is_equal(OK)
	assert_int(store.call("set_value", &"graphics", &"quality_tier", &"high")).is_equal(OK)
	var restarted: Node = _store()
	var detected: StringName = restarted.call("get_value", &"graphics", &"detected_tier")
	var adapter: String = restarted.call("get_value", &"graphics", &"detected_adapter")
	var tier: StringName = restarted.call("get_value", &"graphics", &"quality_tier")
	assert_str(String(detected)).is_equal("low")
	assert_str(adapter).is_equal("Mali-G52 MC2")
	assert_str(String(tier)).is_equal("high")
	var resolved: QualityProfile.Tier = preload("res://src/core/quality.gd").resolve_tier(tier, detected, "mobile")
	assert_int(resolved).is_equal(QualityProfile.Tier.HIGH)
