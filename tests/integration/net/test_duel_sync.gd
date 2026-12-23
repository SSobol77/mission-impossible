# SPDX-License-Identifier: GPL-2.0-only
## Host-authoritative duel over the loopback transport (M9-04, docs/12-multiplayer.md §3, §7):
## two complete arenas in one process, both pilots are AI, network conditions are simulated.
extends GdUnitTestSuite

const AIRCRAFT_SCENE: PackedScene = preload("res://src/flight/aircraft.tscn")
const BANDS: AltitudeBandsDef = preload("res://content/flight/altitude_bands.tres")
const BLUE_DEF: AircraftDef = preload("res://content/aircraft/blue_fighter_t1.tres")
const RED_DEF: AircraftDef = preload("res://content/aircraft/red_fighter_t1.tres")
const PILOT: AiProfileDef = preload("res://content/ai/fighter_pilot.tres")
const DELTA: float = 1.0 / 60.0
const MATCH_TICKS: int = 7200
const SETTLE_TICKS: int = 60


## One side of the duel with its own aircraft and pools.
class World:
	extends RefCounted
	var root: Node3D = Node3D.new()
	var arena: DuelArena = DuelArena.new()
	var projectiles: ProjectilePool = ProjectilePool.new()
	var missiles: MissilePool = MissilePool.new()

	func step() -> void:
		arena.blue._physics_process(DELTA)
		arena.red._physics_process(DELTA)
		projectiles.step(DELTA)
		missiles.step(DELTA)


## State of the host after a snapshot tick, to compare the guest with it.
class Truth:
	extends RefCounted
	var hp: Vector2 = Vector2.ZERO
	var lives: Vector2i = Vector2i.ZERO


func _world() -> World:
	var world: World = World.new()
	add_child(world.root)
	auto_free(world.root)
	world.root.add_child(world.projectiles)
	world.root.add_child(world.missiles)
	world.arena.blue_spawn = Vector2(-60.0, 350.0)
	world.arena.red_spawn = Vector2(60.0, -350.0)
	var bounds: MissionBoundsDef = MissionBoundsDef.new()
	world.arena.blue = _aircraft(world, BLUE_DEF, bounds)
	world.arena.red = _aircraft(world, RED_DEF, bounds)
	world.arena.reset()
	for node: Node in [world.projectiles, world.missiles, world.arena.blue, world.arena.red]:
		node.set_physics_process(false)
		node.set_process(false)
	return world


func _aircraft(world: World, definition: AircraftDef, bounds: MissionBoundsDef) -> Aircraft:
	var aircraft: Aircraft = AIRCRAFT_SCENE.instantiate()
	aircraft.definition = definition
	aircraft.band_heights = BANDS
	aircraft.mission_bounds = bounds
	world.root.add_child(aircraft)
	aircraft.projectile_pool = world.projectiles
	aircraft.missile_pool = world.missiles
	world.projectiles.register_target(aircraft.combat_target)
	return aircraft


func _pilot(aircraft: Aircraft, seed_value: int) -> AiInputSource:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var pilot: AiInputSource = AiInputSource.new(aircraft, PILOT, rng)
	pilot.set_patrol_area(Vector2.ZERO)
	return pilot


## Plays MATCH_TICKS and returns the measurements; `delay` is the one-way delay in ticks.
func _play(delay: int, loss: float) -> Dictionary[String, Variant]:
	Rng.seed_mission(77)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5 + delay
	var pair: Array[LoopbackTransport] = LoopbackTransport.create_pair(rng)
	for transport: LoopbackTransport in pair:
		transport.set_conditions(delay, 1 if delay > 0 else 0, loss, 0.01)
	var hello: NetMessage.Hello = NetMessage.Hello.new()
	var host_session: NetSession = NetSession.new(pair[0], true, hello)
	var guest_session: NetSession = NetSession.new(pair[1], false, hello)
	host_session.accepted.connect(host_session.set_ready)
	guest_session.accepted.connect(guest_session.set_ready)
	var host_world: World = _world()
	var guest_world: World = _world()
	host_world.arena.blue.input_source = _pilot(host_world.arena.blue, 11)
	var host: DuelHost = DuelHost.new(host_session, host_world.arena)
	var guest: DuelGuest = DuelGuest.new(guest_session, guest_world.arena, _pilot(guest_world.arena.red, 12))
	var truth: Dictionary[int, Truth] = {}
	var mismatches: int = 0
	var replay_usec: int = 0
	var checked: int = 0
	var iterations: int = 0
	while host.tick < MATCH_TICKS and iterations < MATCH_TICKS + 600:
		iterations += 1
		if host.before_tick():
			host_world.step()
			host.after_tick()
			var now: Truth = Truth.new()
			now.hp = Vector2(host_world.arena.blue.health.hp, host_world.arena.red.health.hp)
			now.lives = Vector2i(host.blue_life, host.red_life)
			truth[host.tick] = now
		var before: int = guest.last_host_tick
		var started: int = Time.get_ticks_usec()
		var moving: bool = guest.before_tick()
		replay_usec += Time.get_ticks_usec() - started
		if guest.last_host_tick != before:
			checked += 1
			mismatches += 0 if _matches(guest, truth[guest.last_host_tick]) else 1
		if moving:
			guest_world.step()
			guest.after_tick()
	for i: int in SETTLE_TICKS:
		host_session.poll()
		host.send_snapshot()
		guest_session.poll()
	var same_end: bool = _matches(guest, truth[host.tick]) and guest.last_host_tick == host.tick
	return {
		"ticks": host.tick,
		"checked": checked,
		"mismatches": mismatches,
		"same_end": same_end,
		"host_score": Vector2i(host.blue_score, host.red_score),
		"guest_score": Vector2i(guest.blue_score, guest.red_score),
		"kills": host.blue_score + host.red_score,
		"largest_own_correction": guest.own.largest_correction,
		"largest_remote_correction": guest.remote.largest_correction,
		"own_corrections": guest.own.corrections,
		"missed": host.guest_input.missed_ticks,
		"skipped": host.guest_input.skipped_ticks,
		"guest_usec_per_tick": replay_usec / float(iterations),
		"bytes_per_second": Vector2i(pair[0].sent_bytes / 120, pair[1].sent_bytes / 120),
	}


func _matches(guest: DuelGuest, truth: Truth) -> bool:
	var hp: Vector2 = Vector2(guest.arena.blue.health.hp, guest.arena.red.health.hp)
	var lives: Vector2i = Vector2i(guest.blue_life, guest.red_life)
	return hp.is_equal_approx(truth.hp) and lives == truth.lives


func test_score_hp_and_lives_match_without_delay() -> void:
	_check(0, 0.0)
	_check(0, 0.05)


## 3 ticks one way = 100 ms round trip, more than the required 80 ms.
func test_score_hp_and_lives_match_at_80_ms() -> void:
	_check(3, 0.0)
	_check(3, 0.05)


## 5 ticks one way = 167 ms round trip, more than the required 150 ms.
func test_score_hp_and_lives_match_at_150_ms() -> void:
	_check(5, 0.0)
	_check(5, 0.05)


func _check(delay: int, loss: float) -> void:
	var result: Dictionary[String, Variant] = _play(delay, loss)
	print("duel delay=%d loss=%.2f %s" % [delay, loss, result])
	assert_int(result["ticks"]).is_equal(MATCH_TICKS)
	assert_int(result["kills"]).is_greater(0)
	assert_int(result["mismatches"]).is_equal(0)
	assert_int(result["checked"]).is_greater(MATCH_TICKS / DuelHost.SNAPSHOT_INTERVAL / 2)
	assert_bool(result["same_end"]).is_true()
	assert_vector(result["guest_score"]).is_equal(result["host_score"])
	var sent: Vector2i = result["bytes_per_second"]
	assert_int(maxi(sent.x, sent.y)).is_less_equal(5000)
	# The own aircraft never snaps, not even at the longest delay.
	assert_float(result["largest_own_correction"]).is_less(AircraftPredictor.OWN_SNAP_DISTANCE)


func test_guest_shows_missiles_and_flares_only_when_the_host_reports_them() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var pair: Array[LoopbackTransport] = LoopbackTransport.create_pair(rng)
	var hello: NetMessage.Hello = NetMessage.Hello.new()
	var host_session: NetSession = NetSession.new(pair[0], true, hello)
	var guest_session: NetSession = NetSession.new(pair[1], false, hello)
	host_session.accepted.connect(host_session.set_ready)
	guest_session.accepted.connect(guest_session.set_ready)
	var host_world: World = _world()
	var guest_world: World = _world()
	var host: DuelHost = DuelHost.new(host_session, host_world.arena)
	var press: ControlIntent = ControlIntent.new()
	press.special = true
	press.fire_secondary = true
	var guest: DuelGuest = DuelGuest.new(guest_session, guest_world.arena, ReplayInputSource.new([press]))
	var charges: int = guest_world.arena.red.flare_charges
	var released: Array[int] = []
	guest_world.arena.red.flares_released.connect(func(left: int, _decoyed: int) -> void: released.append(left))
	for i: int in 40:
		if host.before_tick():
			host_world.step()
			host.after_tick()
		if guest.before_tick():
			guest_world.step()
			guest.after_tick()
	assert_int(released.size()).is_equal(1)
	assert_int(guest_world.arena.red.flare_charges).is_equal(charges - 1)
	assert_int(guest_world.missiles.active_count()).is_equal(0)
	var target: CombatTarget = host_world.arena.red.combat_target
	host_world.arena.blue.show_missile_launch(target)
	guest.session.poll()
	assert_int(guest_world.missiles.active_count()).is_equal(1)
	assert_int(guest_world.arena.red.combat_target.incoming_missiles).is_equal(1)
