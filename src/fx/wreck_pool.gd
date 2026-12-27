# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Pooled wreck chunks (M4-10, docs/assets/12 §2 FX-EXP-AIR-M/L): when an aircraft is destroyed its
## charred `_wreck` model (meshes `Chunk1..n`) is thrown apart from the aircraft's pose, the chunks
## keep part of its velocity, scatter outwards, tumble and fall under gravity, then park again.
##
## Presentation only. Instances are created when an aircraft is watched (`prewarm`, spawn time),
## never in combat; when every copy of a model is in flight a further `spawn` is refused. Scatter
## comes from the `fx_wreck` Rng stream, which gameplay never reads.
class_name WreckPool
extends Node3D

const LIFETIME: float = 3.0
const GRAVITY: float = 9.8
## Share of the aircraft's velocity the chunks keep.
const INHERIT: float = 0.6
const SCATTER_MIN: float = 3.0
const SCATTER_MAX: float = 9.0
const SPIN_MAX: float = 6.0


## One airborne chunk: the node, its velocity and spin axis * rate (rad/s).
class Chunk:
	var node: Node3D
	var velocity: Vector3
	var spin: Vector3
	var rest: Transform3D


## One copy of a wreck model and its chunks; `age` < 0 = parked.
class Wreck:
	var scene: PackedScene
	var root: Node3D
	var clan: Team.Faction = Team.Faction.NEUTRAL
	var chunks: Array[Chunk] = []
	var age: float = -1.0


var _free: Dictionary[PackedScene, Array] = {}
var _active: Array[Wreck] = []


## Adds `copies` parked instances of `scene` (spawn time) in the paint of `clan`.
func prewarm(scene: PackedScene, copies: int = 1, clan: Team.Faction = Team.Faction.NEUTRAL) -> void:
	if scene == null:
		return
	if not _free.has(scene):
		_free[scene] = []
	for i: int in copies:
		var wreck: Wreck = Wreck.new()
		wreck.scene = scene
		wreck.root = scene.instantiate() as Node3D
		wreck.clan = clan
		HomeSide.paint(wreck.root, clan)
		wreck.root.visible = false
		add_child(wreck.root)
		for node: Node in wreck.root.find_children("Chunk*", "Node3D", true, false):
			var chunk: Chunk = Chunk.new()
			chunk.node = node as Node3D
			chunk.rest = chunk.node.transform
			wreck.chunks.append(chunk)
		_free[scene].append(wreck)


## Throws a copy of `scene` from `pose` with the aircraft's `velocity`; false when none is free. A type that both
## clans build has copies in both paints: the one of `clan` goes first.
func spawn(scene: PackedScene, pose: Transform3D, velocity: Vector3, clan: Team.Faction = Team.Faction.NEUTRAL) -> bool:
	if scene == null or not _free.has(scene) or _free[scene].is_empty():
		return false
	var parked: Array = _free[scene]
	var pick: int = parked.size() - 1
	for i: int in parked.size():
		var candidate: Wreck = parked[i]
		if candidate.clan == clan:
			pick = i
	var wreck: Wreck = parked.pop_at(pick)
	var rng: RandomNumberGenerator = Rng.stream(&"fx_wreck")
	# The root stays axis-aligned at the pose origin; chunks carry the pose rotation themselves.
	wreck.root.transform = Transform3D(Basis.IDENTITY, pose.origin)
	var rotation_only: Transform3D = Transform3D(pose.basis.orthonormalized(), Vector3.ZERO)
	for chunk: Chunk in wreck.chunks:
		chunk.node.transform = rotation_only * chunk.rest
		var outward: Vector3 = chunk.node.position.normalized() if chunk.node.position.length() > 0.01 else Vector3.UP
		chunk.velocity = velocity * INHERIT + outward * rng.randf_range(SCATTER_MIN, SCATTER_MAX)
		chunk.velocity.y += rng.randf_range(0.0, SCATTER_MIN)
		var axis: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
		chunk.spin = (axis.normalized() if axis.length() > 0.01 else Vector3.RIGHT) * rng.randf_range(1.0, SPIN_MAX)
	wreck.age = 0.0
	wreck.root.visible = true
	_active.append(wreck)
	return true


## Integrates every airborne chunk; called from `CombatFx.advance`.
func advance(delta: float) -> void:
	var k: int = _active.size() - 1
	while k >= 0:
		var wreck: Wreck = _active[k]
		wreck.age += delta
		if wreck.age >= LIFETIME:
			_park(wreck)
			_active.remove_at(k)
		else:
			for chunk: Chunk in wreck.chunks:
				chunk.velocity.y -= GRAVITY * delta
				chunk.node.position += chunk.velocity * delta
				var rate: float = chunk.spin.length()
				if rate > 0.0:
					chunk.node.basis = Basis(chunk.spin / rate, rate * delta) * chunk.node.basis
		k -= 1


func active_count() -> int:
	return _active.size()


func free_count(scene: PackedScene) -> int:
	return _free[scene].size() if _free.has(scene) else 0


func _park(wreck: Wreck) -> void:
	wreck.age = -1.0
	wreck.root.visible = false
	_free[wreck.scene].append(wreck)
