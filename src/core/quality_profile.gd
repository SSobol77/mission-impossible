# SPDX-License-Identifier: GPL-2.0-only
## One graphics quality tier (docs/07-performance-budgets.md §6). The values live in
## `content/platform/quality_tiers.tres`; `Quality` applies them to the root viewport, to every
## DirectionalLight3D that enters the tree and to `Engine.max_fps`.
class_name QualityProfile
extends Resource

enum Tier { LOW = 0, MEDIUM = 1, HIGH = 2 }
## Viewport.MSAA values by name, so the .tres stays readable.
enum Msaa { OFF = 0, X2 = 1, X4 = 2 }

@export var tier: Tier = Tier.MEDIUM
## 3D render scale (Viewport.scaling_3d_scale); the 2D HUD always renders at full resolution.
@export_range(0.5, 1.0, 0.05) var render_scale: float = 1.0
@export var msaa: Msaa = Msaa.OFF
## false = no directional shadows (LOW uses blob shadows under aircraft instead).
@export var shadows: bool = true
## 1 = one orthogonal cascade, 2 = PSSM with two splits.
@export_range(1, 2) var shadow_cascades: int = 1
## Directional shadow atlas size in pixels (power of two).
@export var shadow_atlas_size: int = 1024
## p95 frame time (ms) above which the runtime controller steps down from this tier: the target of
## docs/07 §1 (LOW 30 fps = 33.3 ms, MEDIUM 20 ms, HIGH 16.7 ms) plus 10 % for v-sync jitter.
@export var p95_budget_ms: float = 20.0
## Upper bound of the frame cap; the user's `graphics/frame_cap` can only lower it.
@export var max_fps: int = 60


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if render_scale < 0.5 or render_scale > 1.0:
		errors.append("render_scale %.2f outside 0.5..1.0" % render_scale)
	if shadow_cascades < 1 or shadow_cascades > 2:
		errors.append("shadow_cascades %d outside 1..2" % shadow_cascades)
	if shadow_atlas_size < 256 or shadow_atlas_size & (shadow_atlas_size - 1) != 0:
		errors.append("shadow_atlas_size %d is not a power of two >= 256" % shadow_atlas_size)
	if p95_budget_ms <= 0.0 or p95_budget_ms > 100.0:
		errors.append("p95_budget_ms %.1f outside 0..100" % p95_budget_ms)
	if max_fps < 30:
		errors.append("max_fps %d below 30" % max_fps)
	return errors
