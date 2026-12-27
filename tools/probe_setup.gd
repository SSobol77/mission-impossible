# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Variation shared by the mission probes (tools/balance_qualify.py, docs/16-balance-qualification.md).
## Env: PROBE_JITTER=1 (the seed also moves the start by up to 150 m and 15 degrees; without it different seeds can give
## the same flight), PROBE_HANDICAP=0.5 (hit points and firepower of the player's aircraft times this factor),
## PROBE_UPGRADES=EAW (campaign upgrade levels of engine, armour and weapons, for example 300).
class_name ProbeSetup
extends RefCounted

const SHIFT_M: float = 150.0
const TURN_DEG: float = 15.0
const ECONOMY: String = "res://content/campaign/economy.tres"


## Call before `sandbox` enters the tree. The mission chooses the player's aircraft from the roster by its id, so a
## changed definition passed to it would be ignored: the change is applied right after that choice, before the
## aircraft is ready.
static func attach(sandbox: FlightSandbox) -> void:
	var controller: Node = sandbox.get_node(^"MissionController")
	var player: Aircraft = sandbox.get_node(^"Aircraft") as Aircraft
	controller.tree_entered.connect(
		func() -> void: player.definition = aircraft_from_env(player.definition), CONNECT_ONE_SHOT
	)


## The aircraft to fly: `def` itself, or a changed copy when the environment asks for one.
static func aircraft_from_env(def: AircraftDef) -> AircraftDef:
	var flown: AircraftDef = upgraded(def, OS.get_environment("PROBE_UPGRADES"))
	var factor: String = OS.get_environment("PROBE_HANDICAP")
	return handicapped(flown, factor.to_float()) if factor != "" else flown


static func handicapped(def: AircraftDef, factor: float) -> AircraftDef:
	assert(factor > 0.0, "PROBE_HANDICAP must be > 0")
	var weak: AircraftDef = def.duplicate() as AircraftDef
	weak.max_hp = maxi(roundi(def.max_hp * factor), 1)
	weak.power_scale = def.power_scale * factor
	weak.turret_power_scale = def.turret_power_scale * factor
	return weak


static func upgraded(def: AircraftDef, levels: String) -> AircraftDef:
	if levels == "":
		return def
	assert(levels.length() == EconomyDef.TRACKS.size(), "PROBE_UPGRADES needs one digit per upgrade track")
	var state: CampaignState = CampaignState.new()
	for i: int in EconomyDef.TRACKS.size():
		state.upgrades["%s/%s" % [def.upgrade_id(), EconomyDef.TRACKS[i]]] = levels[i].to_int()
	return (load(ECONOMY) as EconomyDef).modified(def, state)


## Moves the start of `aircraft` by an amount that depends only on `seed_value`.
static func jitter(aircraft: Aircraft, seed_value: int) -> void:
	if OS.get_environment("PROBE_JITTER") != "1":
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var shift: Vector2 = Vector2(rng.randf_range(-SHIFT_M, SHIFT_M), rng.randf_range(-SHIFT_M, SHIFT_M))
	var flight: FlightModel = aircraft.flight
	var at: Vector2 = Vector2(flight.position.x, flight.position.z) + shift
	aircraft.place(at, flight.heading + rng.randf_range(-TURN_DEG, TURN_DEG), flight.effective_band())
