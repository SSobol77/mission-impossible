# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CinematicEventDef
extends Resource
## A pooled effect played during a cinematic (M7-11): `effect` (an FxCatalog id, e.g.
## `fx_exp_gnd_l`) at `marker + offset`, `scale` times its size.

@export_range(0.0, 180.0, 0.1, "suffix:s") var time_s: float = 0.0
@export var effect: StringName = &"fx_exp_gnd_l"
@export var marker: StringName = &""
@export var offset: Vector3 = Vector3.ZERO
@export_range(0.2, 5.0, 0.05) var scale: float = 1.0
