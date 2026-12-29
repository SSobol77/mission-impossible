# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Graphics quality service (autoload `Quality`, M6-03, docs/07-performance-budgets.md §6).
##
## Resolves the active tier from `graphics/quality_tier`: an explicit low/medium/high wins; `auto`
## uses `graphics/detected_tier`, which QualityDetector fills on the first run and Settings
## persists. The Compatibility renderer caps every tier at MEDIUM. The active profile is applied to
## the root viewport (render scale, MSAA), to every DirectionalLight3D that enters the tree
## (shadows, cascades), to the shadow atlas and to `Engine.max_fps` (min of the profile cap and
## `graphics/frame_cap`).
##
## The runtime tier controller (M6-04) lowers the tier during a mission through `step_down()`;
## that temporary tier is never written to settings and `reset_runtime()` clears it.
extends Node

signal tier_changed(tier: QualityProfile.Tier)

const TABLE_PATH: String = "res://content/platform/quality_tiers.tres"
## Lighter values of the same tiers in the slim version (M8-82).
const SLIM_TABLE_PATH: String = "res://content/platform/quality_slim.tres"
const SETTING_NAMES: Array[StringName] = [&"low", &"medium", &"high"]
## Frame cap of the battery saver (`graphics/battery_saver`, M6-07).
const BATTERY_SAVER_FPS: int = 30

var table: QualityTable
## Last detection result (null until detection ran in this process).
var device_info: QualityDetector.DeviceInfo
var _tier: QualityProfile.Tier = QualityProfile.Tier.MEDIUM
## Lower bound applied by the runtime controller; -1 = none.
var _runtime_cap: int = -1
var _rendering_method: String = ""
## Tier pinned by `set_session_tier`; -1 = none.
var _session_tier: int = -1


func _ready() -> void:
	var path: String = SLIM_TABLE_PATH if SlimBuild.is_active() else TABLE_PATH
	table = load(path) as QualityTable
	assert(table != null and table.validate().is_empty(), "Quality: invalid %s" % path)
	if SlimBuild.is_active():
		SlimBuild.lighten_shaders()
	_rendering_method = RenderingServer.get_current_rendering_method()
	ensure_detected()
	_tier = _resolved_tier()
	Settings.settings_changed.connect(_on_settings_changed)
	get_tree().node_added.connect(_on_node_added)
	apply()


## The tier for a `graphics/quality_tier` value, the persisted detection result and the renderer.
static func resolve_tier(setting: StringName, detected: StringName, rendering_method: String) -> QualityProfile.Tier:
	var choice: StringName = setting if setting in SETTING_NAMES else detected
	var tier: QualityProfile.Tier = QualityProfile.Tier.MEDIUM
	if choice in SETTING_NAMES:
		tier = SETTING_NAMES.find(choice) as QualityProfile.Tier
	if rendering_method == QualityDetector.COMPATIBILITY_METHOD:
		tier = mini(tier, QualityProfile.Tier.MEDIUM) as QualityProfile.Tier
	return tier


## Frames per second for `Engine.max_fps`: the user's cap (0 = uncapped) bounded by the profile and,
## with the battery saver on, by BATTERY_SAVER_FPS.
static func effective_frame_cap(user_cap: int, profile_cap: int, battery_saver: bool = false) -> int:
	var cap: int = profile_cap if user_cap <= 0 else mini(user_cap, profile_cap)
	return mini(cap, BATTERY_SAVER_FPS) if battery_saver else cap


static func setting_name(tier: QualityProfile.Tier) -> StringName:
	return SETTING_NAMES[tier]


## Runs detection unless a result for this GPU adapter is already persisted (so a run under a
## software rasteriser, e.g. a probe under xvfb, cannot pin a desktop to its result). Headless runs
## (tests, probes, CI) have no GPU to judge and keep MEDIUM without writing settings.
func ensure_detected() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var adapter: String = RenderingServer.get_video_adapter_name()
	var stored_adapter: String = str(Settings.get_value(&"graphics", &"detected_adapter"))
	if _setting(&"detected_tier") in SETTING_NAMES and stored_adapter == adapter:
		return
	device_info = QualityDetector.probe()
	var detected: QualityProfile.Tier = QualityDetector.classify(device_info, table)
	print("Quality: detected %s (%s)" % [QualityProfile.Tier.keys()[detected], device_info.describe()])
	Settings.set_value(&"graphics", &"detected_adapter", adapter)
	Settings.set_value(&"graphics", &"detected_tier", setting_name(detected))


## Pins the tier for this process without touching settings (tools and probes that must measure a
## fixed tier). -1 removes the pin.
func set_session_tier(tier: int) -> void:
	_session_tier = tier
	_tier = _resolved_tier()
	apply()


## Active tier, including a runtime step-down.
func current_tier() -> QualityProfile.Tier:
	if _runtime_cap >= 0:
		return mini(_tier, _runtime_cap) as QualityProfile.Tier
	return _tier


func current_profile() -> QualityProfile:
	return table.profile(current_tier())


## Lowers the active tier by one for the rest of the mission. Returns false at LOW.
func step_down() -> bool:
	var tier: QualityProfile.Tier = current_tier()
	if tier == QualityProfile.Tier.LOW:
		return false
	_runtime_cap = tier - 1
	apply()
	return true


## Drops the runtime step-down (mission end).
func reset_runtime() -> void:
	if _runtime_cap < 0:
		return
	_runtime_cap = -1
	apply()


## Applies the active profile to the root viewport, all directional lights and the frame cap.
func apply() -> void:
	var profile: QualityProfile = current_profile()
	apply_to_viewport(get_viewport(), profile)
	RenderingServer.directional_shadow_atlas_set_size(profile.shadow_atlas_size, true)
	for light: Node in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		apply_to_light(light as DirectionalLight3D, profile)
	RenderingServer.global_shader_parameter_set(&"ground_quality", float(current_tier()))
	apply_frame_cap()
	tier_changed.emit(current_tier())


func apply_frame_cap() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var user_cap: int = Settings.get_value(&"graphics", &"frame_cap")
	var saver: bool = Settings.get_value(&"graphics", &"battery_saver")
	Engine.max_fps = effective_frame_cap(user_cap, current_profile().max_fps, saver)


static func apply_to_viewport(viewport: Viewport, profile: QualityProfile) -> void:
	viewport.scaling_3d_scale = profile.render_scale
	viewport.mesh_lod_threshold = SlimBuild.MESH_LOD_PIXELS if SlimBuild.is_active() else 1.0
	viewport.msaa_3d = profile.msaa as Viewport.MSAA
	viewport.anisotropic_filtering_level = profile.anisotropy as Viewport.AnisotropicFiltering


static func apply_to_light(light: DirectionalLight3D, profile: QualityProfile) -> void:
	light.shadow_enabled = profile.shadows
	light.directional_shadow_mode = (
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		if profile.shadow_cascades >= 2
		else DirectionalLight3D.SHADOW_ORTHOGONAL
	)


func _resolved_tier() -> QualityProfile.Tier:
	if _session_tier >= 0:
		return clampi(_session_tier, QualityProfile.Tier.LOW, QualityProfile.Tier.HIGH) as QualityProfile.Tier
	# Headless runs (tests, simulations) ignore a detection result stored by a windowed run, so
	# `auto` is MEDIUM there on every machine.
	var detected: StringName = &"" if DisplayServer.get_name() == "headless" else _setting(&"detected_tier")
	# The slim version always starts at its lowest tier; the player can raise it in the settings.
	if SlimBuild.is_active():
		detected = SETTING_NAMES[QualityProfile.Tier.LOW]
	return resolve_tier(_setting(&"quality_tier"), detected, _rendering_method)


func _setting(key: StringName) -> StringName:
	var value: Variant = Settings.get_value(&"graphics", key)
	return StringName(str(value))


func _on_settings_changed(section: StringName, key: StringName, _value: Variant) -> void:
	if section != &"graphics":
		return
	if key == &"quality_tier" or key == &"detected_tier":
		_tier = _resolved_tier()
		apply()
	elif key == &"frame_cap" or key == &"battery_saver":
		apply_frame_cap()


func _on_node_added(node: Node) -> void:
	if node is DirectionalLight3D:
		apply_to_light(node as DirectionalLight3D, current_profile())
