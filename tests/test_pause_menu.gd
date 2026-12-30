extends SceneTree


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var scene := load("res://scenes/Main.tscn") as PackedScene
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	main.demo_mode = true
	main.item_mode_enabled = true
	main.start_round()
	await process_frame

	main._set_game_paused(true)
	if not main.paused or not main.pause_panel.visible:
		push_error("ESC pause menu did not open")
		quit(1)
		return
	main._on_pause_settings_button_pressed()
	if main.pause_panel.visible or not main.settings_panel.visible or not main.lobby_panel.visible:
		push_error("Pause settings did not reuse the settings panel")
		quit(1)
		return
	main._on_settings_back_pressed()
	if not main.paused or not main.pause_panel.visible or main.settings_panel.visible:
		push_error("Leaving pause settings did not return to the pause menu")
		quit(1)
		return
	main._on_resume_button_pressed()
	if main.paused or main.pause_panel.visible:
		push_error("Resume button did not continue the round")
		quit(1)
		return

	main._set_game_paused(true)
	main._on_return_menu_button_pressed()
	if (
		main.match_started
		or main.paused
		or not main.lobby_panel.visible
		or not main.course.spike_traps.is_empty()
	):
		push_error("Return to menu did not reset the round and obstacles")
		quit(1)
		return

	print("PAUSE_MENU_OK")
	await preload("res://tests/scene_cleanup.gd").close(main)
	quit(0)
