# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Thin wrapper around Godot 4.8's native `Trail3D` (missile smoke, later contrails and damage smoke).
##
## Gameplay-side code only calls `configure/start/stop/clear` and moves this node; if the native
## trail has to be replaced (renderer bug, Compatibility fallback, engine downgrade), only this file
## changes. The trail follows this node's global position. A visible Trail3D is a draw call even
## when it has no points, so the node is hidden until `start` and again by `clear` (M6-06).
class_name TrailAdapter
extends Node3D

var _trail: Trail3D


func _init() -> void:
	_trail = Trail3D.new()
	_trail.name = "Trail"
	_trail.emitting = false
	_trail.limit_mode = Trail3D.LIMIT_MODE_LIFETIME
	_trail.mesh_alignment = LineBase3D.MESH_ALIGNMENT_BILLBOARD
	add_child(_trail)
	visible = false


## `width_start/width_end` in metres (head → tail), `seconds` fade time, colours head → tail.
func configure(width_start: float, width_end: float, seconds: float, head: Color, tail: Color) -> void:
	_trail.lifetime = seconds
	_trail.width = maxf(width_start, width_end)
	var curve: Curve = Curve.new()
	curve.add_point(Vector2(0.0, width_start / _trail.width))
	curve.add_point(Vector2(1.0, width_end / _trail.width))
	_trail.width_curve = curve
	var gradient: Gradient = Gradient.new()
	gradient.set_color(0, head)
	gradient.set_color(1, tail)
	# The default material mode of Trail3D shades with `color` × `color_gradient` (unshaded, alpha).
	_trail.color_gradient = gradient


func start() -> void:
	visible = true
	_trail.emitting = true


## Stops adding points; the existing trail fades out over its lifetime.
func stop() -> void:
	_trail.emitting = false


## Removes the whole trail at once (slot reuse, teleport).
func clear() -> void:
	_trail.clear()
	visible = false


func is_emitting() -> bool:
	return _trail.emitting


func trail_lifetime() -> float:
	return _trail.lifetime
