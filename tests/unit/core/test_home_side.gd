# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Which clan the war is shown from (M8-35): pictures, colours and texts change, team values do not.
extends GdUnitTestSuite

const ROSTER: PlayerRosterDef = preload("res://content/campaign/player_roster.tres")


func after_test() -> void:
	HomeSide.apply(Team.Faction.BLUE)
	Localization.unload()
	Localization.ensure_loaded()


func _campaign(side: Team.Faction) -> CampaignService:
	var campaign: CampaignService = CampaignService.new()
	assert_int(campaign.choose_side(side)).is_equal(OK)
	return campaign


func test_only_a_red_campaign_in_the_scene_parameters_is_red() -> void:
	assert_int(HomeSide.of({})).is_equal(Team.Faction.BLUE)
	assert_int(HomeSide.of({HomeSide.CAMPAIGN_PARAM: null})).is_equal(Team.Faction.BLUE)
	assert_int(HomeSide.of({CampaignService.PARAM: _campaign(Team.Faction.RED)})).is_equal(Team.Faction.RED)
	assert_int(HomeSide.of({CampaignService.PARAM: _campaign(Team.Faction.BLUE)})).is_equal(Team.Faction.BLUE)


func test_every_aircraft_of_the_hangar_has_a_red_look() -> void:
	HomeSide.apply(Team.Faction.RED)
	for def: AircraftDef in ROSTER.aircraft:
		var look: AircraftDef = HomeSide.look(def)
		assert_int(look.team).override_failure_message(String(def.id)).is_equal(Team.Faction.RED)
		var model: Node3D = auto_free(look.model_scene.instantiate())
		HomeSide.paint(model, look.team)
		var own_picture: bool = String(def.id).trim_prefix("blue_") in HomeSide.REPAINTED
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			var material: Material = (node as MeshInstance3D).get_active_material(0)
			if own_picture:
				var share: float = (material as ShaderMaterial).get_shader_parameter(HomeSide.AUTUMN_PARAM)
				assert_float(share).is_equal(1.0)
			else:
				assert_object(material).is_same(HomeSide.AUTUMN_MATERIAL)
	# The enemy flies what the player flew before.
	var enemy: AircraftDef = load("res://content/aircraft/red_fighter_t2.tres")
	assert_str(String(HomeSide.look(enemy).id)).is_equal("blue_fighter_t2")
	# Upgraded aircraft are copies without a file.
	assert_int(HomeSide.look(ROSTER.aircraft[0].duplicate() as AircraftDef).team).is_equal(Team.Faction.RED)


func test_blue_aircraft_wear_the_winter_camouflage_in_both_campaigns() -> void:
	for side: Team.Faction in [Team.Faction.BLUE, Team.Faction.RED]:
		HomeSide.apply(side)
		for def: AircraftDef in ROSTER.aircraft:
			if String(def.id).trim_prefix("blue_") in HomeSide.REPAINTED:
				continue
			var model: Node3D = auto_free(def.model_scene.instantiate())
			HomeSide.paint(model)
			for node: Node in model.find_children("*", "MeshInstance3D", true, false):
				var material: ShaderMaterial = (node as MeshInstance3D).get_active_material(0) as ShaderMaterial
				# The Lancer has a picture of its own and carries the camouflage in its shader.
				if material.get_shader_parameter(&"albedo_texture") == null:
					assert_object(material).is_same(HomeSide.WINTER_MATERIAL)


## Both clans fly the types with one model side by side (M8-54), each in its own camouflage.
func test_types_of_both_clans_wear_two_camouflages_at_once() -> void:
	for type: String in HomeSide.REPAINTED:
		var shares: Array[float] = []
		for clan: String in ["blue", "red"]:
			var def: AircraftDef = load("res://content/aircraft/%s_%s.tres" % [clan, type])
			var model: Node3D = auto_free(def.model_scene.instantiate())
			HomeSide.paint(model, def.team)
			var part: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false)[0]
			var material: ShaderMaterial = part.get_active_material(0) as ShaderMaterial
			shares.append(material.get_shader_parameter(HomeSide.AUTUMN_PARAM))
		assert_array(shares).override_failure_message(type).is_equal([0.0, 1.0] as Array[float])


func test_blue_side_changes_nothing() -> void:
	HomeSide.apply(Team.Faction.RED)
	HomeSide.apply(Team.Faction.BLUE)
	var palette: ShaderMaterial = load(HomeSide.PALETTE_MATERIAL)
	var colours: Texture2D = palette.get_shader_parameter(HomeSide.PALETTE_PARAM)
	assert_str(colours.resource_path).is_equal(HomeSide.PALETTE)
	for def: AircraftDef in ROSTER.aircraft:
		assert_object(HomeSide.look(def)).is_same(def)
	assert_int(HomeSide.shown(Team.Faction.RED)).is_equal(Team.Faction.RED)


func test_colours_icons_and_texts_change_sides() -> void:
	Localization.ensure_loaded()
	var locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("pl")
	var ally: Color = HudContacts.color(HudContacts.Kind.ALLY)
	var enemy: Color = HudContacts.color(HudContacts.Kind.ENEMY)
	var blue_icon: Texture2D = IconSet.unit_icon(&"tank", true)
	assert_str(TranslationServer.translate("TEAM_BLUE")).is_equal("Niebiescy")
	HomeSide.apply(Team.Faction.RED)
	assert_that(HudContacts.color(HudContacts.Kind.ALLY)).is_equal(enemy)
	assert_that(HudContacts.color(HudContacts.Kind.ENEMY)).is_equal(ally)
	assert_object(IconSet.unit_icon(&"tank", false)).is_same(blue_icon)
	assert_int(HomeSide.shown(Team.Faction.BLUE)).is_equal(Team.Faction.RED)
	assert_int(HomeSide.shown(Team.Faction.NEUTRAL)).is_equal(Team.Faction.NEUTRAL)
	assert_str(TranslationServer.translate("TEAM_BLUE")).is_equal("Czerwoni")
	assert_str(TranslationServer.translate("MSG_M05_WAVE_1")).is_equal("Myśliwiec Niebieskich z północnego wschodu!")
	HomeSide.apply(Team.Faction.BLUE)
	assert_str(TranslationServer.translate("TEAM_BLUE")).is_equal("Niebiescy")
	assert_that(HudContacts.color(HudContacts.Kind.ALLY)).is_equal(ally)
	TranslationServer.set_locale(locale)


func test_side_is_saved_and_old_saves_are_blue() -> void:
	var state: CampaignState = _campaign(Team.Faction.RED).snapshot()
	assert_str(str(state.to_dict()["side"])).is_equal("red")
	assert_int(CampaignState.from_dict(state.to_dict()).side).is_equal(Team.Faction.RED)
	assert_int(CampaignState.from_dict({"credits": 0}).side).is_equal(Team.Faction.BLUE)
	for wrong: Variant in ["neutral", "", 1, null]:
		assert_object(CampaignState.from_dict({"credits": 0, "side": wrong})).is_null()
	assert_int(CampaignService.new().choose_side(Team.Faction.NEUTRAL)).is_equal(ERR_INVALID_PARAMETER)
