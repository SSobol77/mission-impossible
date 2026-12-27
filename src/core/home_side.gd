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
const AUTUMN_PARAM: StringName = &"autumn_paint"
const PALETTE: String = "res://assets/palette/pal_neu_main.png"
const MIRRORED_PALETTE: String = "res://assets/palette/pal_neu_mirrored.png"
const PALETTE_PARAM: StringName = &"palette"
const AIRCRAFT: String = "res://content/aircraft/%s.tres"
const AIRCRAFT_MODELS: String = "res://assets/aircraft/"
const RED_MODELS: String = "res://assets/aircraft/red/"
## Blue aircraft with a picture of their own and no Red counterpart: their shader (pal_neu_airframe) turns the
## blue paint into the Red clans' camouflage. `%s` = type, e.g. `falcon_t1`.
const REPAINTED: PackedStringArray = ["biplane_t1", "falcon_t1", "goshawk_t1", "stork_t1", "condor_t1"]
const LIVERY_DIR: String = "res://assets/aircraft/blue/%s/"

static var side: Team.Faction = Team.Faction.BLUE

## Shared materials whose texture is exchanged; held so that every later load gets the same object.
static var _held: Array[Material] = []
## Palette material that keeps the normal colours, for models that already have the wanted paint.
static var _plain: ShaderMaterial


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
	if _plain == null:
		_plain = palette.duplicate() as ShaderMaterial
		_plain.set_shader_parameter(PALETTE_PARAM, load(PALETTE))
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


## Models of `look` already wear the right paint: give them the palette that is not mirrored, and the models of
## the Red clans their camouflage. Call it on every aircraft or wreck model after its parts are complete. Other
## models are left alone.
static func paint(model: Node3D) -> void:
	var red: bool = model.scene_file_path.begins_with(RED_MODELS)
	if not red and (side == Team.Faction.BLUE or not model.scene_file_path.begins_with(AIRCRAFT_MODELS)):
		return
	var palette: Material = load(PALETTE_MATERIAL) as Material
	var wanted: Material = AUTUMN_MATERIAL if red else _plain
	var parts: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	parts.append(model)
	for node: Node in parts:
		var part: MeshInstance3D = node as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		for surface: int in part.mesh.get_surface_count():
			if part.get_active_material(surface) == palette:
				part.set_surface_override_material(surface, wanted)
