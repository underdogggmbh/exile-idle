extends Node
## A few short, quiet sounds for the moments that matter while your eyes are on PoE2:
## an item arrived, nothing was copied, a warband is back, a level up. No music, no loops.
## Volume and mute live in Settings. Available as "Sfx".

## id: [file, volume in dB (evens out the files), priority when several fire at once, pitch (optional)]
const SOUNDS := {
	"item": ["res://assets/kenney/interface-sounds/confirmation_001.ogg", -5.0, 1],
	"upgrade": ["res://assets/kenney/interface-sounds/confirmation_002.ogg", -2.0, 2],
	"miss": ["res://assets/kenney/interface-sounds/question_004.ogg", -7.0, 1],
	# Raiders on their way: two soft falling bells, unlike any other sound in the game.
	"warn": ["res://assets/sounds/raid_warning.ogg", 0.0, 5],
	"level": ["res://assets/kenney/music-jingles/jingles_STEEL10.ogg", -6.0, 3],
	"loss": ["res://assets/kenney/music-jingles/jingles_PIZZA01.ogg", -6.0, 4],
	"win": ["res://assets/kenney/music-jingles/jingles_PIZZA02.ogg", -5.0, 4],
	# Something finished (a building, scouts, a healed fighter): a short soft two-note chime.
	"done": ["res://assets/sounds/done_chime.ogg", -8.0, 2],
	# Bad news that needs you (hunger, a fighter left, a skill stopped): the raid bell, lower and quieter.
	"bad": ["res://assets/sounds/raid_warning.ogg", -7.0, 4, 0.72],
}
## Which news kinds make a sound.
## Families: an item answer (item, upgrade), something finished (done), a fight (win, loss), growth (level),
## danger (warn for raiders, bad for other trouble). Each has a visual twin on screen.
## A healed fighter and scouts coming back stay silent: the status strip shows them, nothing is urgent.
const NEWS_SOUNDS := {
	"item": "item", "upgrade": "upgrade", "level": "level", "win": "win", "loss": "loss", "built": "done", "keep": "level",
	"raid": "warn", "bad": "bad",
}
## After a sound, others wait this long, so a burst of news is one sound, not a pile.
const QUIET_AFTER := 1.2
## PoE2's sound comes first: news that comes from time passing (a win, a level, something finished) sounds at
## most once per this many seconds per family. Item answers, raiders and trouble always sound.
const FAMILY_GAP := 300.0
const FAMILIES := {"win": "fight", "level": "growth", "keep": "growth", "built": "done"}

var _players := {}
var _wanted := ""
var _last_played := -INF
var _family_played := {}


func _ready() -> void:
	for id in SOUNDS:
		var player := AudioStreamPlayer.new()
		player.stream = load(SOUNDS[id][0])
		player.volume_db = SOUNDS[id][1]
		if SOUNDS[id].size() > 3:
			player.pitch_scale = SOUNDS[id][3]
		add_child(player)
		_players[id] = player
	_apply_volume()
	Settings.sound_changed.connect(_apply_volume)
	Stronghold.news_added.connect(func(entry: Dictionary) -> void:
		# In co-op an item answers only on the PC whose player pressed Ctrl+B.
		if entry.kind in ["item", "upgrade"] and str(entry.get("by", Stronghold.local_player)) != Stronghold.local_player:
			return
		# Routine news (a warband that keeps going won again) stays silent.
		if not NEWS_SOUNDS.has(entry.kind) or entry.get("quiet", false):
			return
		var family: String = FAMILIES.get(entry.kind, "")
		var now := Time.get_ticks_msec() / 1000.0
		if family != "":
			if now - float(_family_played.get(family, -INF)) < FAMILY_GAP:
				return
			_family_played[family] = now
		play(NEWS_SOUNDS[entry.kind]))
	ItemBridge.item_missed.connect(play.bind("miss"))


## Asks for a sound. Of everything asked in the same frame, the most important one plays.
func play(id: String) -> void:
	if Stronghold.catching_up or not _players.has(id):
		return
	if _wanted == "" or SOUNDS[id][2] > SOUNDS[_wanted][2]:
		_wanted = id
	_flush.call_deferred()


## For the settings: lets the player hear the volume they picked.
func preview() -> void:
	_last_played = -INF
	play("item")


func _flush() -> void:
	if _wanted == "":
		return
	var id := _wanted
	_wanted = ""
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_played < QUIET_AFTER:
		return
	_last_played = now
	_players[id].play()


func _apply_volume() -> void:
	AudioServer.set_bus_mute(0, Settings.muted or Settings.volume <= 0.0)
	if Settings.volume > 0.0:
		AudioServer.set_bus_volume_linear(0, Settings.volume)
