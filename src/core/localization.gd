# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name Localization
extends RefCounted
## Data-driven UI languages (M7-08). Every `res://i18n/<tag>.json` file is one language:
## `{"locale": "<BCP 47 tag>", "name": "<native name>", "strings": {"KEY": "text", ...}}`.
## Adding a language means adding one JSON file: the picker, Settings and validation read the list
## from here, no code change. English (`en`) is the reference and the fallback for missing keys.

const DEFAULT_DIR: String = "res://i18n"
const REFERENCE_TAG: String = "en"
## Chinese regions that use Traditional script; they do not fall back to Simplified Chinese.
const HANT_REGIONS: PackedStringArray = ["TW", "HK", "MO"]

## Loaded languages by tag, in display order (reference first, then by tag).
static var _tags: PackedStringArray = []
static var _names: Dictionary[String, String] = {}
static var _translations: Dictionary[String, Translation] = {}
static var _loaded_dir: String = ""
## Directory of the texts laid over the languages (`cover`), "" for none, and the texts they replaced by tag.
static var _cover_dir: String = ""
static var _covered: Dictionary[String, Dictionary] = {}


## Parses one language file. Returns {} and pushes an error when the file is not a valid language.
static func parse_file(path: String) -> Dictionary:
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Localization: cannot read %s" % path)
		return {}
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_error("Localization: %s is not a JSON object" % path)
		return {}
	var root: Dictionary = data
	var tag: Variant = root.get("locale")
	var display: Variant = root.get("name")
	var strings: Variant = root.get("strings")
	if not tag is String or not display is String or not strings is Dictionary:
		push_error("Localization: %s needs string 'locale', string 'name' and object 'strings'" % path)
		return {}
	if str(tag) != path.get_file().get_basename():
		push_error("Localization: %s declares locale '%s' (must match the file name)" % [path, tag])
		return {}
	return root


## Godot locale code for a BCP 47 tag: `zh-Hans` -> `zh_Hans`, `pt-BR` -> `pt_BR`.
static func godot_locale(tag: String) -> String:
	return tag.replace("-", "_")


## Loads every language file of `dir` and registers it with the TranslationServer. Idempotent for
## the same directory; a different directory (tests) replaces the previous set.
static func ensure_loaded(dir: String = DEFAULT_DIR) -> void:
	if _loaded_dir == dir:
		return
	unload()
	var files: PackedStringArray = DirAccess.get_files_at(dir)
	var found: PackedStringArray = []
	for file: String in files:
		if file.get_extension() == "json":
			found.append(file)
	found.sort()
	var reference: Dictionary = {}
	var parsed: Array[Dictionary] = []
	for file: String in found:
		var root: Dictionary = parse_file(dir.path_join(file))
		if root.is_empty():
			continue
		parsed.append(root)
		if str(root["locale"]) == REFERENCE_TAG:
			reference = root["strings"]
	for root: Dictionary in parsed:
		var tag: String = root["locale"]
		var strings: Dictionary = root["strings"]
		var translation: Translation = Translation.new()
		translation.locale = godot_locale(tag)
		# Keys missing in a language fall back to English text, never to the raw key.
		for key: Variant in reference:
			if not strings.has(key):
				translation.add_message(StringName(str(key)), str(reference[key]))
		for key: Variant in strings:
			translation.add_message(StringName(str(key)), str(strings[key]))
		TranslationServer.add_translation(translation)
		_translations[tag] = translation
		_names[tag] = str(root["name"])
		_tags.append(tag)
	_tags.sort()
	if REFERENCE_TAG in _tags:
		_tags.remove_at(_tags.find(REFERENCE_TAG))
		_tags.insert(0, REFERENCE_TAG)
	_loaded_dir = dir


## Raw `strings` of one language file (key -> text); {} when the file is missing or invalid.
static func strings_of(tag: String, dir: String = DEFAULT_DIR) -> Dictionary:
	var path: String = dir.path_join(tag + ".json")
	if not FileAccess.file_exists(path):
		return {}
	var root: Dictionary = parse_file(path)
	return root.get("strings", {})


## Loads the shipped languages unless a set (shipped or a test directory) is already loaded.
static func _ensure_any() -> void:
	if _loaded_dir.is_empty():
		ensure_loaded()


## Removes the loaded translations from the TranslationServer (tests).
static func unload() -> void:
	for tag: String in _translations:
		TranslationServer.remove_translation(_translations[tag])
	_translations.clear()
	_names.clear()
	_tags = []
	_loaded_dir = ""
	_cover_dir = ""
	_covered.clear()


## Lays the texts of `<dir>/<tag>.json` over the languages until `cover` is called with another directory;
## "" brings the normal texts back. Texts that are already on screen stay until they are built again.
static func cover(dir: String) -> void:
	_ensure_any()
	if dir == _cover_dir:
		return
	for tag: String in _covered:
		_put(tag, _covered[tag])
	_covered.clear()
	_cover_dir = dir
	if dir.is_empty():
		return
	for tag: String in _tags:
		var texts: Dictionary = strings_of(tag, dir)
		var before: Dictionary = {}
		for key: Variant in texts:
			before[key] = str(_translations[tag].get_message(StringName(str(key))))
		_put(tag, texts)
		_covered[tag] = before


static func _put(tag: String, texts: Dictionary) -> void:
	for key: Variant in texts:
		_translations[tag].add_message(StringName(str(key)), str(texts[key]))


## Language tags in display order, reference language first.
static func locales() -> PackedStringArray:
	_ensure_any()
	return _tags.duplicate()


## Native name of a language ("Polski", "Русский"); the tag itself when unknown.
static func display_name(tag: String) -> String:
	_ensure_any()
	return _names.get(tag, tag)


static func has_locale(tag: String) -> bool:
	_ensure_any()
	return tag in _tags


## Language tag for a `general/language` setting: an explicit loaded tag wins, `auto` follows the
## OS locale (exact tag, then same language with a compatible script), else English.
static func resolve(value: StringName, os_locale: String = OS.get_locale()) -> String:
	_ensure_any()
	var wanted: String = str(value)
	if wanted in _tags:
		return wanted
	return match_os_locale(os_locale, _tags)


## Best tag of `tags` for an OS locale such as `pl_PL`, `zh_CN`, `zh_Hant_TW` or `pt-BR`.
static func match_os_locale(os_locale: String, tags: PackedStringArray) -> String:
	var fallback: String = REFERENCE_TAG if REFERENCE_TAG in tags else (tags[0] if not tags.is_empty() else "")
	var parts: PackedStringArray = os_locale.replace("-", "_").split("_", false)
	if parts.is_empty():
		return fallback
	var language: String = parts[0].to_lower()
	var script: String = ""
	var region: String = ""
	for i: int in range(1, parts.size()):
		var part: String = parts[i]
		if part.length() == 4:
			script = part.capitalize()
		elif part.length() in [2, 3] and region.is_empty():
			region = part.to_upper()
	if language == "zh" and script.is_empty():
		script = "Hant" if region in HANT_REGIONS else "Hans"
	var full: String = language
	if not script.is_empty():
		full += "-" + script
	if not region.is_empty() and (language + "-" + region) in tags:
		return language + "-" + region
	if full in tags:
		return full
	if script.is_empty() and language in tags:
		return language
	# Same language, any script/region variant, only when the script does not conflict.
	for tag: String in tags:
		var tag_parts: PackedStringArray = tag.split("-")
		if tag_parts[0] != language:
			continue
		var tag_script: String = ""
		for p: String in tag_parts.slice(1):
			if p.length() == 4:
				tag_script = p
		if script.is_empty() or tag_script.is_empty() or tag_script == script:
			return tag
	return fallback
