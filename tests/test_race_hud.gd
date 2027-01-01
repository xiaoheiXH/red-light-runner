extends SceneTree


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	main.item_mode_enabled = true
	for i in 2:
		main._handle_telemetry({"phoneId": str(i), "phoneName": "选手%d" % i})
		main._handle_player_ready({"phoneId": str(i), "ready": true})
	main.start_round()
	var hud = main.game_backdrop
	var atlas_size := Vector2(hud.ICON_CELL * 4, hud.ICON_CELL * 4)
	if hud.ITEM_ATLAS.get_size() != atlas_size or hud.ICON_ORDER.slice(0, 14) != main.items.NAMES.keys():
		push_error("The 4x4 HUD atlas must align with the item catalog")
		quit(1)
		return
	if FileAccess.get_file_as_bytes("res://assets/ui/item-icons.png") != FileAccess.get_file_as_bytes("res://web-controller/public/item-icons.png"):
		push_error("Desktop and phone must use the same item artwork")
		quit(1)
		return
	main.phase_caption_visible = false
	main._apply_phase_caption_visibility()
	main._update_hud()
	if not main.traffic_light_2d.is_visible_in_tree() or main.phase_panel.visible:
		push_error("Hiding captions must not hide the traffic light")
		quit(1)
		return
	for phase in ["red", "warning", "green"]:
		main._set_phase(phase)
		if main.game_backdrop.PHASES[main.game_backdrop.active] != phase:
			push_error("HUD lamp must track the course light")
			quit(1)
			return

	main.game_backdrop.pause_button.pressed.emit()
	if not main.paused or main.runners_root.can_process():
		push_error("The pause button must also freeze the running animations")
		quit(1)
		return
	main._on_resume_button_pressed()
	main.runners[1].eliminate("barrel")
	main.runners[0].position.z = main.course.FINISH_Z
	main._update_game(0.01)
	main._update_hud()
	var results = main.result_toast
	if (not results.is_visible_in_tree() or results.winner != 0 or results.entries.size() != 2
			or results.entries[1].status != "撞桶出局" or results.again.disabled):
		push_error("Finish standings or rematch eligibility incorrect")
		quit(1)
		return
	results.again.pressed.emit()
	main._update_hud()
	if not main.round_active or main.runners[1].eliminated or results.visible:
		push_error("Rematch did not reset the course")
		quit(1)
		return
	for actor in main.runners.slice(0, 2):
		actor.eliminate()
	main._update_game(.01)
	main._update_hud()
	if results.winner != -1 or results.entries[0].status != "红灯犯规":
		push_error("All-eliminated standings should show the cause")
		quit(1)
		return
	results.leave.pressed.emit()
	if main.match_started or not main.home.is_visible_in_tree() or results.visible:
		push_error("Return to lobby did not restore the preview")
		quit(1)
		return
	await preload("res://tests/scene_cleanup.gd").close(main)
	print("RACE_HUD_OK")
	quit(0)
