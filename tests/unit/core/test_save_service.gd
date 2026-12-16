# SPDX-License-Identifier: GPL-2.0-only
extends GdUnitTestSuite

var store: SlotStore


func before_test() -> void:
	store = auto_free(SlotStore.new())
	store.directory = "user://test_slots_%d" % store.get_instance_id()
	assert_int(DirAccess.make_dir_recursive_absolute(store.directory)).is_equal(OK)


func after_test() -> void:
	for name: String in DirAccess.get_files_at(store.directory):
		DirAccess.remove_absolute(store.directory.path_join(name))
	DirAccess.remove_absolute(store.directory)


func _write(text: String, name: String = "slot_1.json") -> void:
	var file: FileAccess = FileAccess.open(store.directory.path_join(name), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_round_trip_independent_slots() -> void:
	for slot: int in range(1, 4):
		var data: SaveData = SaveData.new(
			{"credits": slot, "planes": ["żubr"], "stars": {"M00": 3}}
		)
		assert_int(store.save_slot(slot, data)).is_equal(OK)
	for slot: int in range(1, 4):
		var loaded: SaveData = store.load_slot(slot)
		assert_that(loaded.campaign["credits"]).is_equal(float(slot))
		assert_that(loaded.campaign["planes"]).is_equal(["żubr"])
		assert_bool(store.recovered).is_false()


func test_empty_and_invalid_slots() -> void:
	assert_object(store.load_slot(1)).is_null()
	assert_int(store.last_error).is_equal(ERR_FILE_NOT_FOUND)
	for slot: int in [-1, 0, 4]:
		assert_int(store.save_slot(slot, SaveData.new({"credits": 1}))).is_equal(
			ERR_INVALID_PARAMETER
		)
		assert_object(store.load_slot(slot)).is_null()
		assert_int(store.last_error).is_equal(ERR_INVALID_PARAMETER)


func test_recovery_keeps_last_good_backup() -> void:
	for amount: int in [10, 20, 30]:
		assert_int(store.save_slot(1, SaveData.new({"credits": amount}))).is_equal(OK)
	_write('{"schema_version":')
	assert_that(store.load_slot(1).campaign["credits"]).is_equal(20.0)
	assert_bool(store.recovered).is_true()
	assert_int(store.save_slot(1, SaveData.new({"credits": 40}))).is_equal(OK)
	_write("{}")
	assert_that(store.load_slot(1).campaign["credits"]).is_equal(20.0)


func test_future_version_blocks_fallback_and_overwrite() -> void:
	var data: SaveData = SaveData.new({"credits": 5})
	_write(data.encode(), "slot_1.bak.json")
	var future: String = '{"schema_version":99,"unknown":true}'
	_write(future)
	assert_object(store.load_slot(1)).is_null()
	assert_int(store.last_error).is_equal(ERR_UNAVAILABLE)
	assert_int(store.save_slot(1, data)).is_equal(ERR_UNAVAILABLE)
	assert_str(FileAccess.get_file_as_string(store.directory + "/slot_1.json")).is_equal(future)


func test_migrate_without_rewriting_original() -> void:
	var fixture: String = FileAccess.get_file_as_string("res://tests/fixtures/save/v1.json")
	_write(fixture)
	var data: SaveData = store.load_slot(1)
	assert_that(data.campaign["stars"]).is_equal({"M01": 2.0})
	assert_str(FileAccess.get_file_as_string(store.directory + "/slot_1.json")).is_equal(fixture)
	assert_int(store.save_slot(1, data)).is_equal(OK)
	assert_str(FileAccess.get_file_as_string(store.directory + "/slot_1.bak.json")).is_equal(
		fixture
	)
	assert_that(store.load_slot(1).campaign).is_equal(data.campaign)


func test_lossy_integer_does_not_replace_primary() -> void:
	assert_int(store.save_slot(1, SaveData.new({"credits": 5}))).is_equal(OK)
	var lossy: SaveData = SaveData.new({"levels": [9007199254740993]})
	assert_int(store.save_slot(1, lossy)).is_equal(ERR_INVALID_DATA)
	assert_bool(FileAccess.file_exists(store.directory + "/slot_1.json.tmp")).is_false()
	assert_that(store.load_slot(1).campaign["credits"]).is_equal(5.0)


func test_interrupted_write_and_missing_primary() -> void:
	_write(SaveData.new({"credits": 10}).encode(), "slot_1.bak.json")
	_write('{"schema_version":2,', "slot_1.json.tmp")
	assert_that(store.load_slot(1).campaign["credits"]).is_equal(10.0)
	assert_bool(store.recovered).is_true()
	assert_int(store.save_slot(1, SaveData.new({"credits": 15}))).is_equal(OK)
	assert_that(store.load_slot(1).campaign["credits"]).is_equal(15.0)
	assert_bool(store.recovered).is_false()
