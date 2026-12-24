# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Effect definition (docs/assets/12 §1–§3): particle layers plus optional ground decal, camera
## shake and light flash. Plain data built by `FxCatalog`.
class_name FxEffect
extends RefCounted

enum Mark { NONE, SCORCH, CRATER, FOAM }

var id: StringName
## Doc id, e.g. "FX-EXP-AIR-M".
var doc_id: String
var layers: Array[FxLayer] = []
## Pooled instances (max simultaneous plays before the oldest is recycled).
var pool_size: int = 4
## Essential effects (explosions) may use the whole budget; cosmetic ones stop at the soft cap.
var essential: bool = true
var decal: Mark = Mark.NONE
var decal_size: float = 0.0
## Camera shake trauma at the effect origin, fading to 0 at `shake_radius` metres.
var shake: float = 0.0
var shake_radius: float = 0.0
## Short omni light (HIGH tier only, not with "reduce flashes").
var light_color: Color = Color(1.0, 0.7, 0.35)
var light_energy: float = 0.0
var light_range: float = 0.0
var light_seconds: float = 0.25


static func make(p_id: StringName, p_doc_id: String, p_pool_size: int, p_essential: bool) -> FxEffect:
	var effect: FxEffect = FxEffect.new()
	effect.id = p_id
	effect.doc_id = p_doc_id
	effect.pool_size = p_pool_size
	effect.essential = p_essential
	return effect


func add(layer: FxLayer) -> FxEffect:
	layers.append(layer)
	return self


func with_decal(kind: Mark, size_m: float) -> FxEffect:
	decal = kind
	decal_size = size_m
	return self


func with_shake(amount: float, radius_m: float) -> FxEffect:
	shake = amount
	shake_radius = radius_m
	return self


func with_light(energy: float, range_m: float, seconds: float = 0.25) -> FxEffect:
	light_energy = energy
	light_range = range_m
	light_seconds = seconds
	return self


## Particles of one play at `tier` (flash layers counted unless `reduce_flashes`).
func particle_count(tier: FxTier.Tier, reduce_flashes: bool = false) -> int:
	var total: int = 0
	for layer: FxLayer in layers:
		if _layer_enabled(layer, tier, reduce_flashes):
			total += FxTier.scaled_amount(layer.amount, tier)
	return total


## Seconds until every layer has finished.
func duration() -> float:
	var end: float = 0.0
	for layer: FxLayer in layers:
		end = maxf(end, layer.end_time())
	return end


static func _layer_enabled(layer: FxLayer, tier: FxTier.Tier, reduce_flashes: bool) -> bool:
	if layer.high_only and tier != FxTier.Tier.HIGH:
		return false
	return not (layer.is_flash and reduce_flashes)


func layer_enabled(layer: FxLayer, tier: FxTier.Tier, reduce_flashes: bool) -> bool:
	return _layer_enabled(layer, tier, reduce_flashes)
