extends RefCounted


static func close(main: Node) -> void:
	var tree := main.get_tree()
	var pending: Array[WeakRef] = []
	# Audio mixing runs on a separate clock. Wait for the actual playbacks
	# to be released, even when loading the scene made the first frame long.
	for player: AudioStreamPlayer in main.find_children("*", "AudioStreamPlayer", true, false):
		if player.playing:
			pending.append(weakref(player.get_stream_playback()))
			player.stop()
	main.queue_free()
	await tree.process_frame
	var deadline := Time.get_ticks_msec() + 1500
	for playback in pending:
		while playback.get_ref() != null:
			if Time.get_ticks_msec() >= deadline:
				push_error("Audio playback was not released after closing the scene")
				return
			await tree.process_frame
