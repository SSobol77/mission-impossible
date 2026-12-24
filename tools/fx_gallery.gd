# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Effect gallery (M2-10): every effect of `FxCatalog` on a grid, replayed every CYCLE seconds.
## Tier switcher: buttons or keys 1/2/3 (LOW/MEDIUM/HIGH), F toggles "reduce flashes".
## Env FX_GALLERY_AUTO=1 cycles LOW → MEDIUM → HIGH each round and quits after three rounds
## (video capture with --write-movie).
## Run: godot --path . res://tools/fx_gallery.tscn
extends Node3D

const CYCLE: float = 4.0
const COLUMNS: int = 4
const SPACING: float = 45.0
const GROUND_EFFECTS: Array[StringName] = [
	FxCatalog.HIT_GROUND,
	FxCatalog.HIT_WATER,
	FxCatalog.EXP_GND_S,
	FxCatalog.EXP_GND_M,
	FxCatalog.EXP_GND_L,
	FxCatalog.EXP_WATER,
	FxCatalog.CRASH,
	FxCatalog.MUZZLE_CANNON,
]
const AIR_HEIGHT: float = 25.0

var pool: FxPool
var _timer: float = 0.0
var _round: int = 0
var _auto: bool = false
var _status: Label
var _positions: Dictionary[StringName, Vector3] = {}


func _ready() -> void:
	_auto = OS.get_environment("FX_GALLERY_AUTO") == "1"
	_build_world()
	pool = FxPool.new()
	add_child(pool)
	pool.set_process(false)
	var ids: Array[StringName] = []
	for effect: FxEffect in FxCatalog.all():
		ids.append(effect.id)
	var rows: int = ceili(ids.size() / float(COLUMNS))
	for i: int in ids.size():
		var col: int = i % COLUMNS
		var row: int = i / COLUMNS
		var x: float = (col - (COLUMNS - 1) * 0.5) * SPACING
		var z: float = (row - (rows - 1) * 0.5) * SPACING
		var y: float = 0.0 if GROUND_EFFECTS.has(ids[i]) else AIR_HEIGHT
		_positions[ids[i]] = Vector3(x, y, z)
		var label: Label3D = Label3D.new()
		label.text = pool.effect(ids[i]).doc_id
		label.font_size = 64
		label.outline_size = 12
		label.pixel_size = 0.05
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = Vector3(x, 1.0, z + 17.0)
		add_child(label)
	_build_ui()
	if _auto:
		pool.set_quality(FxTier.Tier.LOW, false)
	_play_all()


func _process(delta: float) -> void:
	pool.advance(delta)
	_timer += delta
	if _timer >= CYCLE:
		_timer = 0.0
		_round += 1
		if _auto:
			if _round >= 3:
				get_tree().quit()
				return
			pool.set_quality(_round as FxTier.Tier, false)
		_play_all()
	_status.text = (
		"Tier %s   reduce flashes %s   live particles %d   emitters %d"
		% [
			FxTier.name_of(pool.tier),
			"on" if pool.reduce_flashes else "off",
			pool.live_particles(),
			pool.emitter_count()
		]
	)


func _unhandled_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_1:
			_set_tier(FxTier.Tier.LOW)
		KEY_2:
			_set_tier(FxTier.Tier.MEDIUM)
		KEY_3:
			_set_tier(FxTier.Tier.HIGH)
		KEY_F:
			pool.set_quality(pool.tier, not pool.reduce_flashes)
			_play_all()


func _set_tier(tier: FxTier.Tier) -> void:
	pool.set_quality(tier, pool.reduce_flashes)
	_timer = 0.0
	_play_all()


func _play_all() -> void:
	for id: StringName in _positions:
		pool.play_at(id, _positions[id])


func _build_world() -> void:
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(600, 600)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.62, 0.36)
	plane.material = material
	ground.mesh = plane
	add_child(ground)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	add_child(sun)
	var env: WorldEnvironment = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.72, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.75, 0.8)
	add_child(env)
	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0, 125, 118)
	camera.fov = 60.0
	add_child(camera)
	camera.look_at(Vector3(0, 0, 8))


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var bar: HBoxContainer = HBoxContainer.new()
	bar.position = Vector2(16, 12)
	bar.add_theme_constant_override(&"separation", 12)
	layer.add_child(bar)
	for tier: int in 3:
		var button: Button = Button.new()
		button.text = FxTier.name_of(tier as FxTier.Tier)
		button.add_theme_font_size_override(&"font_size", 24)
		button.pressed.connect(_set_tier.bind(tier))
		bar.add_child(button)
	var flashes: Button = Button.new()
	flashes.text = "Reduce flashes"
	flashes.add_theme_font_size_override(&"font_size", 24)
	flashes.pressed.connect(
		func() -> void:
			pool.set_quality(pool.tier, not pool.reduce_flashes)
			_play_all()
	)
	bar.add_child(flashes)
	_status = Label.new()
	_status.add_theme_font_size_override(&"font_size", 24)
	_status.add_theme_constant_override(&"outline_size", 6)
	_status.add_theme_color_override(&"font_outline_color", Color(0.05, 0.09, 0.15))
	bar.add_child(_status)
