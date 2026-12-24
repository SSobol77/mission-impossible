# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Icon contact sheet (M3-12): rasterises every SVG of icon set v1 at a given size, in colour and in
## greyscale, on the HUD panel colour, and writes a PNG for review (legibility at 32 dp; ally vs
## enemy distinguishable without colour).
## Run: godot --headless --path . -s tools/icon_sheet.gd -- --size 32 --out /tmp/icons_32.png
extends SceneTree

const ICON_DIR: String = "res://assets/ui/icons"
const PANEL: Color = Color(0.0549, 0.0902, 0.149, 1.0)
const COLUMNS: int = 12


func _initialize() -> void:
	var size: int = 32
	var out: String = "user://icon_sheet.png"
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for i: int in args.size():
		if args[i] == "--size" and i + 1 < args.size():
			size = args[i + 1].to_int()
		elif args[i] == "--out" and i + 1 < args.size():
			out = args[i + 1]
	var names: PackedStringArray = IconSet.all_icon_names()
	var cell: int = size + size / 4
	var rows: int = ceili(names.size() / float(COLUMNS))
	var sheet: Image = Image.create_empty(COLUMNS * cell * 2 + cell, rows * cell, false, Image.FORMAT_RGBA8)
	sheet.fill(PANEL)
	for i: int in names.size():
		var icon: Image = IconSet.rasterize(names[i], size)
		var at: Vector2i = Vector2i((i % COLUMNS) * cell, (i / COLUMNS) * cell) + Vector2i(size / 8, size / 8)
		sheet.blend_rect(icon, Rect2i(Vector2i.ZERO, icon.get_size()), at)
		var grey: Image = IconSet.greyscale(icon)
		sheet.blend_rect(grey, Rect2i(Vector2i.ZERO, grey.get_size()), at + Vector2i(COLUMNS * cell + cell, 0))
	var err: Error = sheet.save_png(out)
	print("icon sheet: %d icons at %d px -> %s (%s)" % [names.size(), size, out, error_string(err)])
	quit(0 if err == OK else 1)
