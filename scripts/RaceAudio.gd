extends Node

# Guard the original pre-light beep from repeated impacts on the same frame.
const CLIPS := {
	"click": preload("res://assets/audio/toy_click.wav"),
	"cheer": preload("res://assets/audio/finish_cheer.wav"),
	"break": preload("res://assets/audio/toy_break.wav"),
	"spring": preload("res://assets/audio/spring.wav"),
	"wood": preload("res://assets/audio/barrel_roll.wav"),
}
var players := {}
var level := 0.8
var last_played := {}


func _ready() -> void:
	for cue in ["click", "cheer", "break", "spring", "wood", "stomp", "barrel"]:
		var player := AudioStreamPlayer.new()
		player.stream = CLIPS.get(cue, CLIPS.wood)
		if cue == "barrel":
			var rumble := CLIPS.wood.duplicate() as AudioStreamWAV
			rumble.loop_mode = AudioStreamWAV.LOOP_FORWARD
			rumble.loop_end = roundi(rumble.get_length() * rumble.mix_rate)
			player.stream = rumble
		players[cue] = player
		add_child(player)


func set_level(value: float) -> void:
	level = value
	for player in players.values():
		player.volume_db = _gain(player.get_meta("gain", 0.0))


func _gain(db: float) -> float:
	return linear_to_db(level) + db if level > 0.0 else -80.0


func play(cue: String, db := -6.0, pitch := 1.0) -> void:
	var now := Time.get_ticks_msec()
	if now - int(last_played.get(cue, -1000)) < 55:
		return
	last_played[cue] = now
	var player := players[cue] as AudioStreamPlayer
	player.pitch_scale = pitch
	player.set_meta("gain", db)
	player.volume_db = _gain(db)
	player.play()


func set_paused(value: bool) -> void:
	for cue in ["stomp", "spring", "wood", "barrel", "break"]:
		players[cue].stream_paused = value


func stop_all() -> void:
	for player in players.values():
		player.stop()
		player.stream_paused = false
	last_played.clear()
