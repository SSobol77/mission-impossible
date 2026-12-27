# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## The clan whose eyes the war is seen through (M8-35, docs/05 "Side of a campaign").
##
## A campaign can be flown for the Blue or the Red clans. Its rules, missions and saves are the same for both:
## in the simulation the player's clan is always `Team.Faction.BLUE`. For a Red campaign only the picture is
## exchanged: the palette (`pal_neu_mirrored.png`), the aircraft models, clan colours, icons and texts. So both
## campaigns are equally hard and replay to the same state (tools/smoke_missions.gd compares them).
##
## `SceneRouter` applies the side of the opened campaign before each scene is built; every scene without a
## campaign (menu, duel, Dogfight, test flight) is Blue, which changes nothing.
class_name HomeSide
extends RefCounted

## Scene parameter that holds the campaign session (`CampaignService.PARAM`).
const CAMPAIGN_PARAM: String = "campaign"
const RED_TEXTS: String = "res://i18n/red"
const PALETTE_MATERIAL: String = "res://assets/palette/pal_neu_material.tres"
const DAMAGED_MATERIAL: String = "res://assets/palette/pal_neu_material_dmg.tres"
## Palette material of the Red clans' aircraft: their red paint is an autumn camouflage (M8-51).
const AUTUMN_MATERIAL: ShaderMaterial = preload("res://assets/palette/pal_neu_material_autumn.tres")
## The same for the Blue clans: a winter camouflage of grey-blue splinters (M8-52).
const WINTER_MATERIAL: ShaderMaterial = preload("res://assets/palette/pal_neu_material_winter.tres")
const AUTUMN_PARAM: StringName = &"autumn_paint"
const PALETTE: String = "res://assets/palette/pal_neu_main.png"
const MIRRORED_PALETTE: String = "res://assets/palette/pal_neu_mirrored.png"
const PALETTE_PARAM: StringName = &"palette"
const AIRCRAFT: String = "res://content/aircraft/%s.tres"
const BLUE_MODELS: String = "res://assets/aircraft/blue/"
const RED_MODELS: String = "res://assets/aircraft/red/"
## Aircraft that both clans build with the same model, which has a picture of its own: the shader (pal_neu_airframe)
## turns the winter camouflage into the Red clans' camouflage. `%s` = type, e.g. `falcon_t1`.
const REPAINTED: PackedStringArray = ["biplane_t1", "falcon_t1", "goshawk_t1", "stork_t1", "condor_t1"]
const LIVERY_DIR: String = "res://assets/aircraft/blue/%s/"

static var side: Team.Faction = Team.Faction.BLUE

## Shared materials whose texture is exchanged; held so that every later load gets the same object.
static var _held: Array[Material] = []
## Copies of the materials of aircraft that both clans build (`REPAINTED`), by file and clan.
static var _liveries: Dictionary[String, ShaderMaterial] = {}


## Side of the campaign in the scene parameters; Blue without a campaign.
static func of(params: Dictionary) -> Team.Faction:
	var value: Variant = params.get(CAMPAIGN_PARAM)
	if value is not Object:
		return Team.Faction.BLUE
	var session: Object = value
	return session.call(&"side") if session.has_method(&"side") else Team.Faction.BLUE


## Shows the war from `new_side`. Call it before the scene is built: models on screen change their paint at
## once, but their shape and the texts stay until they are built again.
static func apply(new_side: Team.Faction) -> void:
	if new_side == side:
		return
	side = new_side
	var red: bool = side == Team.Faction.RED
	Localization.cover(RED_TEXTS if red else "")
	_held.clear()
	var palette: ShaderMaterial = load(PALETTE_MATERIAL) as ShaderMaterial
	var colours: Texture2D = load(MIRRORED_PALETTE if red else PALETTE) as Texture2D
	palette.set_shader_parameter(PALETTE_PARAM, colours)
	_held.append(palette)
	var damaged: StandardMaterial3D = load(DAMAGED_MATERIAL) as StandardMaterial3D
	damaged.albedo_texture = colours
	_held.append(damaged)
	for type: String in REPAINTED:
		var folder: String = LIVERY_DIR % type
		for state: String in ["material", "dmg"]:
			var paint_of: ShaderMaterial = load(folder + "ac_blu_%s_%s.tres" % [type, state]) as ShaderMaterial
			paint_of.set_shader_parameter(AUTUMN_PARAM, 1.0 if red else 0.0)
			_held.append(paint_of)
	if not red:
		_held.clear()


## The clan that a unit of `faction` belongs to on screen.
static func shown(faction: Team.Faction) -> Team.Faction:
	if side == Team.Faction.BLUE or faction == Team.Faction.NEUTRAL:
		return faction
	return Team.opponent(faction)


## The definition whose model, wreck and hardpoints `definition` is shown with: in a Red campaign the same
## type of the other clan, or itself when only one clan builds it. Never use it for flight or combat values.
static func look(definition: AircraftDef) -> AircraftDef:
	if side == Team.Faction.BLUE:
		return definition
	var id: String = String(definition.id)
	var twin: String = (
		AIRCRAFT % (id.replace("blue_", "red_") if id.begins_with("blue_") else id.replace("red_", "blue_"))
	)
	if twin == AIRCRAFT % id or not ResourceLoader.exists(twin):
		return definition
	return load(twin) as AircraftDef


## Gives aircraft and wreck models the camouflage of the clan that built them; it does not change with the side of
## the campaign. Call it after the parts of the model are complete. Other models are left alone.
##
## `clan` = the clan of the shown definition; it matters for the types that both clans build (M8-54). `NEUTRAL` = the
## clan whose side the campaign takes.
static func paint(model: Node3D, clan: Team.Faction = Team.Faction.NEUTRAL) -> void:
	var red: bool = model.scene_file_path.begins_with(RED_MODELS)
	if not red and not model.scene_file_path.begins_with(BLUE_MODELS):
		return
	var palette: Material = load(PALETTE_MATERIAL) as Material
	var wanted: Material = AUTUMN_MATERIAL if red else WINTER_MATERIAL
	var parts: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	parts.append(model)
	for node: Node in parts:
		var part: MeshInstance3D = node as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		for surface: int in part.mesh.get_surface_count():
			var current: Material = part.get_active_material(surface)
			if current == palette:
				part.set_surface_override_material(surface, wanted)
			elif clan != Team.Faction.NEUTRAL:
				part.set_surface_override_material(surface, livery(current, clan))


## `material` in the camouflage of `clan`; the same object when it has no camouflage of its own or no file.
static func livery(material: Material, clan: Team.Faction) -> Material:
	var own: ShaderMaterial = material as ShaderMaterial
	if own == null or own.resource_path == "" or own.get_shader_parameter(&"albedo_texture") == null:
		return material
	var key: String = "%s/%d" % [own.resource_path, clan]
	if not _liveries.has(key):
		var copy: ShaderMaterial = own.duplicate() as ShaderMaterial
		copy.set_shader_parameter(AUTUMN_PARAM, 1.0 if clan == Team.Faction.RED else 0.0)
		_liveries[key] = copy
	return _liveries[key]
