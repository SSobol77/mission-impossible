# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## How much a computer spends on clouds (M8-99, docs/19-clouds-and-light.md §5).
class_name CloudLevel
extends RefCounted

enum Kind { FLAT, LIGHT, FULL }

## Height of the cloud picture as a share of the window, steps along a ray, steps towards the sun, share of the last
## picture that is kept.
const PICTURE: PackedFloat32Array = [0.0, 0.3, 0.5]
const STEPS: PackedInt32Array = [0, 72, 110]
const SUN_STEPS: PackedInt32Array = [0, 3, 5]
const KEEP: PackedFloat32Array = [0.0, 0.86, 0.86]
## The cloud picture never has more lines than this: a cloud is soft, a large screen gains nothing.
const MAX_LINES: int = 432
## Cards that offer less than this (2012 and older) get flat clouds.
const VOLUME_OPENGL: Vector2i = Vector2i(4, 3)
## A computer whose frames take longer than this on average over `SLOW_S` falls back by one level.
const SLOW_FRAME_S: float = 0.042
const SLOW_S: float = 5.0


## `api` = version text of the graphics driver, "4.6 (Core Profile) Mesa ..."; `forced` = name of a level or "".
static func choose(api: String, tier: QualityProfile.Tier, forced: String = "") -> Kind:
	var named: int = Kind.keys().find(forced.to_upper())
	if named >= 0:
		return named as Kind
	if not has_volume(api):
		return Kind.FLAT
	return Kind.LIGHT if tier == QualityProfile.Tier.LOW else Kind.FULL


static func has_volume(api: String) -> bool:
	var number: PackedStringArray = api.strip_edges().get_slice(" ", 0).split(".")
	if number.size() < 2 or not number[0].is_valid_int():
		return false
	return Vector2i(number[0].to_int(), number[1].to_int()) >= VOLUME_OPENGL


## Size of the cloud picture for a window.
static func picture_size(kind: Kind, window: Vector2i) -> Vector2i:
	var lines: int = clampi(roundi(window.y * PICTURE[kind]), 90, MAX_LINES)
	return Vector2i(maxi(roundi(lines * float(window.x) / maxi(window.y, 1)), 90), lines)
