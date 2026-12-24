# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Copies packaging/ios/<language>.lproj into the iOS app bundle. iOS reads the text of the Local
## Network prompt from there in the device language; Godot itself writes such folders only for the
## permissions it knows and only when the project uses imported translations. English has no folder:
## the Xcode template brings its own en.lproj, and iOS then falls back to the text in Info.plist.
@tool
extends EditorExportPlugin

const SOURCE_DIR: String = "res://packaging/ios"


func _get_name() -> String:
	return "IosInfoStrings"


func _export_begin(features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	if not features.has("ios"):
		return
	for folder: String in DirAccess.get_directories_at(SOURCE_DIR):
		if folder.ends_with(".lproj"):
			add_apple_embedded_platform_bundle_file(SOURCE_DIR.path_join(folder))
