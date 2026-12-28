# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Combat effect library (M2-10), ids and composition per docs/assets/12-vfx-animation-video.md
## §1–§3. Effects are layered one-shot particle bursts built in code (no binary assets): flash,
## fireball, smoke, debris, dust, water. Sizes are the doc's nominal diameters at scale 1.
class_name FxCatalog
extends RefCounted

const MUZZLE_CANNON: StringName = &"fx_muzzle_cannon"
const SHELL_EJECT: StringName = &"fx_shell_eject"
const MSL_LAUNCH: StringName = &"fx_msl_launch"
const FLARE: StringName = &"fx_flare"
const HIT_METAL: StringName = &"fx_hit_metal"
const HIT_GROUND: StringName = &"fx_hit_ground"
const HIT_WATER: StringName = &"fx_hit_water"
const EXP_AIR_S: StringName = &"fx_exp_air_s"
const EXP_AIR_M: StringName = &"fx_exp_air_m"
const EXP_AIR_L: StringName = &"fx_exp_air_l"
const FLAK_BURST: StringName = &"fx_flak_burst"
const EXP_GND_S: StringName = &"fx_exp_gnd_s"
const EXP_GND_M: StringName = &"fx_exp_gnd_m"
const EXP_GND_L: StringName = &"fx_exp_gnd_l"
const EXP_WATER: StringName = &"fx_exp_water"
const CRASH: StringName = &"fx_crash"

const FLASH: PackedColorArray = [Color(1, 1, 0.9, 1), Color(1, 0.85, 0.5, 0.6), Color(1, 0.6, 0.2, 0)]
const FIRE: PackedColorArray = [
	Color(1, 0.95, 0.6, 1), Color(1, 0.55, 0.15, 1), Color(0.35, 0.3, 0.28, 0.75), Color(0.2, 0.2, 0.2, 0)
]
const SMOKE_DARK: PackedColorArray = [
	Color(0.18, 0.16, 0.15, 0.9), Color(0.3, 0.29, 0.28, 0.6), Color(0.4, 0.4, 0.4, 0)
]
const SMOKE_LIGHT: PackedColorArray = [
	Color(0.95, 0.95, 0.92, 0.85), Color(0.8, 0.8, 0.8, 0.5), Color(0.7, 0.7, 0.7, 0)
]
## Haze of a lightly damaged engine: light and half transparent.
const SMOKE_THIN: PackedColorArray = [
	Color(0.82, 0.82, 0.8, 0.5), Color(0.75, 0.75, 0.75, 0.3), Color(0.7, 0.7, 0.7, 0)
]
const SPARKS: PackedColorArray = [Color(1, 1, 0.75, 1), Color(1, 0.75, 0.2, 1), Color(1, 0.4, 0.1, 0)]
const DIRT: PackedColorArray = [Color(0.45, 0.36, 0.25, 0.95), Color(0.52, 0.44, 0.33, 0.6), Color(0.6, 0.55, 0.45, 0)]
const WATER: PackedColorArray = [Color(0.95, 0.98, 1, 0.95), Color(0.85, 0.92, 1, 0.6), Color(0.8, 0.9, 1, 0)]
const FLARE_GLOW: PackedColorArray = [Color(1, 0.9, 1, 1), Color(1, 0.45, 0.9, 1), Color(0.7, 0.6, 0.7, 0)]


static func all() -> Array[FxEffect]:
	var list: Array[FxEffect] = [
		muzzle_cannon(),
		shell_eject(),
		msl_launch(),
		flare(),
		hit_metal(),
		hit_ground(),
		hit_water(),
		exp_air_s(),
		exp_air_m(),
		exp_air_l(),
		flak_burst(),
		exp_gnd_s(),
		exp_gnd_m(),
		exp_gnd_l(),
		exp_water(),
		crash(),
	]
	return list


static func muzzle_cannon() -> FxEffect:
	return (
		FxEffect
		. make(MUZZLE_CANNON, "FX-MUZZLE-CANNON", 8, false)
		. add(FxLayer.make(2, 0.12, FLASH).size(2.0, 3.0, 1.0).speed(0.0, 0.5).flash())
		. add(FxLayer.make(6, 0.6, SMOKE_LIGHT).size(1.0, 2.0).speed(2.0, 5.0).cone(Vector3.UP, 30.0))
	)


static func shell_eject() -> FxEffect:
	return FxEffect.make(SHELL_EJECT, "FX-SHELL-EJECT", 6, false).add(
		(
			FxLayer
			. make(5, 0.4, [Color(0.85, 0.7, 0.3, 1), Color(0.6, 0.5, 0.25, 0)])
			. size(0.08, 0.12, 1.0)
			. speed(3.0, 5.0)
			. cone(Vector3.RIGHT, 25.0)
			. pull(Vector3(0, -9.8, 0), 0.5)
			. high_tier_only()
		)
	)


static func msl_launch() -> FxEffect:
	return (
		FxEffect
		. make(MSL_LAUNCH, "FX-MSL-LAUNCH", 6, false)
		. add(FxLayer.make(1, 0.1, FLASH).size(3.0, 3.0, 1.0).flash())
		. add(FxLayer.make(14, 0.5, SMOKE_LIGHT).size(0.8, 1.8).speed(2.0, 8.0).cone(Vector3.UP, 50.0))
	)


static func flare() -> FxEffect:
	return (
		FxEffect
		. make(FLARE, "FX-FLARE", 6, true)
		. add(
			(
				FxLayer
				. make(3, 2.5, FLARE_GLOW)
				. size(1.2, 1.6, 1.0)
				. speed(10.0, 16.0)
				. cone(Vector3.DOWN, 60.0)
				. pull(Vector3(0, -5, 0), 0.8)
				. glow()
			)
		)
		. add(
			FxLayer.make(12, 2.5, SMOKE_LIGHT).size(0.5, 1.2, 0.3).speed(8.0, 14.0).cone(Vector3.DOWN, 60.0).burst(0.6)
		)
		. with_light(2.0, 40.0, 0.3)
	)


static func hit_metal() -> FxEffect:
	return (
		FxEffect
		. make(HIT_METAL, "FX-HIT-METAL", 24, false)
		. add(FxLayer.make(12, 0.35, SPARKS).size(0.25, 0.5).speed(18.0, 40.0).pull(Vector3(0, -9.8, 0), 2.0).glow())
		. add(FxLayer.make(2, 0.6, SMOKE_DARK).size(0.6, 1.0).speed(0.5, 1.5))
	)


static func hit_ground() -> FxEffect:
	return FxEffect.make(HIT_GROUND, "FX-HIT-GROUND", 12, false).add(
		FxLayer.make(3, 0.9, DIRT).size(1.0, 1.8).speed(3.0, 7.0).cone(Vector3.UP, 25.0).pull(Vector3(0, -6, 0))
	)


static func hit_water() -> FxEffect:
	return FxEffect.make(HIT_WATER, "FX-HIT-WATER", 8, false).add(
		FxLayer.make(6, 0.8, WATER).size(0.5, 1.0).speed(6.0, 10.0).cone(Vector3.UP, 10.0).pull(
			Vector3(0, -9.8, 0), 1.0
		)
	)


static func exp_air_s() -> FxEffect:
	return (
		FxEffect
		. make(EXP_AIR_S, "FX-EXP-AIR-S", 8, true)
		. add(FxLayer.make(1, 0.15, FLASH).size(6.0, 6.0, 1.0).flash())
		. add(FxLayer.make(14, 0.8, FIRE).size(1.5, 3.0).speed(3.0, 9.0).pull(Vector3(0, -1, 0)))
		. add(FxLayer.make(12, 0.5, SPARKS).size(0.25, 0.45).speed(15.0, 30.0).pull(Vector3(0, -9.8, 0), 1.0).glow())
		. add(FxLayer.make(4, 1.6, SMOKE_DARK).size(2.0, 3.5).speed(0.5, 2.0).pull(Vector3(0, 1.5, 0)).after(0.2))
		. with_shake(0.25, 150.0)
		. with_light(3.0, 30.0)
	)


static func exp_air_m() -> FxEffect:
	return (
		FxEffect
		. make(EXP_AIR_M, "FX-EXP-AIR-M", 6, true)
		. add(FxLayer.make(1, 0.2, FLASH).size(14.0, 14.0, 1.0).flash())
		. add(FxLayer.make(32, 1.4, FIRE).size(2.5, 5.0).speed(5.0, 18.0).pull(Vector3(0, -2, 0)))
		. add(FxLayer.make(16, 1.2, SPARKS).size(0.3, 0.6).speed(20.0, 40.0).pull(Vector3(0, -9.8, 0), 1.0).glow())
		. add(
			(
				FxLayer
				. make(4, 2.5, SMOKE_DARK)
				. size(1.2, 1.8, 1.0)
				. speed(8.0, 14.0)
				. cone(Vector3.DOWN, 70.0)
				. pull(Vector3(0, -9.8, 0), 0.4)
				. burst(0.9)
			)
		)
		. add(FxLayer.make(14, 2.8, SMOKE_DARK).size(3.0, 6.0).speed(1.0, 4.0).pull(Vector3(0, 2.0, 0)).after(0.3))
		. with_shake(0.45, 250.0)
		. with_light(5.0, 60.0, 0.35)
	)


static func exp_air_l() -> FxEffect:
	return (
		FxEffect
		. make(EXP_AIR_L, "FX-EXP-AIR-L", 3, true)
		# Stage 1: wing break-up (sparks + small fire), stage 2 after 0.4 s: big fireball.
		. add(FxLayer.make(16, 0.8, SPARKS).size(0.4, 0.8).speed(15.0, 35.0).pull(Vector3(0, -9.8, 0), 1.0).glow())
		. add(FxLayer.make(12, 0.8, FIRE).size(2.0, 4.0).speed(3.0, 8.0).spread_from(6.0))
		. add(FxLayer.make(1, 0.25, FLASH).size(25.0, 25.0, 1.0).flash().after(0.4))
		. add(FxLayer.make(40, 1.8, FIRE).size(4.0, 8.0).speed(8.0, 24.0).pull(Vector3(0, -2, 0)).after(0.4))
		. add(FxLayer.make(24, 3.0, SMOKE_DARK).size(5.0, 9.0).speed(1.0, 5.0).pull(Vector3(0, 3.0, 0)).after(0.7))
		. with_shake(0.7, 400.0)
		. with_light(7.0, 90.0, 0.4)
	)


static func flak_burst() -> FxEffect:
	return (
		FxEffect
		. make(FLAK_BURST, "FX-FLAK-BURST", 24, false)
		. add(FxLayer.make(3, 0.25, FIRE).size(2.0, 3.0, 0.8).speed(0.5, 2.0).glow())
		. add(FxLayer.make(8, 2.0, SMOKE_DARK).size(2.5, 4.0, 0.5).speed(1.0, 4.0).pull(Vector3.ZERO, 2.5).burst(1.0))
		. with_shake(0.12, 60.0)
	)


static func exp_gnd_s() -> FxEffect:
	return (
		FxEffect
		. make(EXP_GND_S, "FX-EXP-GND-S", 6, true)
		. add(FxLayer.make(1, 0.15, FLASH).size(8.0, 8.0, 1.0).flash())
		. add(
			FxLayer.make(14, 1.2, DIRT).size(1.5, 3.0).speed(8.0, 16.0).cone(Vector3.UP, 30.0).pull(
				Vector3(0, -9.8, 0), 1.0
			)
		)
		. add(FxLayer.make(12, 0.9, FIRE).size(2.0, 3.5).speed(2.0, 6.0).cone(Vector3.UP, 60.0))
		. add(FxLayer.make(6, 2.4, SMOKE_DARK).size(2.5, 4.5).speed(1.0, 3.0).pull(Vector3(0, 2.0, 0)).after(0.3))
		. with_decal(FxEffect.Mark.SCORCH, 8.0)
		. with_shake(0.3, 150.0)
		. with_light(3.0, 30.0)
	)


static func exp_gnd_m() -> FxEffect:
	return (
		FxEffect
		. make(EXP_GND_M, "FX-EXP-GND-M", 4, true)
		. add(FxLayer.make(1, 0.2, FLASH).size(20.0, 20.0, 1.0).flash())
		. add(
			FxLayer.make(24, 1.6, DIRT).size(2.5, 5.0).speed(12.0, 26.0).cone(Vector3.UP, 25.0).pull(
				Vector3(0, -9.8, 0), 0.8
			)
		)
		. add(FxLayer.make(20, 1.3, FIRE).size(3.0, 6.0).speed(4.0, 14.0).cone(Vector3.UP, 35.0))
		. add(
			(
				FxLayer
				. make(8, 1.8, [Color(0.4, 0.37, 0.33, 1), Color(0.35, 0.32, 0.3, 0)])
				. size(0.5, 1.0, 1.0)
				. speed(12.0, 22.0)
				. cone(Vector3.UP, 45.0)
				. pull(Vector3(0, -9.8, 0), 0.2)
			)
		)
		. add(FxLayer.make(12, 3.0, SMOKE_DARK).size(4.0, 8.0).speed(1.0, 4.0).pull(Vector3(0, 3.0, 0)).after(0.4))
		. with_decal(FxEffect.Mark.CRATER, 20.0)
		. with_shake(0.55, 300.0)
		. with_light(5.0, 60.0, 0.35)
	)


static func exp_gnd_l() -> FxEffect:
	var effect: FxEffect = FxEffect.make(EXP_GND_L, "FX-EXP-GND-L", 2, true)
	# Three chained blasts over 1.5 s, then a rising mushroom of smoke.
	for i: int in 3:
		var t: float = i * 0.6
		effect.add(FxLayer.make(1, 0.25, FLASH).size(24.0, 24.0, 1.0).flash().after(t))
		effect.add(
			FxLayer.make(26, 1.6, FIRE).size(4.0, 8.0).speed(8.0, 22.0).cone(Vector3.UP, 40.0).spread_from(6.0).after(t)
		)
	effect.add(
		FxLayer.make(30, 1.8, DIRT).size(3.0, 6.0).speed(14.0, 30.0).cone(Vector3.UP, 30.0).pull(Vector3(0, -9.8, 0))
	)
	effect.add(
		(
			FxLayer
			. make(30, 3.0, SMOKE_DARK)
			. size(8.0, 14.0)
			. speed(6.0, 14.0)
			. cone(Vector3.UP, 12.0)
			. pull(Vector3(0, 2.0, 0), 2.0)
			. after(0.8)
		)
	)
	return effect.with_decal(FxEffect.Mark.CRATER, 40.0).with_shake(0.9, 600.0).with_light(8.0, 120.0, 1.5)


static func exp_water() -> FxEffect:
	return (
		FxEffect
		. make(EXP_WATER, "FX-EXP-WATER", 3, true)
		. add(
			FxLayer.make(30, 1.8, WATER).size(1.5, 3.5).speed(14.0, 28.0).cone(Vector3.UP, 12.0).pull(
				Vector3(0, -9.8, 0), 0.5
			)
		)
		. add(
			FxLayer.make(16, 2.2, WATER).size(2.0, 4.0).speed(4.0, 8.0).cone(Vector3.UP, 80.0).pull(Vector3(0, -4, 0))
		)
		. with_decal(FxEffect.Mark.FOAM, 15.0)
		. with_shake(0.3, 200.0)
	)


static func crash() -> FxEffect:
	return (
		FxEffect
		. make(CRASH, "FX-CRASH", 2, true)
		. add(FxLayer.make(1, 0.2, FLASH).size(18.0, 18.0, 1.0).flash())
		. add(FxLayer.make(24, 1.5, FIRE).size(3.0, 6.0).speed(6.0, 16.0).cone(Vector3.UP, 50.0))
		. add(FxLayer.make(20, 2.0, DIRT).size(2.0, 4.0).speed(4.0, 12.0).cone(Vector3.FORWARD, 30.0).spread_from(5.0))
		. add(FxLayer.make(14, 3.0, SMOKE_DARK).size(4.0, 8.0).speed(1.0, 3.0).pull(Vector3(0, 2.5, 0)).after(0.3))
		. with_decal(FxEffect.Mark.SCORCH, 18.0)
		. with_shake(0.6, 300.0)
		. with_light(5.0, 60.0, 0.4)
	)
