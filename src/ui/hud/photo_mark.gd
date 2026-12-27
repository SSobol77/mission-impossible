# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Small camera that marks a place to photograph (M8-64) in the view, on the radar and on the compass. Its shape
## tells it from a target even where both clans' colours are swapped or colours are hard to see.
class_name PhotoMark
extends RefCounted


## Camera around `at`, `half` = half of its width.
static func add(batch: TriangleBatch, at: Vector2, half: float, color: Color) -> void:
	var rim: float = maxf(half * 0.16, 1.5)
	_add_body(batch, at, half + rim, half * 0.7 + rim, half * 0.28, UiFlightTheme.DARK)
	_add_body(batch, at, half, half * 0.7, half * 0.28, color)
	batch.add_circle(at, half * 0.46, 16, UiFlightTheme.WHITE)
	batch.add_circle(at, half * 0.24, 12, UiFlightTheme.DARK)


static func _add_body(batch: TriangleBatch, at: Vector2, half: float, tall: float, hump: float, color: Color) -> void:
	batch.add_rect(Rect2(at.x - half, at.y - tall, half * 2.0, tall * 2.0), color)
	batch.add_rect(Rect2(at.x - half * 0.45, at.y - tall - hump, half * 0.9, hump), color)
