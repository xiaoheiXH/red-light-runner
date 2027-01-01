extends SceneTree

const District = preload("res://scripts/FuzhouScenery.gd")
const CAMPUS = District.Map.ZHICHENG
var m
var it
var errors := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		errors += 1


func start(zone := CAMPUS, enabled := true) -> void:
	if m.match_started:
		m._return_to_menu()
	m._apply_map(zone)
	m.item_mode_enabled = enabled
	m._apply_item_mode_button()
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
	check_preview()
	check_drop_time()
	check_specials()
	check_tracks()
	check_switch()
	await preload("res://tests/scene_cleanup.gd").close(m)
	if not errors:
		print("CAMPUS_OK")
	quit(1 if errors else 0)


func check_preview() -> void:
	m._apply_map(CAMPUS)
	m.item_mode_enabled = true
	m._apply_item_mode_button()
	var seed_state: int = it.rng.state
	m.preview.advance(3.3)
	check(m.preview.preview_crates.size() == 4 and m.preview.preview_crates[0].visible, "Lobby demonstrates item rain")
	check(it.drops.is_empty() and m.round_elapsed == 0.0 and it.rng.state == seed_state, "Demo cannot affect spawns")
	m._apply_map(District.Map.LANES)
	m.preview.advance(0.01)
	check(not m.preview.preview_crates[0].visible, "Changing maps hides the preview boxes")
	m._apply_map(CAMPUS)
	m.item_mode_enabled = false
	m._apply_item_mode_button()
	m.preview.advance(0.01)
	check(not m.preview.preview_crates[0].visible, "No demonstration boxes in pure mode")


func check_drop_time() -> void:
	start()
	m.runners[0].position.z = -15.8
	tick(19)
	check(it.drops.is_empty() and it.next_mark == 0, "No progress bonuses or early drop")
	tick(1)
	check(it.drops.size() == 1, "First box after one game second")
	var box: Dictionary = it.drops[0]
	var lane: int = box.lane
	var runner = m.runners[lane]
	check(box.kind == "box" and box.z < runner.position.z and box.z > m.course.FINISH_Z, "Box ahead")
	check(box.node.position.y > 7.0, "Box falls from above")
	runner.position.z = box.z
	tick(2)
	check(it.slots[lane].item == "", "No pickup in mid-air")
	tick(11)
	check(it.drops.is_empty() and it.slots[lane].item != "", "Landed box becomes collectible")
	start()
	var seen := {}
	for second in range(1, 36):
		tick(20)
		check(it.drops.size() == 1, "Exactly one box across all tracks at second %d" % second)
		var current: Dictionary = it.drops.pop_back()
		seen[current.lane] = true
		current.node.queue_free()
		it.check_spawns()
		check(it.drops.is_empty(), "Repeated update cannot double spawn")
	check(seen.size() == 4, "All active tracks can receive a box")
	check(m.obstacle_data.is_empty() and m.course.spike_traps.is_empty() and it.weather == "", "No spikes or weather")
	check(m.barrel_cycle_index == -1 and not m.barrel_rolling and m.barrel_warning_left == 0, "No barrel or warning")
	tick(67)
	check(it.drops.size() == 3 and it.next_spawn == 39, "Whole seconds, not frames, govern drops")


func check_specials() -> void:
	start()
	tick(23)
	var box: Dictionary = it.drops[0]
	var height: float = box.node.position.y
	m._set_game_paused(true)
	tick(42)
	m._set_game_paused(false)
	it.give(0, "stop")
	it.use(0)
	tick(100)
	check(is_equal_approx(m.round_elapsed, 1.15) and is_equal_approx(box.node.position.y, height), "Pause and stop suspend falling")
	check(it.drops.size() == 1, "No drops during pause or time stop")
	tick(17)
	check(it.drops.size() == 2, "Next drop on the original schedule")
	m._set_phase("red")
	m.phase_duration = 4.0
	tick(20)
	check(it.drops.size() == 3, "Red light does not suspend item rain")
	start()
	it.give(0, "banner")
	it.use(0)
	for r in m.runners:
		r.position.z = -18.0
	tick(20)
	check(it.drops[0].leg == 0 and it.drops[0].z < -18.0, "Outbound drops before turn")
	for r in m.runners:
		r.set_returning(true)
	tick(20)
	var returning: Dictionary = it.drops.back()
	check(returning.leg == 1 and returning.z > -18.0 and returning.z < m.course.START_Z, "Inbound drop ahead")


func check_tracks() -> void:
	start()
	m.runners[0].eliminate()
	m.runners[1].stunned = true
	m.runners[2].track_index = 3
	m.runners[2].position.z = -14
	m.runners[3].position.z = -1
	tick(60)
	for d in it.drops:
		check(d.lane == 3 and d.z < -14, "Only occupied physical tracks, beyond the leader")
	start()
	m.runners[1].track_index = 0
	m.runners[3].eliminate()
	var left := 0
	for j in 200:
		it._campus_drop()
		var d: Dictionary = it.drops.pop_back()
		check(d.lane in [0, 2], "No empty track")
		if d.lane == 0: left += 1
		d.node.queue_free()
	check(left > 76 and left < 124, "Shared tracks do not receive two entries in the draw")
	for r in m.runners:
		r.position.z = -22.5
	tick(400)
	check(it.drops.size() <= 2, "Long waits near finish do not pile up overlapping crates")
	check(it.drops.back().landing > m.round_elapsed, "New drops keep falling in the final half metre")


func check_switch() -> void:
	start(District.Map.GUSHAN)
	check(m.obstacle_data.size() == 8 and m.barrel_warning_left > 0, "Classic map traps still work")
	start(CAMPUS, false)
	tick(720)
	check(it.drops.is_empty() and it.weather == "" and m.obstacle_data.is_empty(), "No drops or traps in pure campus")
	check(not m.course.rolling_barrel_root.visible and m.barrel_warning_left == 0, "No lingering barrel")
	start()
	tick(20)
	check(it.drops.size() == 1, "New round resets to one-second schedule")
	start(District.Map.YANTAI)
	tick(20)
	check(it.drops.is_empty() and it.next_spawn == 30 and m.obstacle_data.size() == 8, "Classic schedule restored")
