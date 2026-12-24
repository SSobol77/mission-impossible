# SPDX-License-Identifier: LicenseRef-Glaeron-Proprietary
## Placeholder combat HUD for the sandboxes (final HUD: docs/assets/14-ui.md, M3): lives, kills,
## HP, enemies left, difficulty, kill feed and the game-over banner. Read-only view of the
## `CombatSession` and `DogfightDirector` of the parent sandbox.
class_name CombatHud
extends CanvasLayer

var session: CombatSession
var director: DogfightDirector

@onready var _status: Label = $Status
@onready var _feed: Label = $KillFeed
@onready var _banner: Label = $Banner
@onready var _markers: ThreatMarkers = $Markers
@onready var _gunsight: HudGunsight = $Gunsight


func _ready() -> void:
	_banner.visible = false
	var sandbox: FlightSandbox = get_parent() as FlightSandbox
	if sandbox == null:
		return
	if sandbox.is_node_ready():
		_bind(sandbox)
	else:
		sandbox.ready.connect(_bind.bind(sandbox), CONNECT_ONE_SHOT)


func _bind(sandbox: FlightSandbox) -> void:
	session = sandbox.combat_session
	director = sandbox.get_node_or_null(^"DogfightDirector") as DogfightDirector
	session.game_over.connect(_on_game_over)
	session.player_died.connect(_on_player_died)
	session.player_respawned.connect(_on_player_respawned)
	_markers.player = sandbox.aircraft
	_markers.camera = sandbox.camera_rig.camera
	_gunsight.bind(sandbox.aircraft, sandbox.camera_rig.camera)
	if director != null:
		_markers.enemies = director.enemies


func _process(_delta: float) -> void:
	if session == null or session.player == null:
		return
	_status.text = status_text()
	_feed.text = feed_text()


func status_text() -> String:
	var hp: int = roundi(session.player.health.ratio() * 100.0)
	var text: String = tr("COMBAT_STATUS") % [session.lives_left, session.player_kills, hp]
	if director != null and director.config != null:
		text += "   " + tr("COMBAT_ENEMIES") % [director.enemies_alive(), director.enemies.size()]
		if not director.aa_guns.is_empty():
			text += "   " + tr("COMBAT_AA") % [director.aa_alive(), director.aa_guns.size()]
		text += "   %s" % tr("DIFFICULTY_" + Difficulty.name_of(director.config.difficulty))
	return text


func feed_text() -> String:
	var player_id: String = String(CombatSession.unit_id(session.player))
	var lines: PackedStringArray = PackedStringArray()
	for entry: String in session.kill_feed:
		lines.append(format_feed_line(entry, player_id))
	return "\n".join(lines)


## "killer>victim" → "killer ✕ victim", the player's id shown as "You".
static func format_feed_line(entry: String, player_id: String) -> String:
	var parts: PackedStringArray = entry.split(">", true, 1)
	if parts.size() != 2:
		return entry
	var you: String = TranslationServer.translate("COMBAT_YOU")
	var killer: String = you if parts[0] == player_id else parts[0]
	var victim: String = you if parts[1] == player_id else parts[1]
	return "%s ✕ %s" % [killer, victim]


func is_banner_visible() -> bool:
	return _banner.visible


func _on_player_died(_lives_left: int) -> void:
	if not session.is_game_over:
		_banner.text = tr("COMBAT_SHOT_DOWN")
		_banner.visible = true


func _on_player_respawned(_lives_left: int) -> void:
	_banner.visible = false


func _on_game_over() -> void:
	_banner.text = tr("COMBAT_GAME_OVER") % session.player_kills
	_banner.visible = true
