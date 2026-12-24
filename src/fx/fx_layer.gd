# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## One particle layer of an effect (flash, fireball, smoke, debris, dust...). Plain data; `FxPool`
## turns it into a one-shot GPUParticles3D per pooled effect instance.
class_name FxLayer
extends RefCounted

## Particles at MEDIUM tier (scaled by FxTier).
var amount: int = 10
var lifetime: float = 1.0
## Seconds after `play` before this layer starts (chained blasts).
var delay: float = 0.0
var speed_min: float = 1.0
var speed_max: float = 5.0
var direction: Vector3 = Vector3.UP
var spread_deg: float = 180.0
var gravity: Vector3 = Vector3.ZERO
var damping: float = 3.0
## Billboard size range in metres.
var size_min: float = 1.0
var size_max: float = 2.0
## Size over life: start factor → 1.0.
var grow_from: float = 0.4
## Colour ramp over life (alpha included).
var colors: PackedColorArray = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
var additive: bool = false
var explosiveness: float = 0.95
## Emission sphere radius (0 = point) and vertical offset of the emitter.
var emission_radius: float = 0.0
var offset: Vector3 = Vector3.ZERO
## Bright flash layer: dropped when the "reduce flashes" accessibility option is on.
var is_flash: bool = false
## Only built on HIGH tier (e.g. shell casings).
var high_only: bool = false


static func make(p_amount: int, p_lifetime: float, p_colors: PackedColorArray) -> FxLayer:
	var layer: FxLayer = FxLayer.new()
	layer.amount = p_amount
	layer.lifetime = p_lifetime
	layer.colors = p_colors
	return layer


func speed(p_min: float, p_max: float) -> FxLayer:
	speed_min = p_min
	speed_max = p_max
	return self


func size(p_min: float, p_max: float, p_grow_from: float = 0.4) -> FxLayer:
	size_min = p_min
	size_max = p_max
	grow_from = p_grow_from
	return self


func cone(p_direction: Vector3, p_spread_deg: float) -> FxLayer:
	direction = p_direction
	spread_deg = p_spread_deg
	return self


func pull(p_gravity: Vector3, p_damping: float = 3.0) -> FxLayer:
	gravity = p_gravity
	damping = p_damping
	return self


func glow() -> FxLayer:
	additive = true
	return self


func flash() -> FxLayer:
	additive = true
	is_flash = true
	return self


func after(seconds: float) -> FxLayer:
	delay = seconds
	return self


func spread_from(radius: float, p_offset: Vector3 = Vector3.ZERO) -> FxLayer:
	emission_radius = radius
	offset = p_offset
	return self


func burst(p_explosiveness: float) -> FxLayer:
	explosiveness = p_explosiveness
	return self


func high_tier_only() -> FxLayer:
	high_only = true
	return self


## Seconds from `play` until the last particle of this layer has died.
func end_time() -> float:
	return delay + lifetime
