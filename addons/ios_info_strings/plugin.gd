# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Registers the exporter that ships translated Info.plist texts on iOS (M9-07).
@tool
extends EditorPlugin

const InfoStringsExport: GDScript = preload("info_strings_export.gd")

var _exporter: EditorExportPlugin


func _enter_tree() -> void:
	_exporter = InfoStringsExport.new()
	add_export_plugin(_exporter)


func _exit_tree() -> void:
	remove_export_plugin(_exporter)
	_exporter = null
