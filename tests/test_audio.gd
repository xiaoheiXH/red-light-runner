extends SceneTree


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var scene := load("res://scenes/Main.tscn") as PackedScene
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	if main.music_player == null or main.phase_warning_player == null:
		push_error("Audio players were not created")
		quit(1)
		return
	if not main.music_player.playing:
		push_error("Background music did not start")
		quit(1)
		return
	if not main.music_player.stream is AudioStreamMP3 or not main.music_player.stream.loop:
		push_error("Background music is not configured to loop")
		quit(1)
		return
	var beep_stream := main.phase_warning_player.stream as AudioStream
	var beep_duration: float = beep_stream.get_length()
	if beep_duration < 0.12 or beep_duration > 0.24:
		push_error("Single warning beep has unexpected length: %.3f" % beep_duration)
		quit(1)
		return
	if not main._phase_beep_due(0.8, 1.0, false):
		push_error("Warning beep is not due at 0.2 seconds before transition")
		quit(1)
		return
	if main._phase_beep_due(0.79, 1.0, false) or main._phase_beep_due(0.9, 1.0, true):
		push_error("Warning beep timing guard is incorrect")
		quit(1)
		return

	main.music_volume = 0.25
	main.effects_volume = 0.5
	main._apply_audio_volumes()
	if absf(main.music_player.volume_db - linear_to_db(0.25)) > 0.05:
		push_error("Music volume slider mapping is incorrect")
		quit(1)
		return
	if absf(main.phase_warning_player.volume_db - linear_to_db(0.5)) > 0.05:
		push_error("Effects volume slider mapping is incorrect")
		quit(1)
		return

	main.sfx.play("spring", -6.0)
	if not main.sfx.players.spring.playing or absf(main.sfx.players.spring.volume_db - (linear_to_db(.5) - 6.0)) > .05:
		push_error("Race effects are disconnected from the effects slider")
		quit(1)
		return
	print("AUDIO_OK beep=%.3fs" % beep_duration)
	await preload("res://tests/scene_cleanup.gd").close(main)
	quit(0)
