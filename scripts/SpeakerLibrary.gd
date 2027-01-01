extends RefCounted

# Keep the next track ready off the main thread. Only one prepared song is retained.
var folder: String
var decoder: String
var fallback: AudioStreamMP3
var prepared: AudioStreamMP3
var worker := Thread.new()
var last_path := ""
var chosen_path := ""
var catalog := ""
var rng := RandomNumberGenerator.new()


func setup(base_dir: String) -> void:
	folder = base_dir.path_join("音响歌单")
	decoder = base_dir.path_join("local-audio/ffmpeg.exe")
	var default_path := base_dir.path_join("local-audio/speaker-default.mp3")
	if FileAccess.file_exists(default_path):
		fallback = AudioStreamMP3.load_from_file(default_path)
		if fallback != null:
			fallback.loop = true
	rng.randomize()
	refresh()


func _decode(path: String) -> AudioStreamMP3:
	if path.get_extension().to_lower() == "mp3":
		return AudioStreamMP3.load_from_file(path)
	# Decode just the portion that can play during the 30-second effect.
	var file := "user://speaker-%d-%d.mp3" % [OS.get_process_id(), Time.get_ticks_usec()]
	var temp := ProjectSettings.globalize_path(file)
	var args := PackedStringArray(["-nostdin", "-n", "-v", "error", "-protocol_whitelist", "file",
		"-f", "flac", "-i", path, "-t", "30", "-map", "0:a:0", "-map_metadata", "-1",
		"-vn", "-ar", "48000", "-ac", "2", "-c:a", "libmp3lame", "-b:a", "224k", temp])
	var binary := decoder if FileAccess.file_exists(decoder) else "ffmpeg"
	var result := OS.execute(binary, args, [], true, false)
	var clip: AudioStreamMP3
	if result == 0 and FileAccess.file_exists(file):
		clip = AudioStreamMP3.load_from_file(temp)
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(temp)
	return clip


func _prepare(paths: Array[String]) -> Dictionary:
	for path in paths:
		var clip := _decode(path)
		if clip != null and clip.get_length() > 0:
			clip.loop = true
			return {"path": path, "clip": clip}
	return {}


func poll() -> void:
	if worker.is_started() and not worker.is_alive():
		var result: Dictionary = worker.wait_to_finish()
		prepared = result.get("clip")
		chosen_path = result.get("path", "")


func refresh(advance := false) -> void:
	poll()
	if worker.is_started():
		return
	var paths: Array[String] = []
	var signature := ""
	if DirAccess.dir_exists_absolute(folder):
		for entry in DirAccess.get_files_at(folder):
			if entry.get_extension().to_lower() not in ["mp3", "flac"]:
				continue
			var path := folder.path_join(entry)
			signature += path + str(FileAccess.get_modified_time(path))
			paths.append(path)
	if signature == catalog and not advance:
		return
	catalog = signature
	if paths.is_empty():
		prepared = null
		chosen_path = ""
		return
	if paths.size() == 1 and paths[0] == chosen_path and advance:
		return
	var choices := paths.duplicate()
	if choices.size() > 1:
		choices.erase(last_path)
	var pick: String = choices[rng.randi_range(0, choices.size() - 1)]
	paths.erase(pick)
	paths.push_front(pick)
	worker.start(_prepare.bind(paths))


func take() -> AudioStreamMP3:
	poll()
	var clip := prepared if prepared != null else fallback
	last_path = chosen_path
	refresh(true)
	return clip


func close() -> void:
	if worker.is_started():
		worker.wait_to_finish()
