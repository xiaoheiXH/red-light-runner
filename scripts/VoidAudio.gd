extends AudioStreamPlayer

# Own the two temporary music channels together. A void clip takes priority
# over the speaker, which in turn takes priority over the looping score.
var background: AudioStreamPlayer
var active := false
var speaker := AudioStreamPlayer.new()
var playlist := preload("res://scripts/SpeakerLibrary.gd").new()
var broadcasting := false
var paused := false
var frozen := false


func setup(player: AudioStreamPlayer) -> void:
	background = player
	speaker.name = "CarriedSpeaker"
	add_child(speaker)
	var base := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	var file := base.path_join("local-audio/void.mp3")
	if FileAccess.file_exists(file):
		stream = AudioStreamMP3.load_from_file(file)
	playlist.setup(base)


func _exit_tree() -> void:
	playlist.close()


func mix_channels() -> void:
	background.stream_paused = active or broadcasting
	volume_db = background.volume_db
	stream_paused = active and paused
	speaker.volume_db = -80.0 if active else background.volume_db
	speaker.stream_paused = broadcasting and (paused or frozen)


func start() -> void:
	if stream == null:
		return
	active = true
	play()
	mix_channels()


func end_effect() -> void:
	if active:
		stop()
		active = false
		mix_channels()


func start_speaker() -> void:
	speaker.stop()
	speaker.stream = playlist.take()
	broadcasting = true
	if speaker.stream != null:
		speaker.play()
	mix_channels()


func end_speaker() -> void:
	if broadcasting:
		speaker.stop()
		speaker.stream = null
		broadcasting = false
		mix_channels()


func reset() -> void:
	paused = false
	frozen = false
	end_effect()
	end_speaker()
	playlist.refresh()
