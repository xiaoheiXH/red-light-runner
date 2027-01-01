extends SceneTree

const Runner = preload("res://scripts/Runner.gd")


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	main.item_mode_enabled = false
	var results = main.result_toast
	# Each rematch adds one phone. The last entrant always wins, so a mix-up
	# between a lane index and a finishing place shows up in the title or model.
	for count in range(1, 5):
		var lane := count - 1
		var display_name := "手机 · Android" if count == 3 else "选手%d" % count
		main._handle_telemetry({"phoneId": str(lane), "phoneName": display_name})
		main._handle_player_ready({"phoneId": str(lane), "ready": true})
		main.start_round()
		for i in count:
			main.runners[i].position.z -= 3.0 * i
		main.runners[lane].position.z = main.course.FINISH_Z
		main._update_game(.01)
		main._update_hud()
		await process_frame
		var name_in_title := "蓝色机器人" if count == 3 else display_name
		if (results.winner != lane or results.entries.size() != count or not results.stage
				or not results.champion_title().contains("P%d  %s" % [count, name_in_title])):
			push_error("Championship title does not identify the actual winner")
			quit(1)
			return
		var actors := []
		for child in results.stage.get_children():
			if child is Runner:
				actors.append(child)
		if actors.size() != mini(3, count):
			push_error("Only occupied podium places should have a model")
			quit(1)
			return
		for i in actors.size():
			if (actors[i].lane_index != results.entries[i].lane - 1
					or actors[i].accent_color != main.LANE_COLORS[actors[i].lane_index]):
				push_error("Podium model and lane mismatch")
				quit(1)
				return
		if count >= 3 and not (actors[1].position.x < actors[0].position.x
				and actors[0].position.x < actors[2].position.x
				and actors[0].position.y > actors[1].position.y
				and actors[1].position.y > actors[2].position.y):
			push_error("The podium must place the winner highest, between second and third")
			quit(1)
			return
		var previous_stage: WeakRef = weakref(results.stage)
		results.again.pressed.emit()
		await process_frame
		if results.visible or previous_stage.get_ref() != null or not main.round_active:
			push_error("The stage must be released when a new round starts")
			quit(1)
			return
		for i in count:
			main.runners[i].eliminate()
		main._update_game(.01)
		main._update_hud()
		if (results.stage or results.champion_title() != "无人冲线"
				or results.entries.size() != count or results.winner != -1):
			push_error("A no-finish round cannot award a champion")
			quit(1)
			return
		results.leave.pressed.emit()
	await preload("res://tests/scene_cleanup.gd").close(main)
	print("PODIUM_OK")
	quit(0)
