# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The slim version of the game for old computers and phones (M8-82): the same game with lighter graphics, exported by
## the presets that carry the feature `slim`. `-- --slim` turns it on in a project run, for tests and tools.
class_name SlimBuild
extends RefCounted

const FEATURE: String = "slim"
const ARGUMENT: String = "--slim"

const SLIM_SHADER: String = "res://assets/env/slim/env_neu_slim_"

## Shaders that are drawn in a cheaper way, and their replacement.
const SHADERS: Dictionary[String, String] = {
	"res://assets/palette/pal_neu_surface.gdshader": SLIM_SHADER + "surface.gdshader",
	"res://assets/env/shared/terrain/env_neu_biome_ground.gdshader": SLIM_SHADER + "ground.gdshader",
	"res://assets/env/shared/terrain/env_neu_photo_ground.gdshader": SLIM_SHADER + "photo_ground.gdshader",
	"res://assets/env/trees/env_neu_tree.gdshader": SLIM_SHADER + "tree.gdshader",
}

## Shaders that stay as they are but for the shadow of the clouds (M8-99).
const CLOUDED: PackedStringArray = [
	"res://assets/palette/pal_neu_airframe.gdshader", "res://assets/palette/pal_neu_vehicle.gdshader"
]
const CLOUD_INCLUDE: String = '#include "res://assets/env/sky/env_neu_cloud_shadow.gdshaderinc"'

## Share of the usual distance up to which an aircraft shows its detailed model.
const MODEL_RANGE: float = 0.3

## Error in pixels that the simplified forms of a model may show (Viewport.mesh_lod_threshold, usually 1).
const MESH_LOD_PIXELS: float = 4.0

## Set by tests that need the segment physics without the argument.
static var forces_new_flight: bool = false

## Whether the segment physics comes with its helpers (M8-85): the assistant, automatic trim and feet, the automatic
## pull-up and the turn back at the edge of the area. Off by the owner's decision of 2026-12-29, so that the pilot feels
## the physics alone; the helpers stay in the code and their tests turn them on.
static var offers_flight_aids: bool = false

## Set by tests and probes that need a mission inside the borders of its map.
static var keeps_small_maps: bool = false

# Keeps the changed shaders in the resource cache: every material loaded later shares them.
static var _shaders: Array[Shader] = []


static func is_active(args: PackedStringArray = OS.get_cmdline_user_args()) -> bool:
	return OS.has_feature(FEATURE) or args.has(ARGUMENT)


## Whether pilots fly the segment physics (M8-83, `SegmentDynamics`): tried out on computers with the slim version
## first; the full version and every phone keep the flight they have.
static func has_new_flight() -> bool:
	return forces_new_flight or is_active() and not OS.has_feature("mobile")


## Whether the land goes on around a map (M8-96, `WideLand`): where the segment physics flies, for the same reason.
static func has_wide_land() -> bool:
	return has_new_flight() and not keeps_small_maps


## False: nothing but the pilot moves the controls, whatever the settings say.
static func has_flight_aids() -> bool:
	return offers_flight_aids or not has_new_flight()


static func model_range() -> float:
	return MODEL_RANGE if is_active() else 1.0


## Gives the shared shaders their cheaper code; call before the first map is loaded.
static func lighten_shaders() -> void:
	if not _shaders.is_empty():
		return
	for path: String in SHADERS:
		var shader: Shader = load(path) as Shader
		shader.code = (load(SHADERS[path]) as Shader).code
		_shaders.append(shader)
	if has_new_flight():
		for path: String in CLOUDED:
			var shader: Shader = load(path) as Shader
			shader.code = clouded(shader.code)
			_shaders.append(shader)


## The code of a surface shader with the shadow of the clouds on its colour.
static func clouded(code: String) -> String:
	var mode: int = code.find(";", code.find("render_mode")) + 1
	var out: String = code.insert(mode, "\n\n" + CLOUD_INCLUDE)
	var end: int = out.find(";", out.rfind("ALBEDO = "))
	return out.insert(end + 1, "\n\tALBEDO *= cloud_shade((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);")
