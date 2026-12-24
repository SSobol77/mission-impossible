# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Build id, content hash and call signs of the handshake (M9-06).
extends GdUnitTestSuite

const DUEL: DuelDef = preload("res://content/multiplayer/duel.tres")


func test_content_hash_is_stable_and_follows_every_nested_value() -> void:
	var reference: int = DuelIdentity.content_hash(DUEL)
	assert_int(DuelIdentity.content_hash(DUEL)).is_equal(reference)
	var copy: DuelDef = DUEL.duplicate()
	copy.red_aircraft = DUEL.red_aircraft.duplicate()
	assert_int(DuelIdentity.content_hash(copy)).is_equal(reference)
	copy.score_limit += 1
	assert_int(DuelIdentity.content_hash(copy)).is_not_equal(reference)
	copy.score_limit -= 1
	copy.red_aircraft.max_hp += 1.0
	assert_int(DuelIdentity.content_hash(copy)).is_not_equal(reference)


func test_content_hash_does_not_depend_on_the_file_format() -> void:
	var path: String = "user://duel_identity_test.res"
	var saved: Error = ResourceSaver.save(DUEL, path)
	assert_int(saved).is_equal(OK)
	var binary: DuelDef = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	assert_int(DuelIdentity.content_hash(binary)).is_equal(DuelIdentity.content_hash(DUEL))
	DirAccess.remove_absolute(path)


func test_call_signs_are_unique_and_fit_one_byte() -> void:
	var seen: Dictionary[String, bool] = {}
	for sign: String in DuelIdentity.CALL_SIGNS:
		seen[sign] = true
	assert_int(seen.size()).is_equal(DuelIdentity.CALL_SIGNS.size())
	assert_int(seen.size()).is_less(256)
	for i: int in 20:
		assert_int(DuelIdentity.random_call_sign()).is_between(0, seen.size() - 1)
	assert_str(DuelIdentity.call_sign_name(255)).is_not_empty()


func test_hello_fits_the_wire_types() -> void:
	var hello: NetMessage.Hello = DuelIdentity.hello(DUEL, 3, NetMessage.Hello.OPTION_AIM_ASSIST)
	var back: NetMessage.Hello = NetCodec.decode(NetCodec.encode(hello)) as NetMessage.Hello
	assert_int(back.build_id).is_equal(hello.build_id)
	assert_int(back.content_hash).is_equal(hello.content_hash)
	assert_int(back.call_sign).is_equal(3)
