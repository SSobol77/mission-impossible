# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The balance probes (docs/16) change the player's aircraft: the mission must really fly the changed one. The mission
## picks the aircraft from the roster by id, so a changed definition passed as a parameter is silently ignored.
extends GdUnitTestSuite

const SCENE: String = "res://src/mission/mission_sandbox.tscn"
const M02: String = "res://content/missions/m02/mission.tres"
const FIGHTER: String = "res://content/aircraft/blue_fighter_t1.tres"


func after_test() -> void:
	SceneRouter.current_params = {}
	OS.unset_environment("PROBE_HANDICAP")
	OS.unset_environment("PROBE_UPGRADES")


func _fly() -> Aircraft:
	SceneRouter.current_params = {MissionController.PARAMS_KEY: M02, MissionController.AIRCRAFT_KEY: FIGHTER}
	var sandbox: FlightSandbox = (load(SCENE) as PackedScene).instantiate()
	sandbox.use_device_input = false
	ProbeSetup.attach(sandbox)
	add_child(sandbox)
	auto_free(sandbox)
	return sandbox.aircraft


func test_handicap_reaches_the_flown_aircraft() -> void:
	var stock: AircraftDef = load(FIGHTER) as AircraftDef
	OS.set_environment("PROBE_HANDICAP", "0.5")
	var player: Aircraft = _fly()
	assert_float(player.health.max_hp).is_equal_approx(stock.max_hp * 0.5, 0.5)
	assert_float(player.definition.power_scale).is_equal_approx(stock.power_scale * 0.5, 0.001)


func test_upgrades_reach_the_flown_aircraft() -> void:
	var stock: AircraftDef = load(FIGHTER) as AircraftDef
	OS.set_environment("PROBE_UPGRADES", "030")
	assert_float(_fly().health.max_hp).is_greater(float(stock.max_hp) * 1.2)


func test_no_variation_flies_the_stock_aircraft() -> void:
	assert_float(_fly().health.max_hp).is_equal(float((load(FIGHTER) as AircraftDef).max_hp))
