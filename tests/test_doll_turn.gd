extends SceneTree


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	main.item_mode_enabled = false
	main._handle_telemetry({"phoneId": "tester", "phoneName": "小福"})
	main._handle_player_ready({"phoneId": "tester", "ready": true})
	main.start_round()
	var doll: Node3D = main.course.doll
	if not is_equal_approx(doll.basis.z.normalized().z, -1.0):
		push_error("The doll should face away at the start")
		quit(1)
		return

	for seconds in [2.0, 3.0]:
		main._update_game(main.phase_duration - main.phase_elapsed)
		if main.light_phase != "warning":
			push_error("Expected yellow after green")
			quit(1)
			return
		main.phase_duration = seconds
		main._update_game(seconds * .5)
		var mid_turn := doll.transform
		if not is_equal_approx(doll.basis.z.normalized().x, 1.0):
			push_error("The doll must be side-on halfway through either yellow duration")
			quit(1)
			return
		main._set_game_paused(true)
		main._process(0.2)
		if doll.transform != mid_turn or main.phase_elapsed != seconds * .5:
			push_error("Pausing must freeze the turn together with the light")
			quit(1)
			return
		main._set_game_paused(false)
		main.runners[0].phone_running = true
		main._update_game(seconds * .5)
		if (main.light_phase != "red" or not is_equal_approx(doll.basis.z.normalized().z, 1.0)
				or main.red_movement_seconds[0] != 0.0):
			push_error("The turn must finish on red without counting yellow movement")
			quit(1)
			return
		main.runners[0].phone_running = false
		main._update_game(main.phase_duration)
		main._update_game(.225)
		if main.light_phase != "green" or not is_equal_approx(doll.basis.z.normalized().x, 1.0):
			push_error("The doll must turn away smoothly after red")
			quit(1)
			return
		main._update_game(.225)
		if not is_equal_approx(doll.basis.z.normalized().z, -1.0):
			push_error("Green must restore the starting pose")
			quit(1)
			return

	main._set_phase("red")
	main.runners[0].eliminate()
	main._update_game(.01)
	main.start_round()
	if not main.round_active or not is_equal_approx(doll.basis.z.normalized().z, -1.0):
		push_error("Rematch inherited the previous red light")
		quit(1)
		return
	await preload("res://tests/scene_cleanup.gd").close(main)
	print("DOLL_TURN_OK")
	quit(0)
