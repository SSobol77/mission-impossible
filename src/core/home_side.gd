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
const PALETTE: String = "res://assets/palette/pal_neu_main.png"
const MIRRORED_PALETTE: String = "res://assets/palette/pal_neu_mirrored.png"
const PALETTE_PARAM: StringName = &"palette"
## Atlas of an aircraft with a picture of its own (pal_neu_airframe.gdshader).
const PICTURE_PARAM: StringName = &"albedo_texture"
const AIRCRAFT: String = "res://content/aircraft/%s.tres"
const AIRCRAFT_MODELS: String = "res://assets/aircraft/"
## Blue aircraft with a picture of their own and no Red counterpart: they get red paint
## (tools/gen_red_liveries.py). `%s` = type, e.g. `falcon_t1`.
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
	_dress(DAMAGED_MATERIAL, colours)
	for type: String in REPAINTED:
		var folder: String = LIVERY_DIR % type
		var picture: Texture2D = load(folder + "ac_%s_%s_atlas.png" % ["red" if red else "blu", type]) as Texture2D
		_dress(folder + "ac_blu_%s_material.tres" % type, picture)
		_dress(folder + "ac_blu_%s_dmg.tres" % type, picture)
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


## Models of `look` already wear the right paint: give them the palette that is not mirrored. Call it on every
## aircraft or wreck model after its parts are complete. Other models are left alone.
static func paint(model: Node3D) -> void:
	if side == Team.Faction.BLUE or not model.scene_file_path.begins_with(AIRCRAFT_MODELS):
		return
	var parts: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	parts.append(model)
	for node: Node in parts:
		var part: MeshInstance3D = node as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		for surface: int in part.mesh.get_surface_count():
			if part.get_active_material(surface) == _held[0]:
				part.set_surface_override_material(surface, _plain)


static func _dress(path: String, picture: Texture2D) -> void:
	var material: Material = load(path) as Material
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter(PICTURE_PARAM, picture)
	else:
		(material as StandardMaterial3D).albedo_texture = picture
	_held.append(material)
