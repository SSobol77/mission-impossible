# SPDX-License-Identifier: GPL-2.0-only
## Effect quality tiers (docs/assets/12 §0): particle count x0.4 / x1 / x1.5. The budget of
## 2,000 visible particles applies to MEDIUM. Selected by the `graphics/quality_tier` setting
## ("auto" maps to MEDIUM until device detection lands in M6).
class_name FxTier
extends RefCounted

enum Tier { LOW = 0, MEDIUM = 1, HIGH = 2 }

const MULTIPLIER: PackedFloat32Array = [0.4, 1.0, 1.5]


static func scaled_amount(base: int, tier: Tier) -> int:
	return maxi(1, roundi(base * MULTIPLIER[tier]))


static func from_setting(value: StringName) -> Tier:
	match value:
		&"low":
			return Tier.LOW
		&"high":
			return Tier.HIGH
		_:
			return Tier.MEDIUM


static func name_of(tier: Tier) -> String:
	return Tier.keys()[tier]
