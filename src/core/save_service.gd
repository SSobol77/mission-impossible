# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name SlotStore
extends Node
## Synchronous single-writer storage. A failed load returns null and sets last_error.

var directory: String = "user://save"
var last_error: Error = OK
var recovered: bool = false


func load_slot(slot: int) -> SaveData:
	recovered = false
	if slot < 1 or slot > 3:
		last_error = ERR_INVALID_PARAMETER
		return null
	var base: String = directory.path_join("slot_%d" % slot)
	var data: SaveData = _read(base + ".json")
	if last_error in [ERR_FILE_CORRUPT, ERR_FILE_NOT_FOUND]:
		var cause: Error = last_error
		data = _read(base + ".bak.json")
		recovered = data != null
		if last_error == ERR_FILE_NOT_FOUND:
			last_error = cause
	return data


func save_slot(slot: int, data: SaveData) -> Error:
	recovered = false
	last_error = _save(slot, data)
	return last_error


func _save(slot: int, data: SaveData) -> Error:
	if slot < 1 or slot > 3 or data == null or data.campaign.is_empty():
		return ERR_INVALID_PARAMETER
	var err: Error = DirAccess.make_dir_recursive_absolute(directory)
	if err != OK:
		return err
	var base: String = directory.path_join("slot_%d" % slot)
	var primary: String = base + ".json"
	var backup: String = base + ".bak.json"
	# Never overwrite a newer schema, even when it is in the backup.
	var previous: SaveData = _read(primary)
	if last_error not in [OK, ERR_FILE_NOT_FOUND, ERR_FILE_CORRUPT]:
		return last_error
	_read(backup)
	if last_error not in [OK, ERR_FILE_NOT_FOUND, ERR_FILE_CORRUPT]:
		return last_error
	err = _stage(primary, data)
	if err == OK and previous != null:
		# Keep the original in place until the backup is fully published.
		err = DirAccess.copy_absolute(primary, backup + ".tmp")
		if err == OK:
			err = DirAccess.rename_absolute(backup + ".tmp", backup)
	if err == OK:
		err = DirAccess.rename_absolute(primary + ".tmp", primary)
	for path: String in [primary + ".tmp", backup + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	last_error = err
	return err


func _stage(path: String, data: SaveData) -> Error:
	var file: FileAccess = FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written: bool = file.store_string(data.encode())
	file.flush()
	var err: Error = file.get_error()
	file.close()
	if not written or err != OK:
		return ERR_FILE_CANT_WRITE
	var check: SaveData = _read(path + ".tmp")
	if check == null or not _matches(data.campaign, check.campaign):
		return ERR_INVALID_DATA
	return OK


func _read(path: String) -> SaveData:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = FileAccess.get_open_error()
		if not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path):
			last_error = ERR_FILE_NOT_FOUND
		return null
	var parser: JSON = JSON.new()
	last_error = ERR_FILE_CORRUPT
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		return null
	var document: Dictionary = parser.data
	return _decode(document)


func _decode(document: Dictionary) -> SaveData:
	var version: Variant = document.get("schema_version")
	if typeof(version) not in [TYPE_INT, TYPE_FLOAT]:
		return null
	if version > SaveData.VERSION:
		last_error = ERR_UNAVAILABLE
		return null
	if version == 1:
		document = SaveData.migrate_v1_to_v2(document)
	if document.get("schema_version") != SaveData.VERSION or not document.get("campaign") is Dictionary:
		return null
	var state: Dictionary = document["campaign"]
	if state.is_empty():
		return null
	last_error = OK
	return SaveData.new(state)


# JSON parses every number as a float. Compare leaves numerically, not by container type.
func _matches(source: Variant, decoded: Variant) -> bool:
	if source is Dictionary and decoded is Dictionary:
		var original: Dictionary = source
		var actual: Dictionary = decoded
		return _matches_map(original, actual)
	if source is Array and decoded is Array:
		var original: Array = source
		var actual: Array = decoded
		return _matches_array(original, actual)
	if source is int and decoded is float:
		var number: float = decoded
		return source == int(number)
	return typeof(source) == typeof(decoded) and source == decoded


func _matches_map(source: Dictionary, decoded: Dictionary) -> bool:
	if source.size() != decoded.size():
		return false
	for key: Variant in source:
		if not decoded.has(key) or not _matches(source[key], decoded[key]):
			return false
	return true


func _matches_array(source: Array, decoded: Array) -> bool:
	if source.size() != decoded.size():
		return false
	for index: int in source.size():
		if not _matches(source[index], decoded[index]):
			return false
	return true
