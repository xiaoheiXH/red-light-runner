extends SceneTree

var m
var it
var errors := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		errors += 1


func start(zone := 0, enabled := true) -> void:
	if m.match_started:
		m._return_to_menu()
	m._apply_map(zone)
	m.item_mode_enabled = enabled
	m.start_round()
	m.phase_duration = 100.0
	m.rng.seed = 43
	it.rng.seed = 410
	for r in m.runners:
		r.phone_running = false


func tick(n: int, delta := 0.05) -> void:
	for i in n:
		m._update_game(delta)


func run() -> void:
	m = load("res://scenes/Main.tscn").instantiate()
	root.add_child(m)
	m.set_process(false)
	m.qr_request_running = true
	it = m.items
	for i in 4:
		m._handle_telemetry({"phoneId": str(i), "phoneName": "Tester"})
		m._handle_player_ready({"phoneId": str(i), "ready": true})
	hammer()
	banner()
	warp()
	dice_and_blackout()
	music()
	await preload("res://tests/scene_cleanup.gd").close(m)
	if not errors:
		print("EXTRA_ITEMS_OK")
	quit(1 if errors else 0)


func hammer() -> void:
	start()
	var counts := [0, 0, 0, 0]
	for trial in 400:
		for s in it.slots:
			s.shock = 0.0
			s.electric = false
		it.thunder_caption = 0.0
		it._strike(0)
		var n: int = it.hammer_result
		counts[n] += 1
		var hits := 0
		for s in it.slots:
			if s.shock > 0: hits += 1
		check(hits == [1, 1, 4, 3][n], "Lightning target count")
		check((it.slots[0].shock > 0) == (n == 0 or n == 2), "Lightning self target")
		check(it.slots[0].electric == (n == 3), "Only fourth outcome awards trail")
		check((it.thunder_caption > 0) == (n == 3), "Caption accompanies the special outcome")
	for count in counts:
		check(count >= 67 and count <= 135, "Lightning probability")
	print("Hammer ", counts)
	start()
	it.give(1, "hammer")
	it.use(1)
	tick(10)
	check(it.attachments[1].kind == "hammer" and it.thunder_caption == 0, "Hammer raised before discharge")
	tick(8)
	check(it.hammer_result >= 0, "Hammer discharge")
	m._set_phase("red")
	m.phase_duration = 4
	it.slots[1].shock = 3
	tick(10)
	check(not m.runners[1].eliminated, "Grace at 0.5s")
	tick(1)
	check(m.runners[1].eliminated, "Shock counts as movement even without input")
	start()
	it.slots[1].shock = 3
	tick(60)
	check(it.slots[1].shock < 0.00001, "Lightning expires")


func banner() -> void:
	start()
	var r: Node3D = m.runners[0]
	m._set_phase("red")
	m.phase_duration = 8
	r.position.z = -22.98
	r.phone_running = true
	it.give(0, "banner")
	it.use(0)
	tick(1)
	check(r.returning and not m.match_finished and is_equal_approx(r.get_progress(8.5, -23), 0.5), "Turn immediately before banner expires")
	it.give(1, "swap")
	check(not it.use(1, 0), "No swapping with protected player")
	m.barrel_world_x = r.position.x
	m.barrel_spawn_z = r.position.z
	m._check_rolling_barrel_collisions()
	it._add_drop(0, "peel", r.position.z)
	tick(30)
	check(r.position.z > -22 and r.fall_left == 0 and not r.eliminated, "Protected return run")
	it.give(1, "banner")
	it.use(1)
	check(r.get_progress(8.5, -23) > 0.5, "Second banner must not reset progress")
	tick(69)
	check(not it.shielded(0) and not r.eliminated, "Protection expires at 5s")
	m._set_phase("green")
	r.position.z = 8.49
	tick(1)
	check(m.match_finished and r.finished and r.get_progress(8.5, -23) >= 0.999, "Win on return only")
	start()
	check(not r.round_trip and not r.returning, "Round reset")
	it.give(0, "banner")
	it.use(0)
	r.place_at_progress(0.65, -23)
	it._spawn_ahead(0, "box", 0.90)
	var box: Dictionary = it.drops.back()
	check(box.leg == 1 and box.z > r.position.z and box.z <= 2.201, "Forward spawn on return")
	r.retreat(1.5, -23)
	check(r.get_progress(8.5, -23) < 0.65, "Wind and water push backward on return")


func warp() -> void:
	start()
	var r: Node3D = m.runners[0]
	var distribution := [0, 0, 0, 0]
	for i in 2000:
		r.track_index = 0
		r.place_at_progress(0.45, -23)
		it._teleport(0)
		var p: float = r.get_progress(8.5, -23)
		check(p >= 0 and p <= 0.90001, "Warp cap")
		distribution[int(p >= 0.45) * 2 + int(r.track_index != 0)] += 1
	for count in distribution:
		check(count > 400 and count < 600, "Warp joint distribution")
	print("Warp ", distribution)
	r.track_index = 1
	it._layout_tracks()
	check(r.position.x != m.runners[1].position.x and m.phone_to_lane["0"] == 0, "Parallel positions, stable identities")
	r.position.z = -9
	m.runners[1].position.z = -9
	m.obstacle_data.clear()
	m.obstacle_data.append({"lane": 1, "z": -9.0, "hit": false, "active_now": false})
	m.obstacle_cycle_elapsed = 0
	m._update_random_obstacles(0.1)
	check(r.obstacle_stun_timer > 0 and m.runners[1].obstacle_stun_timer > 0, "Spike applies to both")
	start()
	check(r.track_index == 0 and is_equal_approx(r.position.x, m.course.LANE_X[0]) and r.visual_root.scale == Vector3.ONE, "Restore original tracks")


func dice_and_blackout() -> void:
	start()
	var seen := {}
	for i in 300:
		var roll: String = it._draw_item(1, true)
		seen[roll] = true
	check(not seen.has("dice") and seen.size() == it.NAMES.size() - 1, "Dice yields every other kind")
	it.give(1, "dice")
	it.use(1)
	check(it.slots[1].item != "dice" and it.slots[1].uses >= 1, "Die is replaced")
	it.give(2, "blackout")
	it.use(2)
	tick(10)
	check(it.fx.layer.visible and it.fx.filter.get_shader_parameter("blackout"), "Blackout filter")
	it.tick_world(14.5)
	check(it.blackout < 0.0001, "Blackout lasts 15s")


func music() -> void:
	start()
	var audio = m.void_audio
	if not FileAccess.file_exists("res://local-audio/void.mp3"):
		check(audio.stream == null, "No local clip required for public copy")
		return
	check(audio.stream != null, "Load supplied local clip")
	if audio.stream == null: return
	print("Local clip ", audio.stream.get_length())
	it.give(0, "void")
	it.use(0)
	check(audio.playing and m.music_player.stream_paused, "Start clip at activation")
	m._set_game_paused(true)
	check(audio.stream_paused, "Pause clip")
	m._set_game_paused(false)
	check(not audio.stream_paused, "Resume clip")
	tick(300)
	check(not audio.playing and not m.music_player.stream_paused, "End clip on expiry")
	it.give(1, "void")
	it.use(1)
	m._finish_match(0)
	check(not audio.playing and not m.music_player.stream_paused, "End clip at finish")
