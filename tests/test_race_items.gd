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
	spawning()
	ordinary()
	specials()
	falls()
	weather()
	await preload("res://tests/scene_cleanup.gd").close(m)
	if not errors:
		print("RACE_ITEMS_OK")
	quit(1 if errors else 0)


func spawning() -> void:
	start()
	for i in 3:
		var ratio := 0.25 * (i + 1)
		m.runners[0].position.z = 8.5 - 31.5 * ratio
		it.check_spawns()
		it.check_spawns()
		check(it.drops.size() == i + 1, "Each milestone spawns once")
		var box: Dictionary = it.drops.back()
		check(box.lane != 0 and box.z < 8.5 and box.z >= 8.5 - (ratio + 0.15) * 31.5, "Bonus zone")
	m.round_elapsed = 30.0
	it.check_spawns()
	check(it.drops.size() == 7, "Everyone gets a periodic item")
	for lane in 4:
		var d: Dictionary = it.drops[3 + lane]
		check(d.lane == lane and d.z < m.runners[lane].position.z and d.z > -23, "Must spawn ahead")
	m.runners[2].eliminate()
	m.round_elapsed = 60.0
	it.check_spawns()
	check(it.drops.size() == 10, "Do not spawn for eliminated lanes")
	start()
	it.give(0, "horn")
	var before: int = it.slots[0].serial
	it._add_drop(0, "box", 8.4)
	tick(1)
	check(it.drops.is_empty() and it.slots[0].serial != before, "Pickup replaces held item")


func ordinary() -> void:
	start()
	it.give(0, "swap")
	check(not it.use(0, 0) and not it.use(0, -1), "No self or missing target")
	m.runners[0].position.z = 2
	m.runners[1].position.z = -8
	m._handle_packet(JSON.stringify({"type": "item-use", "phoneId": "0", "target": 2, "serial": it.slots[0].serial}))
	check(m.runners[0].position.z == -8 and m.runners[1].position.z == 2 and m.phone_to_lane["0"] == 0, "Swap distances only")
	it.give(2, "horn")
	var seq: int = it.slots[2].serial
	for i in 3:
		check(it.use(2), "Horn charge")
		tick(9)
		it.request({"phoneId": "2", "serial": seq})
		check(it.slots[2].uses == 2 - i and m.light_phase == "green", "No replay or lamp change")
	check(not it.use(2), "No fourth horn")
	it.give(3, "banana")
	check(it.use(3) and it.slots[3].item == "peel", "Banana grants a peel")
	m.runners[3].phone_running = true
	tick(10)
	check(is_equal_approx(m.runners[3].current_speed, 1.26), "Banana speed")
	check(it.use(3), "Peel throw")
	var peel: Dictionary = it.drops.back()
	check(peel.kind == "peel" and peel.z < m.runners[peel.lane].position.z, "Peel lands ahead")
	it.tick_world(14.5)
	check(it.slots[3].boost < 0.0001, "Boost lasts 15 s")
	start()
	m._set_phase("red")
	m.phase_duration = 4
	it.give(0, "horn")
	check(it.use(0), "Red horn accepted")
	tick(7)
	check(not m.runners[0].eliminated, "Finish using before death")
	m._set_phase("green")
	tick(2)
	check(m.runners[0].elimination_reason == "item", "Red use bypasses grace after completion")
	it.give(1, "banana")
	it.use(1)
	m._set_phase("red")
	tick(14)
	check(not m.runners[1].eliminated and it.slots[1].boost > 0, "Buff is not an action")

func specials() -> void:
	start(1)
	m._set_phase("red")
	m.phase_duration = 8
	for r in m.runners: r.phone_running = true
	it.give(0, "stop")
	it.give(1, "banana")
	check(it.use(0) and not it.use(1), "Only caster can act in stopped time")
	var spike: float = m.obstacle_cycle_elapsed
	tick(50)
	m._set_game_paused(true)
	tick(20)
	check(is_equal_approx(it.power_left, 2.5), "Pause must freeze power duration")
	m._set_game_paused(false)
	tick(50)
	check(m.round_elapsed == 0 and m.phase_elapsed == 0 and spike == m.obstacle_cycle_elapsed and m.barrel_cycle_elapsed == 0, "World frozen for five seconds")
	check(m.runners[0].position.z < 4 and m.runners[1].position.z == 8.5 and it.power == "", "Free red traversal for caster only")
	tick(11)
	check(m.runners[0].eliminated, "Red judgment resumes")
	start()
	it.give(2, "void")
	it.give(1, "banana")
	it.use(1)
	it.use(2)
	m._set_phase("red")
	m.phase_duration = 30
	for r in m.runners: r.phone_running = true
	tick(20)
	check(not m.runners[2].eliminated and m.runners[2].position.z < 8 and m.runners[1].position.z == 8.5, "Only void owner moves")
	check(m.barrel_cycle_elapsed > 0.9 and it.slots[1].boost < 14.1, "World and buffs keep ticking")
	for r in m.runners: r.phone_running = false
	tick(280)
	check(it.power == "" and m.runners[2].autopilot and not m.runners[0].autopilot, "Only caster becomes confused after 15s")
	check(is_equal_approx(m.round_elapsed, 15.0), "Void keeps time")
	tick(11)
	check(m.runners[2].eliminated, "Confused movement counts at red")
	start()
	check(not m.runners[2].autopilot and it.slots[2].item.is_empty(), "New round clears effects")


func falls() -> void:
	start(0, false)
	var r: Node3D = m.runners[0]
	m._set_phase("red")
	m.phase_duration = 6.0
	r.position.z = -4
	it._add_drop(0, "water", -4)
	tick(1)
	r.phone_running = true
	tick(30)
	check(not r.eliminated and m.red_movement_seconds[0] == 0, "Puddle immune even to active input during slide")
	check(is_equal_approx(r.position.z, -2.5) and r.fall_left == 0, "Slide back exactly 1.5m")
	r.phone_running = false
	r.position.z = -4
	tick(1)
	check(r.fall_left == 0 and it.slots[0].skip_water, "No repeat on same puddle")
	it._add_drop(0, "water", -6)
	r.position.z = -6
	tick(1)
	check(r.fall_left == 0 and not it.slots[0].skip_water, "Skip the next puddle")
	it._add_drop(0, "peel", -6)
	tick(1)
	tick(10)
	check(not r.eliminated and r.fall_left > 0, "Peel uses ordinary red grace")
	tick(1)
	check(r.eliminated, "Banana fall counts as red movement")
	start(0, false)
	r.slip(false)
	tick(29)
	check(r.fall_left > 0, "Peel still holds at 1.45s")
	tick(1)
	check(r.fall_left == 0, "Peel releases at 1.5s")


func weather() -> void:
	for enabled in [false, true]:
		start(1, enabled)
		for t in [19.9, 20.0, 29.9, 30.0, 34.9, 35.0, 40.0]:
			m.round_elapsed = t
			it.update_weather()
			var expected := "rain" if t == 40 or (t >= 20 and t < 30) else ("sun" if t >= 30 and t < 35 else "")
			check(it.weather == expected and it.drops.size() == (8 if expected else 0), "Rain and drying at %s" % t)
		start(2, enabled)
		m.round_elapsed = 30
		var r: Node3D = m.runners[0]
		r.position.z = 1
		tick(20)
		check(it.weather == "wind" and is_equal_approx(r.position.z, 1.525), "Wind pushes back at half base speed")
		check(m.red_movement_seconds[0] == 0, "Drift is not input")
		r.phone_running = true
		tick(10)
		check(is_equal_approx(r.current_speed, 0.525), "Typhoon halves running speed")
		m.round_elapsed = 50
		it.update_weather()
		check(it.weather == "", "Typhoon ends at 50")
