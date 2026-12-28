# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Knocked-out vehicles burn and smoke for the rest of the mission (M8-69).
extends GdUnitTestSuite


func _fires() -> WreckFires:
	var fires: WreckFires = auto_free(WreckFires.new())
	add_child(fires)
	return fires


func test_flames_burn_down_but_never_go_out() -> void:
	var fresh: Vector2 = WreckFires.state_at(0.0)
	var old: Vector2 = WreckFires.state_at(WreckFires.BURN_S)
	assert_float(old.x).is_less(fresh.x)
	assert_float(old.y).is_less(fresh.y)
	assert_float(old.x).is_greater(0.0)
	assert_float(old.y).is_greater(0.0)
	assert_vector(WreckFires.state_at(3600.0)).is_equal(old)


func test_a_fire_smokes_until_it_is_put_out() -> void:
	var fires: WreckFires = _fires()
	var first: int = fires.light(Vector3(10.0, 0.0, 0.0))
	var second: int = fires.light(Vector3(20.0, 0.0, 0.0), 2.0)
	assert_int(first).is_not_equal(second)
	for _i: int in 1200:
		fires.advance(0.5)
	assert_int(fires.burning()).is_equal(2)
	fires.put_out(first)
	fires.put_out(first)
	fires.put_out(WreckFires.NONE)
	assert_int(fires.burning()).is_equal(1)


func test_the_oldest_fire_makes_room() -> void:
	var fires: WreckFires = _fires()
	for i: int in WreckFires.CAPACITY + 3:
		fires.light(Vector3(i, 0.0, 0.0))
	assert_int(fires.burning()).is_equal(WreckFires.CAPACITY)
	assert_int(fires.multimesh.visible_instance_count).is_equal(WreckFires.CAPACITY)
