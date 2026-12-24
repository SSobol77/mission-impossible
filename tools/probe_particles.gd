# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Combat presentation budget probe: particles (M2-08 / M2-10: <= 2,000 visible particles on MEDIUM
## in the 16-aircraft benchmark; no node instantiated during combat) and audio (M2-11: never more
## than 24 voices; the first Blue fighter is the player and listener, with cockpit warnings).
##
## PROBE_PER_SIDE Blue and Red AI fighters (Pilot preset, default 8 v 8) fight over the arena centre
## with 4 Red AA guns and the full combat FX (hit sparks, flak bursts, missile launches and hits,
## flares, explosions, damage smoke/fire, ground explosions, missile trails).
## Destroyed fighters respawn after RESPAWN_SECONDS so the fight never runs dry. The simulation is
## stepped manually at 60 Hz for SAMPLE_SECONDS; every frame the live particle count is the sum of
## all bursts still inside their lifetime (upper bound of what can be visible).
## Run: godot --headless --path . res://tools/probe_particles.tscn
## Env: PROBE_SEED (2026), PROBE_SECONDS (90), PROBE_PER_SIDE (8), PROBE_TIER (low|medium|high,
## default medium). Prints one JSON line; exit 1 if the particle peak exceeds the budget, any node
## was created after setup or the voice count ever exceeded AudioDirector.MAX_VOICES.
extends Node

const AIRCRAFT: String = "res://src/flight/aircraft.tscn"
const BLUE: String = "res://content/aircraft/blue_fighter_t1.tres"
const RED: String = "res://content/aircraft/red_fighter_t1.tres"
const PROFILE: String = "res://content/ai/fighter_pilot.tres"
const BANDS: String = "res://content/flight/altitude_bands.tres"
const AA_SCENE: String = "res://src/combat/aa_gun.tscn"
const AA_DEF: String = "res://content/units/red_aa_gun.tres"
const AA_SITES: PackedVector3Array = [
	Vector3(300, 0, -300), Vector3(-300, 0, -300), Vector3(300, 0, 300), Vector3(-300, 0, 300)
]
const RESPAWN_SECONDS: float = 3.0
const PARTICLE_BUDGET: int = 2000
const DT: float = 1.0 / 60.0

var _units: Array[Aircraft] = []
var _spawns: Array[Vector2] = []
var _headings: PackedFloat32Array = PackedFloat32Array()
var _dead_for: PackedFloat32Array = PackedFloat32Array()
var _pool: ProjectilePool
var _missiles: MissilePool
var _fx: CombatFx
var _guns: Array[AaGun] = []
var _nodes_created: int = 0
var _audio: Array[AircraftAudio] = []
var _threat: ThreatAudio


func _ready() -> void:
	var seed_value: int = OS.get_environment("PROBE_SEED").to_int() if OS.has_environment("PROBE_SEED") else 2026
	var seconds: float = 90.0
	if OS.has_environment("PROBE_SECONDS"):
		seconds = OS.get_environment("PROBE_SECONDS").to_float()
	var per_side: int = OS.get_environment("PROBE_PER_SIDE").to_int() if OS.has_environment("PROBE_PER_SIDE") else 8
	var tier: FxTier.Tier = FxTier.from_setting(StringName(OS.get_environment("PROBE_TIER")))
	Rng.seed_mission(seed_value)
	var bands: AltitudeBandsDef = load(BANDS)
	_pool = ProjectilePool.new()
	_pool.capacity = 1024
	_pool.band_heights = bands
	add_child(_pool)
	_pool.set_physics_process(false)
	_missiles = MissilePool.new()
	_missiles.capacity = 64
	_missiles.band_heights = bands
	add_child(_missiles)
	_missiles.set_physics_process(false)
	_fx = CombatFx.new()
	_fx.max_particles = PARTICLE_BUDGET
	_fx.band_heights = bands
	AudioDirector.reset()
	_fx.follow_settings = false
	_fx.pool.tier = tier
	add_child(_fx)
	_fx.set_process(false)
	_fx.bind_pools(_pool, _missiles)
	var profile: AiProfileDef = load(PROFILE)
	for i: int in per_side:
		_spawn(BLUE, Vector2(-600.0 + i * 60.0, 600.0), 0.0, profile, i)
		_spawn(RED, Vector2(-600.0 + i * 60.0, -600.0), 180.0, profile, per_side + i)
	for site: Vector3 in AA_SITES:
		_spawn_aa(site)
	var player: Aircraft = _units[0]
	player.add_to_group(AircraftAudio.PLAYER_GROUP)
	AudioDirector.listener = player
	_fx.set_listener(player, null)
	_threat = ThreatAudio.new()
	add_child(_threat)
	_threat.set_process(false)
	_threat.bind(player)
	for unit: Aircraft in _units:
		var audio: AircraftAudio = unit.get_node(^"Audio")
		audio.set_process(false)
		_audio.append(audio)
	get_tree().node_added.connect(func(_n: Node) -> void: _nodes_created += 1)
	var frames: int = roundi(seconds / DT)
	var peak: int = 0
	var total: float = 0.0
	var peak_trails: int = 0
	var deaths: int = 0
	var peak_voices: int = 0
	var peak_loops: int = 0
	var total_voices: float = 0.0
	var peak_estimate: float = -INF
	for frame: int in frames:
		for unit: Aircraft in _units:
			unit._physics_process(DT)
		for gun: AaGun in _guns:
			gun._physics_process(DT)
		_pool._physics_process(DT)
		_missiles._physics_process(DT)
		deaths += _respawn_dead()
		_fx.advance(DT)
		var live: int = _fx.live_particles()
		peak = maxi(peak, live)
		total += live
		peak_trails = maxi(peak_trails, _emitting_trails())
		for audio: AircraftAudio in _audio:
			audio.update(DT)
		_threat.update(DT)
		AudioDirector.update(DT)
		var voices: int = AudioDirector.active_voices()
		peak_voices = maxi(peak_voices, voices)
		total_voices += voices
		peak_loops = maxi(peak_loops, AudioDirector.audible_loops())
		peak_estimate = maxf(peak_estimate, AudioDirector.estimated_peak_db())
	var plays: Dictionary = {}
	for id: StringName in _fx.pool.effect_ids():
		if _fx.pool.plays(id) > 0:
			plays[String(id)] = _fx.pool.plays(id)
	var report: Dictionary = {
		"aircraft": _units.size(),
		"aa_guns": _guns.size(),
		"tier": FxTier.name_of(tier),
		"nodes_created_in_combat": _nodes_created,
		"particle_emitters": _fx.pool.emitter_count(),
		"seconds": seconds,
		"particle_budget": PARTICLE_BUDGET,
		"peak_particles": peak,
		"mean_particles": snappedf(total / maxf(frames, 1.0), 0.1),
		"bursts_dropped": _fx.budget.dropped,
		"bursts_played": plays,
		"peak_missile_trails": peak_trails,
		"deaths": deaths,
		"audio_max_voices": AudioDirector.MAX_VOICES,
		"audio_peak_voices": maxi(peak_voices, AudioDirector.peak_voices),
		"audio_mean_voices": snappedf(total_voices / maxf(frames, 1.0), 0.1),
		"audio_peak_audible_loops": peak_loops,
		"audio_loops": AudioDirector.loop_count(),
		"audio_one_shots": AudioDirector.one_shots_played,
		"audio_dropped": AudioDirector.dropped,
		"audio_stolen": AudioDirector.stolen,
		"audio_culled": AudioDirector.culled,
		"audio_est_peak_pre_limiter_dbfs": snappedf(peak_estimate, 0.1),
		"audio_limiter_ceiling_db": AudioDirector.LIMITER_CEILING_DB,
		"godot": Engine.get_version_info().string,
	}
	print(JSON.stringify(report))
	var over_budget: bool = tier != FxTier.Tier.HIGH and peak > PARTICLE_BUDGET
	var too_many_voices: bool = maxi(peak_voices, AudioDirector.peak_voices) > AudioDirector.MAX_VOICES
	get_tree().quit(1 if over_budget or _nodes_created > 0 or too_many_voices else 0)


func _spawn(def_path: String, pos: Vector2, heading: float, profile: AiProfileDef, index: int) -> void:
	var aircraft: Aircraft = (load(AIRCRAFT) as PackedScene).instantiate()
	aircraft.definition = load(def_path)
	add_child(aircraft)
	aircraft.set_physics_process(false)
	aircraft.place(pos, heading)
	aircraft.projectile_pool = _pool
	aircraft.missile_pool = _missiles
	_pool.register_target(aircraft.combat_target)
	_fx.watch_aircraft(aircraft)
	var ai: AiInputSource = AiInputSource.new(aircraft, profile, Rng.stream(StringName("ai_%d" % index)))
	ai.set_patrol_area(Vector2.ZERO)
	aircraft.input_source = ai
	_units.append(aircraft)
	_spawns.append(pos)
	_headings.append(heading)
	_dead_for.append(-1.0)


func _spawn_aa(site: Vector3) -> void:
	var gun: AaGun = (load(AA_SCENE) as PackedScene).instantiate()
	gun.definition = load(AA_DEF)
	gun.position = site
	add_child(gun)
	gun.set_physics_process(false)
	gun.projectile_pool = _pool
	_pool.register_target(gun.combat_target)
	_fx.watch_ground_unit(gun)
	_guns.append(gun)


## Returns the number of aircraft that died this frame; respawns those dead for RESPAWN_SECONDS.
func _respawn_dead() -> int:
	var new_deaths: int = 0
	for i: int in _units.size():
		var unit: Aircraft = _units[i]
		if not unit.is_destroyed():
			continue
		if _dead_for[i] < 0.0:
			_dead_for[i] = 0.0
			new_deaths += 1
		_dead_for[i] += DT
		if _dead_for[i] >= RESPAWN_SECONDS:
			_dead_for[i] = -1.0
			unit.respawn(_spawns[i], _headings[i])
	return new_deaths


func _emitting_trails() -> int:
	var count: int = 0
	for slot: int in _missiles.capacity:
		var trail: TrailAdapter = _missiles.trail_of(slot)
		if trail != null and trail.is_emitting():
			count += 1
	return count
