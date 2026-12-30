extends SceneTree

const RunnerScript = preload("res://scripts/Runner.gd")


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var runner := RunnerScript.new()
	root.add_child(runner)
	runner.setup(0, Color("4ce58a"), 0.0, 8.5)
	await process_frame

	if runner.find_child("QuaterniusRobot", true, false) == null:
		push_error("Robot model was not created")
		quit(1)
		return
	if absf(absf(runner.robot_root.rotation.y) - PI) > 0.01:
		push_error("Robot model is not facing the finish direction")
		quit(1)
		return
	if runner.animation_player == null or runner.animation_player.current_animation != RunnerScript.ANIM_IDLE:
		push_error("Robot idle animation did not start")
		quit(1)
		return

	runner.participating = true
	runner.set_phone_online(true)
	runner.apply_telemetry({"running": true, "state": "running"})
	runner.update_runner(0.25, true, -23.0)
	if runner.position.z >= 8.5 or runner.animation_player.current_animation != RunnerScript.ANIM_RUN:
		push_error("Robot run state did not update")
		quit(1)
		return
	if runner.animation_player.speed_scale <= 1.2:
		push_error("Robot running animation was not accelerated")
		quit(1)
		return

	var player := runner.animation_player
	var run := player.get_animation(RunnerScript.ANIM_RUN)
	player.advance(run.length * 3.25 / player.speed_scale)
	var before := player.current_animation_position
	player.advance(0.1)
	if not player.is_playing() or player.current_animation != RunnerScript.ANIM_RUN or is_equal_approx(before, player.current_animation_position):
		push_error("Animation froze while the runner kept moving")
		quit(1)
		return
	runner.apply_obstacle_hit()
	var skeleton := runner.robot_root.find_child("Skeleton3D", true, false) as Skeleton3D
	var left := skeleton.find_bone("Foot.L")
	var right := skeleton.find_bone("Foot.R")
	var beat := RunnerScript.OBSTACLE_HIT_DURATION / 4.0
	player.advance(0.55 * beat)
	var first := skeleton.get_bone_pose_position(left).y - skeleton.get_bone_pose_position(right).y
	player.advance(beat)
	var second := skeleton.get_bone_pose_position(left).y - skeleton.get_bone_pose_position(right).y
	if first < 0.004 or second > -0.004:
		push_error("Foot bones did not alternate on the stomp")
		quit(1)
		return
	runner.stun("disconnected")
	if runner.animation_player.current_animation != RunnerScript.ANIM_DEATH:
		push_error("Robot stun animation did not start")
		quit(1)
		return

	runner.reset_runner()
	runner.eliminate()
	if runner.visual_root.get_meta("animation_name", "") != RunnerScript.FOUL_ANIMATION_NAME:
		push_error("Foul animation is not named Death Shatter")
		quit(1)
		return
	if runner.robot_root.visible or runner.shatter_fragments.size() < 10:
		push_error("Foul did not shatter the robot into fragments")
		quit(1)
		return
	var first_fragment: Node3D = runner.shatter_fragments[0]
	var fragment_start := first_fragment.global_position
	runner.update_runner(0.1, false, -23.0)
	if first_fragment.global_position.distance_to(fragment_start) < 0.05:
		push_error("Death Shatter fragments did not move")
		quit(1)
		return
	runner.reset_runner()
	if not runner.robot_root.visible or not runner.shatter_fragments.is_empty():
		push_error("Runner did not restore the intact robot after Death Shatter")
		quit(1)
		return

	print("RUNNER_ASSETS_OK")
	runner.queue_free()
	quit(0)
