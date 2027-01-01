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
	main._apply_map(main.District.Map.LANES)
	main.item_mode_enabled = true
	main.start_round()
	await process_frame

	var traps: Array[Node3D] = main.course.spike_traps
	if traps.size() != 8:
		push_error("Item mode must spawn exactly two spikes on every lane")
		quit(1)
		return
	var per_lane := traps.size() / 4
	if per_lane != 2:
		push_error("Each lane must contain exactly two spikes")
		quit(1)
		return
	for lane in 4:
		var lane_z_values: Array[float] = []
		for obstacle in main.obstacle_data:
			if int(obstacle.lane) == lane:
				lane_z_values.append(float(obstacle.z))
		if lane_z_values.size() != per_lane:
			push_error("Lane obstacle counts are not fair")
			quit(1)
			return
		lane_z_values.sort()
		for index in lane_z_values.size():
			var z_value := lane_z_values[index]
			if z_value < main.OBSTACLE_SPAWN_MIN_Z - 0.01 or z_value > main.OBSTACLE_SPAWN_MAX_Z + 0.01:
				push_error("Obstacle spawned inside a gate exclusion zone")
				quit(1)
				return
			if index > 0 and z_value - lane_z_values[index - 1] < main.OBSTACLE_MIN_SPACING - 0.01:
				push_error("Same-lane obstacles overlap")
				quit(1)
				return

	if not main.course.update_spike_cycle(0.50):
		push_error("Spike was not active during its one-second popup window")
		quit(1)
		return
	if main.course.update_spike_cycle(2.0) or traps[0].visible:
		push_error("Spike was not hidden during its eight-second underground window")
		quit(1)
		return
	if main.course.update_spike_cycle(8.9) or traps[0].visible:
		push_error("Spike appeared before the eight-second hidden window ended")
		quit(1)
		return
	if not main.course.update_spike_cycle(main.course.SPIKE_CYCLE_SECONDS + 0.5):
		push_error("Spike nine-second cycle did not repeat")
		quit(1)
		return

	var runner: Node3D = main.runners[0]
	runner.apply_obstacle_hit()
	if runner.obstacle_stun_timer <= 0.0:
		push_error("Active spike collision did not trip the runner")
		quit(1)
		return
	if runner.eliminated:
		push_error("A single spike hit must not directly kill the runner")
		quit(1)
		return
	runner.obstacle_stun_timer = 0.0
	runner.apply_obstacle_hit()
	if runner.eliminated:
		push_error("Repeated spike contacts must not trigger the removed two-hit death")
		quit(1)
		return
	runner.update_runner(0.1, true, main.course.FINISH_Z)
	if runner.obstacle_stun_timer >= 1.1:
		push_error("Obstacle trip timer did not advance")
		quit(1)
		return

	runner.reset_runner()
	runner.participating = true
	main.obstacle_cycle_elapsed = 0.13
	main._update_random_obstacles(0.0)
	var lane_zero_obstacle: Dictionary = {}
	for obstacle in main.obstacle_data:
		if int(obstacle.lane) == 0:
			lane_zero_obstacle = obstacle
			break
	runner.position.z = float(lane_zero_obstacle.z)
	if not main._runner_on_active_spike(0):
		push_error("Standing on an active spike is not treated as moving")
		quit(1)
		return
	main.participants.clear()
	main.participants.append(0)
	main.round_active = true
	main.match_finished = false
	runner.apply_telemetry({"running": false, "state": "stopped"})
	main._set_phase("red")
	main._update_game(0.1)
	if main.red_movement_seconds[0] <= 0.05:
		push_error("Red-light judge did not count an active spike as movement")
		quit(1)
		return

	if runner.current_animation != runner.ANIM_STOMP:
		push_error("Spike should select the alternating foot stomp")
		quit(1)
		return
	main.phase_duration = 3.0
	for step in 26:
		main._update_game(0.05)
	if (runner.eliminated or runner.obstacle_stun_timer > 0.0 or not runner.shatter_fragments.is_empty()
			or not is_equal_approx(main.red_movement_seconds[0], 0.5)):
		push_error("Stomping alone must consume grace, recover and never shatter the player")
		quit(1)
		return
	runner.phone_running = true
	main._update_game(0.02)
	if not runner.eliminated or runner.elimination_reason != "foul":
		push_error("Real motion after the grace period must still cause a red-light foul")
		quit(1)
		return

	main.barrel_cycle_elapsed = 0.0
	main.barrel_cycle_index = -1
	main._update_rolling_barrel(0.0)
	var barrel_root: Node3D = main.course.rolling_barrel_root
	var spawn := barrel_root.transform
	var first_side: float = main.barrel_origin
	main._update_rolling_barrel(2.99)
	if (not barrel_root.visible or main.barrel_rolling or barrel_root.transform != spawn
			or absf(main.barrel_world_x) <= main.course.COURSE_HALF_WIDTH):
		push_error("Barrel must remain visible, stationary and outside the track for three seconds")
		quit(1)
		return
	main._update_rolling_barrel(2.51)
	if not main.barrel_rolling or absf(main.barrel_world_x) > 0.01:
		push_error("Barrel should cross center 5.5 seconds into the cycle")
		quit(1)
		return
	main._update_rolling_barrel(2.51)
	if barrel_root.visible or main.barrel_rolling:
		push_error("Barrel should be hidden after 3 seconds warning plus 5 seconds rolling")
		quit(1)
		return
	main._update_rolling_barrel(2.0)
	if not barrel_root.visible or main.barrel_origin != -first_side or main.barrel_rolling:
		push_error("Next barrel should wait at the opposite edge on the 10-second cycle")
		quit(1)
		return
	main._update_rolling_barrel(3.2)
	if not main.barrel_rolling or absf(main.barrel_world_x) >= absf(first_side):
		push_error("Second barrel did not start toward the opposite edge")
		quit(1)
		return

	var barrel_runner: Node3D = main.runners[1]
	barrel_runner.participating = true
	barrel_runner.position = Vector3(main.course.LANE_X[1], 0.0, main.barrel_spawn_z)
	main.barrel_world_x = main.course.LANE_X[1]
	main._check_rolling_barrel_collisions()
	if not barrel_runner.eliminated or barrel_runner.elimination_reason != "barrel":
		push_error("Same-lane rolling barrel collision did not shatter the runner")
		quit(1)
		return

	main.match_finished = true
	main.round_active = false
	main.item_mode_enabled = false
	main.start_round()
	if not main.course.spike_traps.is_empty() or not main.obstacle_data.is_empty():
		push_error("Pure mode did not clear randomized obstacles")
		quit(1)
		return

	print("ITEM_MODE_OK obstacles_per_lane=%d" % per_lane)
	await preload("res://tests/scene_cleanup.gd").close(main)
	quit(0)
