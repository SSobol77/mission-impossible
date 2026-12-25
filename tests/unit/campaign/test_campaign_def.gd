# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## CampaignDef (M5-04): mission availability follows prerequisites, sector owners and the front line.
extends GdUnitTestSuite

const CAMPAIGN: String = "res://content/campaign/blue_campaign.tres"

var campaign: CampaignDef


func before_test() -> void:
	campaign = load(CAMPAIGN)


func _state(stars: Dictionary, sectors: Dictionary = {}) -> CampaignState:
	var state: CampaignState = CampaignState.new()
	state.stars = stars
	state.sectors = sectors
	return state


func _sector(id: StringName, polygon: PackedVector2Array) -> CampaignSectorDef:
	var def: CampaignSectorDef = CampaignSectorDef.new()
	def.id = id
	def.polygon = polygon
	return def


func _node(id: StringName, requires: Array[StringName]) -> CampaignMissionDef:
	var node: CampaignMissionDef = CampaignMissionDef.new()
	node.id = id
	node.requires = requires
	return node


func test_shipped_campaign_is_valid() -> void:
	assert_array(campaign.validate()).is_empty()
	assert_int(campaign.sectors.size()).is_equal(12)
	assert_int(campaign.acts.size()).is_equal(4)
	var expected_ids: Array[StringName] = []
	for i: int in 25:
		expected_ids.append(StringName("m%02d" % i))
	(
		assert_array(campaign.missions.map(func(n: CampaignMissionDef) -> StringName: return n.id))
		. contains_exactly(expected_ids)
	)
	# Act II (M7-03) is M06-M10 with finale M10; Act III (M7-04) M11-M15 with finale M15; Act IV
	# (M7-05) M16-M20 with finale M20, the end of the campaign. M21-M24 are side missions (M8-34).
	for node: CampaignMissionDef in campaign.missions:
		assert_bool(node.optional).override_failure_message(String(node.id)).is_equal(String(node.id) > "m20")
		if node.optional:
			continue
		var number: int = String(node.id).substr(1).to_int()
		var expected_act: int = 1 + int(number >= 6) + int(number >= 11) + int(number >= 16)
		assert_int(node.act).override_failure_message(String(node.id)).is_equal(expected_act)
	assert_str(String(campaign.act(2).finale)).is_equal("m10")
	assert_str(String(campaign.act(3).finale)).is_equal("m15")
	assert_str(String(campaign.act(4).finale)).is_equal("m20")
	assert_object(campaign.act(5)).is_null()


func test_status_follows_prerequisites() -> void:
	var fresh: CampaignState = _state({})
	assert_int(campaign.status(&"m00", fresh)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m01", fresh)).is_equal(CampaignDef.Status.LOCKED)
	assert_int(campaign.status(&"m03", fresh)).is_equal(CampaignDef.Status.LOCKED)
	assert_str(String(campaign.next_mission(fresh).id)).is_equal("m00")
	var after_m00: CampaignState = _state({"m00": 1})
	assert_int(campaign.status(&"m00", after_m00)).is_equal(CampaignDef.Status.COMPLETED)
	assert_int(campaign.status(&"m01", after_m00)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m02", after_m00)).is_equal(CampaignDef.Status.LOCKED)
	var after_m01: CampaignState = _state({"m00": 3, "m01": 2})
	assert_int(campaign.status(&"m02", after_m01)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m03", after_m01)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.playable(after_m01).size()).is_equal(4)
	assert_int(campaign.status(&"unknown", after_m01)).is_equal(CampaignDef.Status.LOCKED)
	assert_int(campaign.current_act(after_m01)).is_equal(1)


func test_next_mission_falls_back_to_last_completed() -> void:
	var open: CampaignState = _state({"m00": 1, "m01": 1, "m02": 1, "m03": 1})
	assert_str(String(campaign.next_mission(open).id)).is_equal("m04")
	var act_one: CampaignState = _state({"m00": 1, "m01": 1, "m02": 1, "m03": 1, "m04": 1, "m05": 1})
	assert_str(String(campaign.next_mission(act_one).id)).is_equal("m06")
	assert_int(campaign.current_act(act_one)).is_equal(2)
	var stars: Dictionary = {}
	for node: CampaignMissionDef in campaign.missions:
		stars[String(node.id)] = 1
	assert_str(String(campaign.next_mission(_state(stars)).id)).is_equal("m20")


## Side missions (M8-34) open beside the story, which neither waits for them nor starts an act with them.
func test_side_missions_do_not_hold_the_story() -> void:
	var stars: Dictionary = {"m00": 1, "m01": 1, "m03": 1}
	assert_int(campaign.status(&"m21", _state({"m00": 1, "m01": 1}))).is_equal(CampaignDef.Status.LOCKED)
	assert_int(campaign.status(&"m21", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	assert_str(String(campaign.next_mission(_state(stars)).id)).is_equal("m02")
	for number: int in 21:
		stars["m%02d" % number] = 1
	# After the story the open side missions come next; the act stays the last one.
	assert_str(String(campaign.next_mission(_state(stars)).id)).is_equal("m21")
	assert_int(campaign.current_act(_state(stars))).is_equal(4)
	assert_int(campaign.status(&"m23", _state(stars))).is_equal(CampaignDef.Status.LOCKED)
	stars["m21"] = 1
	stars["m22"] = 2
	assert_int(campaign.status(&"m23", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)


func test_story_mission_may_not_require_a_side_mission() -> void:
	var broken: CampaignDef = campaign.duplicate(true)
	broken.mission(&"m21").optional = true
	broken.mission(&"m05").requires = [&"m04", &"m21"]
	assert_str("\n".join(broken.validate())).contains("story mission m05 requires the side mission m21")


func test_act_two_graph() -> void:
	var act_one: CampaignState = _state({"m00": 1, "m01": 1, "m02": 1, "m03": 1, "m04": 1, "m05": 1})
	assert_int(campaign.status(&"m06", act_one)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m07", act_one)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m08", act_one)).is_equal(CampaignDef.Status.LOCKED)
	var recon: CampaignState = _state({"m00": 1, "m01": 1, "m02": 1, "m03": 1, "m04": 1, "m05": 1, "m07": 1})
	assert_int(campaign.status(&"m08", recon)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m09", recon)).is_equal(CampaignDef.Status.LOCKED)
	var before_finale: Dictionary = {"m00": 1, "m01": 1, "m02": 1, "m03": 1, "m04": 1, "m05": 1, "m06": 1, "m07": 1}
	before_finale["m08"] = 1
	assert_int(campaign.status(&"m10", _state(before_finale))).is_equal(CampaignDef.Status.LOCKED)
	before_finale["m09"] = 1
	assert_int(campaign.status(&"m10", _state(before_finale))).is_equal(CampaignDef.Status.AVAILABLE)


func test_owners_start_with_home_column_blue_and_follow_save() -> void:
	var owners: Dictionary = campaign.owners(_state({}))
	assert_int(owners.values().count(CampaignDef.BLUE)).is_equal(3)
	assert_str(owners[&"sector_h2"]).is_equal(CampaignDef.BLUE)
	assert_str(owners[&"sector_a2"]).is_equal(CampaignDef.RED)
	var flipped: Dictionary = campaign.owners(_state({}, {"sector_a2": "blue"}))
	assert_str(flipped[&"sector_a2"]).is_equal(CampaignDef.BLUE)
	assert_int(flipped.values().count(CampaignDef.BLUE)).is_equal(4)


func test_front_line_moves_when_a_sector_flips() -> void:
	var before: Array[PackedVector2Array] = campaign.front_edges(campaign.owners(_state({})))
	var after: Array[PackedVector2Array] = campaign.front_edges(campaign.owners(_state({}, {"sector_a2": "blue"})))
	# Home column (3 sectors) borders column a: 3 shared borders of 2 segments each.
	assert_int(before.size()).is_equal(6)
	assert_bool(before != after).is_true()
	# a2 blue: h2-a2 is no longer front; a1-a2, a2-a3, a2-b2 are.
	assert_int(after.size()).is_equal(10)


func test_shared_edges_in_either_direction() -> void:
	var a: PackedVector2Array = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	var b: PackedVector2Array = PackedVector2Array([Vector2(1, 0), Vector2(2, 0), Vector2(2, 1), Vector2(1, 1)])
	var shared: Array[PackedVector2Array] = CampaignDef.shared_edges(a, b)
	assert_int(shared.size()).is_equal(1)
	assert_vector(shared[0][0]).is_equal(Vector2(1, 0))
	assert_vector(shared[0][1]).is_equal(Vector2(1, 1))


func test_sector_at_finds_the_containing_polygon() -> void:
	var h2: CampaignSectorDef = campaign.sector(&"sector_h2")
	assert_str(String(campaign.sectors[campaign.sector_at(h2.centre())].id)).is_equal("sector_h2")
	assert_int(campaign.sector_at(Vector2(0.001, 0.001))).is_equal(-1)


func test_validate_reports_cycles_unknown_prerequisites_and_bad_sectors() -> void:
	var broken: CampaignDef = campaign.duplicate(true)
	broken.missions = [_node(&"x", [&"y"]), _node(&"y", [&"x"]), _node(&"z", [&"nope"])]
	broken.sectors = [_sector(&"s", PackedVector2Array([Vector2(0, 0), Vector2(2, 0), Vector2(0, 1)]))]
	var text: String = "\n".join(broken.validate())
	assert_str(text).contains("cycle")
	assert_str(text).contains("unknown mission nope")
	assert_str(text).contains("needs 12 sectors")
	assert_str(text).contains("outside the map")
	assert_str(text).contains("first mission must have no prerequisites")
	assert_str(text).contains("does not exist")


func test_validate_requires_matching_mission_ids() -> void:
	var broken: CampaignDef = campaign.duplicate(true)
	var node: CampaignMissionDef = broken.missions[1]
	node.mission_path = "res://content/missions/m02/mission.tres"
	assert_str("\n".join(broken.validate())).contains("ids must match")


func test_act_one_ends_with_m05_which_unlocks_tier_two() -> void:
	var act_one: CampaignActDef = campaign.act_finished_by(&"m05")
	assert_object(act_one).is_not_null()
	assert_int(act_one.number).is_equal(1)
	assert_object(campaign.act_finished_by(&"m04")).is_null()
	assert_object(campaign.act_finished_by(&"")).is_null()
	var finale: MissionDef = load(campaign.mission(&"m05").mission_path)
	assert_array(finale.rewards.unlocks).contains_exactly([&"blue_scout_t2", &"blue_fighter_t2", &"blue_bomber_t2"])


## Act III graph (M7-04): M10 → M11 → {M12 → M13, M14} → M15 (needs M13 and M14).
func test_act_three_graph() -> void:
	var stars: Dictionary = {}
	for i: int in 11:
		stars["m%02d" % i] = 1
	assert_int(campaign.status(&"m11", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m12", _state(stars))).is_equal(CampaignDef.Status.LOCKED)
	assert_int(campaign.current_act(_state(stars))).is_equal(3)
	stars["m11"] = 1
	assert_int(campaign.status(&"m12", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m14", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m13", _state(stars))).is_equal(CampaignDef.Status.LOCKED)
	stars["m12"] = 1
	stars["m14"] = 1
	assert_int(campaign.status(&"m15", _state(stars))).is_equal(CampaignDef.Status.LOCKED)
	stars["m13"] = 1
	assert_int(campaign.status(&"m15", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	var act_three: CampaignActDef = campaign.act_finished_by(&"m15")
	assert_object(act_three).is_not_null()
	assert_int(act_three.number).is_equal(3)
	var finale: MissionDef = load(campaign.mission(&"m15").mission_path)
	assert_array(finale.rewards.unlocks).contains_exactly([&"blue_bomber_t3"])


## Act IV graph (M7-05): M15 → M16 → {M17, M18} → M19 (needs both) → M20, the campaign finale.
func test_act_four_graph() -> void:
	var stars: Dictionary = {}
	for i: int in 16:
		stars["m%02d" % i] = 1
	assert_int(campaign.status(&"m16", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m17", _state(stars))).is_equal(CampaignDef.Status.LOCKED)
	assert_int(campaign.current_act(_state(stars))).is_equal(4)
	stars["m16"] = 1
	assert_int(campaign.status(&"m17", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m18", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	stars["m17"] = 1
	assert_int(campaign.status(&"m19", _state(stars))).is_equal(CampaignDef.Status.LOCKED)
	stars["m18"] = 1
	assert_int(campaign.status(&"m19", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m20", _state(stars))).is_equal(CampaignDef.Status.LOCKED)
	stars["m19"] = 1
	assert_int(campaign.status(&"m20", _state(stars))).is_equal(CampaignDef.Status.AVAILABLE)
	var act_four: CampaignActDef = campaign.act_finished_by(&"m20")
	assert_object(act_four).is_not_null()
	assert_int(act_four.number).is_equal(4)
	assert_object(campaign.act(act_four.number + 1)).is_null()


func test_finale_must_be_a_mission_of_its_act() -> void:
	var copy: CampaignDef = campaign.duplicate(true)
	copy.act(2).finale = &"m01"
	copy.act(3).finale = &"m99"
	var joined: String = " | ".join(copy.validate())
	assert_str(joined).contains("act 2 finale m01")
	assert_str(joined).contains("act 3 finale m99")


## Act I graph (M5-05): M00 → M01 → {M02, M03} → M04 → M05.
func test_act_one_graph_matches_the_gdd() -> void:
	var expected: Dictionary = {
		&"m00": [], &"m01": [&"m00"], &"m02": [&"m01"], &"m03": [&"m01"], &"m04": [&"m02", &"m03"], &"m05": [&"m04"]
	}
	for id: StringName in expected:
		var node: CampaignMissionDef = campaign.mission(id)
		assert_object(node).is_not_null()
		assert_int(node.act).is_equal(1)
		assert_array(node.requires).contains_exactly(expected[id])
	# M02 and M03 open together after M01; M04 needs both.
	var after_m01: CampaignState = _state({"m00": 1, "m01": 1})
	assert_int(campaign.status(&"m02", after_m01)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m03", after_m01)).is_equal(CampaignDef.Status.AVAILABLE)
	assert_int(campaign.status(&"m04", _state({"m00": 1, "m01": 1, "m02": 1}))).is_equal(CampaignDef.Status.LOCKED)


## Act I unlocks (docs/05-campaign-missions.md §1): every Act I mission is flyable with a fresh save
## (tier-1 Blue aircraft only), the three T1 roles are all introduced, and the T2 tier stays locked
## until the Act I finale grants it.
func test_act_one_flies_tier_one_and_introduces_every_role() -> void:
	var fresh: AircraftUnlocks = AircraftUnlocks.from_param(CampaignState.new().unlocked_aircraft)
	var roles: Dictionary = {}
	for node: CampaignMissionDef in campaign.missions:
		if node.act != 1:
			continue
		var mission: MissionDef = load(node.mission_path)
		var selectable: Array[AircraftDef] = fresh.selectable(mission)
		# Free choice (M8-30): all eight tier-1 aircraft everywhere, the recommended ones first.
		assert_int(selectable.size()).is_equal(8)
		assert_object(selectable[0]).is_same(mission.allowed_aircraft[0])
		for def: AircraftDef in mission.allowed_aircraft:
			assert_int(def.tier).is_equal(1)
			assert_int(def.team).is_equal(Team.Faction.BLUE)
			roles[def.role] = true
	assert_array(roles.keys()).contains_exactly_in_any_order(
		[AircraftDef.Role.SCOUT, AircraftDef.Role.FIGHTER, AircraftDef.Role.BOMBER]
	)
	var t2: AircraftDef = load("res://content/aircraft/blue_fighter_t2.tres")
	assert_bool(fresh.is_unlocked(t2)).is_false()
	var after_finale: AircraftUnlocks = AircraftUnlocks.from_param(["blue_fighter_t2"])
	assert_bool(after_finale.is_unlocked(t2)).is_true()
