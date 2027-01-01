extends SceneTree


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	var previous_msaa := root.msaa_3d
	root.add_child(main)
	main.set_process(false)
	var preview = main.preview
	if not preview.camera.current or main.runners_root.visible or main.phase_panel.is_visible_in_tree():
		push_error("Lobby must show only the preview camera, actors and menu")
		quit(1)
		return

	var start_z: float = preview.actors[0].position.z
	for step in 40:
		preview.advance(0.1)
	if main.home.active_lamp != 1 or preview.actors[0].position.z >= start_z:
		push_error("Green should move the actors, followed by the yellow cue")
		quit(1)
		return
	for step in 15:
		preview.advance(0.1)
	if main.home.active_lamp != 1 or not is_equal_approx(preview.RED_START - preview.GREEN_END, 2.3):
		push_error("Lobby yellow must last 2.3 seconds")
		quit(1)
		return
	for step in 10:
		preview.advance(0.1)
	var stopped_z: float = preview.actors[0].position.z
	preview.advance(0.1)
	if main.home.active_lamp != 0 or not is_equal_approx(preview.actors[0].position.z, stopped_z):
		push_error("Preview actor did not stop on red")
		quit(1)
		return

	for step in 86:
		preview.advance(0.1)
	if not preview.actors[2].eliminated or not main.home.foul:
		push_error("The second red should demonstrate a foul")
		quit(1)
		return
	if (main.match_started or main.round_elapsed != 0.0 or main.light_phase != "ready"
			or not main.participants.is_empty() or not main.start_button.disabled
			or main.runners[2].eliminated or main.runners[0].position.z != main.course.START_Z):
		push_error("The preview modified the actual game")
		quit(1)
		return

	main._handle_telemetry({"phoneId": "test", "phoneName": "测试玩家"})
	main._handle_player_ready({"phoneId": "test", "ready": true})
	main._update_hud()
	if main.start_button.disabled or main.home.ready_count != 1:
		push_error("A phone must be able to join and get ready during the preview")
		quit(1)
		return
	main.start_round()
	if (not main.camera.current or not main.runners_root.visible or preview.visible
			or preview.doll.transform != preview.original_doll or root.msaa_3d != previous_msaa
			or main.participants != [0] or not main.course.phase_label.visible):
		push_error("Starting a match must restore the original camera, roster and course")
		quit(1)
		return
	main._return_to_menu()
	if not preview.camera.current or main.home.foul or preview.actors[2].eliminated:
		push_error("Returning to the lobby should restart the demonstration")
		quit(1)
		return
	for step in 174:
		preview.advance(0.1)
	if (main.home.foul or not preview.actors[2].shatter_fragments.is_empty()
			or main.home.ready_count != 1 or main.home.active_lamp != 2):
		push_error("Looping must clear preview debris and preserve the ready player")
		quit(1)
		return
	await preload("res://tests/scene_cleanup.gd").close(main)
	print("LOBBY_PREVIEW_OK")
	quit(0)
