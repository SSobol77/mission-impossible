# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
class_name CinematicDef
extends Resource
## Real-time cinematic (M7-11, docs/assets/12-vfx-animation-video.md §6): a generated mission map, a
## weather preset and a music track, camera shots, moving actors, effects and localised subtitle
## lines. `CinematicPlayer` turns it into one AnimationPlayer animation. Files:
## `content/cinematics/<id>.tres` (ids in `CinematicSchedule`).

@export var id: StringName = &""
@export var title_key: StringName = &""
@export var map_scene: PackedScene
@export var weather: WeatherDef
## Null: the music keeps playing what it played before.
@export var music: MusicTrackDef
@export_range(5.0, 180.0, 0.5, "suffix:s") var length_s: float = 20.0
@export var shots: Array[CinematicShotDef] = []
@export var actors: Array[CinematicActorDef] = []
@export var lines: Array[CinematicLineDef] = []
@export var events: Array[CinematicEventDef] = []


## Shot that is on screen at `time` (the last one that started), or null before the first shot.
func shot_at(time: float) -> CinematicShotDef:
	var out: CinematicShotDef = null
	for shot: CinematicShotDef in shots:
		if shot.start_s <= time + 0.0001:
			out = shot
	return out


## Every marker id the cinematic refers to (shots, actor paths and lanes, events).
func referenced_markers() -> Array[StringName]:
	var out: Array[StringName] = []
	for shot: CinematicShotDef in shots:
		for id: StringName in shot.markers():
			if not out.has(id):
				out.append(id)
	for actor: CinematicActorDef in actors:
		var ids: Array[StringName] = actor.markers.duplicate()
		if actor.lane != &"":
			ids.append(actor.lane)
		for id: StringName in ids:
			if id != &"" and not out.has(id):
				out.append(id)
	for event: CinematicEventDef in events:
		if event.marker != &"" and not out.has(event.marker):
			out.append(event.marker)
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = []
	if id == &"":
		errors.append("CinematicDef: id is empty")
	if map_scene == null:
		errors.append("CinematicDef %s: map_scene is missing" % id)
	if shots.is_empty():
		errors.append("CinematicDef %s: no shots" % id)
	elif shots[0].start_s > 0.0:
		errors.append("CinematicDef %s: the first shot must start at 0 s" % id)
	var last_start: float = -1.0
	for shot: CinematicShotDef in shots:
		if shot.start_s < last_start:
			errors.append("CinematicDef %s: shots must be in start order" % id)
		last_start = shot.start_s
		if shot.end_s() > length_s + 0.01:
			errors.append("CinematicDef %s: a shot ends after length_s" % id)
	if not shots.is_empty() and shots[-1].end_s() < length_s - 0.01:
		errors.append("CinematicDef %s: the last shot ends before length_s" % id)
	for actor: CinematicActorDef in actors:
		for error: String in actor.validate():
			errors.append("CinematicDef %s: %s" % [id, error])
		if actor.end_s() > length_s + 0.01:
			errors.append("CinematicDef %s: an actor moves after length_s" % id)
	for line: CinematicLineDef in lines:
		if line.text_key == &"":
			errors.append("CinematicDef %s: a line has no text_key" % id)
		if line.end_s() > length_s + 0.01:
			errors.append("CinematicDef %s: a line ends after length_s" % id)
	var effects: Array[StringName] = []
	for effect: FxEffect in FxCatalog.all():
		effects.append(effect.id)
	for event: CinematicEventDef in events:
		if not effects.has(event.effect):
			errors.append("CinematicDef %s: unknown effect %s" % [id, event.effect])
		if event.time_s > length_s:
			errors.append("CinematicDef %s: an event is after length_s" % id)
	if map_scene != null:
		var known: Array[StringName] = MapMarkers.ids_in_packed_scene(map_scene)
		for marker: StringName in referenced_markers():
			if not known.has(marker):
				errors.append("CinematicDef %s: map has no marker %s" % [id, marker])
	return errors
