# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## What a device tells the other one about itself: build, duel data and a call sign from a fixed
## list (docs/12-multiplayer.md §4). Nothing here comes from the player or the device.
class_name DuelIdentity
extends RefCounted

## Sent as an index. Append only: a removed or moved name would show wrong on the peer.
const CALL_SIGNS: Array[String] = [
	"Falcon",
	"Viper",
	"Comet",
	"Raven",
	"Badger",
	"Condor",
	"Lynx",
	"Thunder",
	"Osprey",
	"Nomad",
	"Saber",
	"Mustang",
	"Hawk",
	"Phoenix",
	"Drifter",
	"Cobra",
	"Tempest",
	"Wolf",
	"Kestrel",
	"Rocket",
	"Bandit",
	"Heron",
	"Maverick",
	"Jaguar"
]


static func random_call_sign() -> int:
	return Crypto.new().generate_random_bytes(4).decode_u32(0) % CALL_SIGNS.size()


## Name of a received index; an unknown one (newer build) wraps around instead of failing.
static func call_sign_name(index: int) -> String:
	return CALL_SIGNS[posmod(index, CALL_SIGNS.size())]


static func hello(def: DuelDef, call_sign: int, options: int) -> NetMessage.Hello:
	var out: NetMessage.Hello = NetMessage.Hello.new()
	out.build_id = build_id()
	out.content_hash = content_hash(def)
	out.call_sign = call_sign
	out.options = options
	return out


static func build_id() -> int:
	var version: String = str(ProjectSettings.get_setting("application/config/version", ""))
	return _short_hash(version.to_utf8_buffer())


## Hash of every value that the duel definition reaches. It hashes loaded values, not files: an
## export stores the same resources in another format.
static func content_hash(def: DuelDef) -> int:
	var parts: PackedStringArray = PackedStringArray()
	_collect(def, "", parts)
	return _short_hash("\n".join(parts).to_utf8_buffer())


## Depth-first walk in property order. Data resources (with a script) are read value by value; for
## engine resources (scenes, textures, sounds) the path identifies the file, the build id its content.
static func _collect(value: Variant, path: String, parts: PackedStringArray) -> void:
	if value is Resource:
		var resource: Resource = value
		if resource.get_script() == null:
			parts.append("%s=%s:%s" % [path, resource.get_class(), resource.resource_path.get_slice("::", 0)])
			return
		for property: Dictionary in resource.get_property_list():
			var usage: int = property["usage"]
			if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
				var name: String = property["name"]
				_collect(resource.get(name), "%s/%s" % [path, name], parts)
	elif value is Array:
		var items: Array = value
		for i: int in items.size():
			_collect(items[i], "%s[%d]" % [path, i], parts)
	elif value is Dictionary:
		var table: Dictionary = value
		for key: Variant in table:
			_collect(table[key], "%s{%s}" % [path, var_to_str(key)], parts)
	else:
		parts.append("%s=%s" % [path, var_to_str(value)])


static func _short_hash(bytes: PackedByteArray) -> int:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish().decode_u32(0)
