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
	test_book()
	test_freeze()
	test_audio()
	test_red()
	await preload("res://tests/scene_cleanup.gd").close(m)
	if not errors:
		print("BOOK_PAINT_SPEAKER_OK")
	quit(1 if errors else 0)


func test_book() -> void:
	start()
	it.give(0, "book")
	it.send_states(true)
	check(it.slots[0].last_packet.targets.size() == 3, "Book offers the three opponents")
	check(not it.use(0, 0) and not it.use(0, 4), "Reject self and invalid players")
	check(it.slots[0].item == "book", "Selection never consumes the book")
	var packet := {"phoneId": "0", "serial": it.slots[0].serial, "target": 2}
	it.request(packet)
	it.request(packet)
	check(it.books.size() == 1 and it.slots[0].item == "", "One accepted request launches one book")
	m.runners[1].phone_running = true
	tick(11)
	check(not it.locked(1), "No stun before impact")
	tick(1)
	check(it.books.is_empty() and it.slots[1].dazed == 5.0, "Exactly five seconds on impact")
	check(not it.locked(0) and not it.locked(2) and not it.locked(3), "Only selected target is affected")
	var position: Vector3 = m.runners[1].position
	it.give(1, "paint")
	check(not it.use(1), "No item use while dazed")
	m._set_phase("red")
	m.phase_duration = 10
	tick(99)
	check(it.locked(1) and it.status(1).begins_with("眩晕"), "Still dazed after 4.95s")
	tick(1)
	check(m.runners[1].position == position and m.red_movement_seconds[1] == 0, "No movement or red penalty")
	check(not it.locked(1) and it._available(1), "Regain control at five seconds")
	tick(11)
	check(m.runners[1].eliminated, "Movement after stun counts normally")
	start()
	it.give(1, "book")
	it.use(1, 3)
	tick(3)
	it.give(3, "banner")
	it.use(3)
	tick(10)
	check(not it.locked(3), "Banner raised in flight deflects the book")
	it.give(1, "book")
	check(not it.use(1, 3), "A shielded player cannot be targeted")
	for i in [0, 2, 3]:
		m.runners[i].eliminate()
	for j in 200:
		check(it._draw_item(1, j % 2 == 1) not in ["book", "swap"], "No invalid solo items")


func test_freeze() -> void:
	start()
	it.give(0, "book")
	it.use(0, 3)
	it.give(1, "paint")
	it.use(1)
	it.give(2, "speaker")
	it.use(2)
	tick(5)
	var pos: Vector3 = it.books[0].node.position
	it.give(3, "stop")
	it.use(3)
	tick(99)
	check(it.books[0].node.position == pos and not it.slots[3].dazed, "Time stop suspends the projectile")
	check(is_equal_approx(it.paint_left, 14.75) and is_equal_approx(it.speaker_left, 29.75), "World timers freeze")
	if m.void_audio.speaker.stream:
		check(m.void_audio.speaker.stream_paused, "Time stop freezes speaker playback")
	tick(1)
	check(not m.void_audio.speaker.stream_paused, "Resume speaker on thaw")
	tick(7)
	check(it.slots[3].dazed == 5.0, "Flight resumes after time stop")
	tick(287)
	check(it.paint_left > 0, "Paint still visible before 15 seconds")
	tick(1)
	check(it.paint_left == 0 and is_equal_approx(it.speaker_left, 15), "Only paint expires after 15 seconds")
	m._finish_match(0)
	check(not m.void_audio.broadcasting and not it.attachments[2].stereo.visible, "End of race removes speaker")


func test_audio() -> void:
	start()
	var audio = m.void_audio
	m._play_phase_warning_beep()
	check(m.phase_warning_player.playing, "Phase cue plays normally")
	it.give(0, "speaker")
	it.use(0)
	tick(1)
	check(audio.broadcasting and m.music_player.stream_paused and not m.phase_warning_player.playing, "Speaker takes over")
	if FileAccess.file_exists("res://local-audio/speaker-default.mp3"):
		check(audio.speaker.playing and audio.speaker.stream != null, "Local track loads and plays")
	check(it.attachments[0].stereo.visible, "Speaker appears on carrier")
	m._play_phase_warning_beep()
	check(not m.phase_warning_player.playing, "Automatic warning muted")
	m._set_game_paused(true)
	tick(10)
	check(is_equal_approx(it.speaker_left, 29.95), "Game pause preserves time")
	if audio.speaker.stream:
		check(audio.speaker.stream_paused, "Pause the song with the race")
	m._set_game_paused(false)
	it.give(1, "void")
	it.use(1)
	tick(1)
	if audio.stream:
		check(audio.active and audio.speaker.volume_db <= -79.9, "Void audio takes priority")
	tick(299)
	check(not audio.active and audio.broadcasting and m.music_player.stream_paused, "Speaker resumes after void")
	check(is_equal_approx(audio.speaker.volume_db, m.music_player.volume_db), "Respect music volume")
	tick(298)
	check(it.speaker_left > 0.0 and audio.broadcasting, "Still playing at 29.95s")
	tick(1)
	check(it.speaker_left == 0 and not audio.speaker.playing and not audio.broadcasting, "Speaker ends exactly at 30s")
	check(not it.attachments[0].stereo.visible and not m.music_player.stream_paused, "Score restored")
	m._play_phase_warning_beep()
	check(m.phase_warning_player.playing, "Warning restored")
	it.give(0, "speaker")
	it.use(0)
	tick(12)
	it.give(2, "speaker")
	it.use(2)
	tick(1)
	check(not it.attachments[0].stereo.visible and it.attachments[2].stereo.visible, "The latest speaker replaces the first")
	check(is_equal_approx(it.speaker_left, 29.95), "Replacement restarts the timer")
	m._return_to_menu()
	check(not audio.broadcasting and not m.music_player.stream_paused, "Menu restores music")


func test_red() -> void:
	start()
	m._set_phase("red")
	m.phase_duration = 9.0
	it.give(1, "speaker")
	it.send_states(true)
	check(it.slots[1].last_packet.red and it.slots[1].last_packet.enabled, "Phone can use speaker during red")
	check(it.use(1) and not it.slots[1].fatal and not it.privileged(1), "Safe activation without granting immunity")
	tick(30)
	check(m.red_movement_seconds[1] == 0 and not m.runners[1].eliminated, "Carrying is passive")
	m.runners[1].phone_running = true
	tick(11)
	check(m.runners[1].eliminated, "Carrying does not allow running on red")
	for i in [0, 3]:
		it.give(i, "book" if i == 0 else "paint")
		check(it.use(i, 2) and it.slots[i].fatal, "Red activation is a committed ordinary action")
	tick(8)
	check(not m.runners[0].eliminated, "Finish the cast before elimination")
	tick(1)
	check(m.runners[0].eliminated and m.runners[3].eliminated, "Red cast eliminates after use")
