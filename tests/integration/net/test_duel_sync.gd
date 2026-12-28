# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Host-authoritative duel over the loopback transport (M9-04, docs/12-multiplayer.md §3, §7):
## two complete worlds in one process, both pilots are AI, network conditions are simulated.
extends GdUnitTestSuite

const DUEL: DuelDef = preload("res://content/multiplayer/duel.tres")
const PILOT: AiProfileDef = preload("res://content/ai/fighter_pilot.tres")
const DELTA: float = 1.0 / 60.0
const MATCH_TICKS: int = 7200
const SETTLE_TICKS: int = 60


## State of the host after a snapshot tick, to compare the guest with it.
class Truth:
	extends RefCounted
	var hp: Vector2 = Vector2.ZERO
	var lives: Vector2i = Vector2i.ZERO


## The real rules, but without limits that would end the match early, and with closer spawns.
func _endless() -> DuelDef:
	var def: DuelDef = DUEL.duplicate()
	def.score_limit = 99
	def.time_limit = 1800.0
	def.blue_spawn = Vector2(-60.0, 350.0)
	def.red_spawn = Vector2(60.0, -350.0)
	return def


func _world() -> DuelWorld:
	var world: DuelWorld = DuelWorld.new(_endless(), Team.Faction.BLUE)
	add_child(world)
	auto_free(world)
	world.process_mode = Node.PROCESS_MODE_DISABLED
	return world


func _step(world: DuelWorld) -> void:
	world.blue._physics_process(DELTA)
	world.red._physics_process(DELTA)
	world.projectiles.step(DELTA)
	world.missiles.step(DELTA)


## Pilots who leave a turning fight without an end and fight on when damaged, or nobody scores in two minutes.
func _pilot(aircraft: Aircraft, seed_value: int) -> AiInputSource:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var profile: AiProfileDef = PILOT.duplicate() as AiProfileDef
	profile.break_off_hp_ratio = 0.0
	var pilot: InterceptInputSource = InterceptInputSource.new(aircraft, profile, rng)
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
	var host_world: DuelWorld = _world()
	var guest_world: DuelWorld = _world()
	host_world.blue.input_source = _pilot(host_world.blue, 11)
	var host: DuelHost = DuelHost.new(host_session, host_world)
	var guest: DuelGuest = DuelGuest.new(guest_session, guest_world, _pilot(guest_world.red, 12))
	var truth: Dictionary[int, Truth] = {}
	var mismatches: int = 0
	var replay_usec: int = 0
	var checked: int = 0
	var iterations: int = 0
	while host.tick < MATCH_TICKS and iterations < MATCH_TICKS + 600:
		iterations += 1
		host_session.poll()
		if host.before_tick():
			_step(host_world)
			host.after_tick()
			var now: Truth = Truth.new()
			now.hp = Vector2(host_world.blue.health.hp, host_world.red.health.hp)
			now.lives = Vector2i(host.blue_life, host.red_life)
			truth[host.tick] = now
		var before: int = guest.last_host_tick
		var started: int = Time.get_ticks_usec()
		guest_session.poll()
		var moving: bool = guest.before_tick()
		replay_usec += Time.get_ticks_usec() - started
		if guest.last_host_tick != before:
			checked += 1
			mismatches += 0 if _matches(guest, truth[guest.last_host_tick]) else 1
		if moving:
			_step(guest_world)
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
	var hp: Vector2 = Vector2(guest.world.blue.health.hp, guest.world.red.health.hp)
	var lives: Vector2i = Vector2i(guest.life_of(Team.Faction.BLUE), guest.life_of(Team.Faction.RED))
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
	var host_world: DuelWorld = _world()
	var guest_world: DuelWorld = _world()
	var host: DuelHost = DuelHost.new(host_session, host_world)
	var press: ControlIntent = ControlIntent.new()
	press.special = true
	press.fire_secondary = true
	var guest: DuelGuest = DuelGuest.new(guest_session, guest_world, ReplayInputSource.new([press]))
	var charges: int = guest_world.red.flare_charges
	var released: Array[int] = []
	guest_world.red.flares_released.connect(func(left: int, _decoyed: int) -> void: released.append(left))
	for i: int in 40:
		host_session.poll()
		guest_session.poll()
		if host.before_tick():
			_step(host_world)
			host.after_tick()
		if guest.before_tick():
			_step(guest_world)
			guest.after_tick()
	assert_int(released.size()).is_equal(1)
	assert_int(guest_world.red.flare_charges).is_equal(charges - 1)
	assert_int(guest_world.missiles.active_count()).is_equal(0)
	var target: CombatTarget = host_world.red.combat_target
	host_world.blue.show_missile_launch(target)
	guest.session.poll()
	assert_int(guest_world.missiles.active_count()).is_equal(1)
	assert_int(guest_world.red.combat_target.incoming_missiles).is_equal(1)
