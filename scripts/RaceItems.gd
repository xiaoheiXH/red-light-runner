extends Node3D

const District = preload("res://scripts/FuzhouScenery.gd")
const Props = preload("res://scripts/RaceProps.gd")
const Effects = preload("res://scripts/RaceEffects.gd")
const NAMES := {
	"swap": "不义游戏", "horn": "喇叭", "banana": "香蕉",
	"peel": "香蕉皮", "stop": "时间停止", "void": "无量空处",
	"hammer": "雷神之锤", "banner": "假赛横幅", "dice": "骰子",
	"blackout": "拉闸", "warp": "错误传送",
	"book": "知识的海洋", "paint": "染料", "speaker": "音响"
}
const TARGETED := ["swap", "book"]
const BOOK_FLIGHT := 0.60
const DAZE_SECONDS := 5.0
const PAINT_SECONDS := 15.0
const SPEAKER_SECONDS := 30.0
const HAMMER_CAST := 0.9
const BANNER_SECONDS := 5.0
const BLACKOUT_SECONDS := 15.0
const MILESTONES := [0.25, 0.50, 0.75]
const CAST_SECONDS := 0.42
const STOP_SECONDS := 5.0
const VOID_SECONDS := 15.0

class Slot:
	var dazed := 0.0
	var banner := 0.0
	var shock := 0.0
	var electric := false
	var warp_from := Vector3.ZERO
	var warp_left := 0.0
	var item := ""
	var serial := 0
	var uses := 0
	var casting := ""
	var cast_left := 0.0
	var fatal := false
	var boost := 0.0
	var confused := false
	var step_left := 0.0
	var skip_water := false
	var last_packet := {}

var game
var rng := RandomNumberGenerator.new()
var fx := Effects.new()
var slots: Array[Slot] = []
var drops: Array[Dictionary] = []
var serial := 0
var next_mark := 0
var next_spawn := 30.0
var owner_lane := -1
var power := ""
var power_left := 0.0
var power_center := Vector3.ZERO
var weather := ""
var weather_left := 0.0
var phone_left := 0.0
var refresh_left := 0.0
var feedback: Array[Dictionary] = []
var round_trip := false
var blackout := 0.0
var paint_left := 0.0
var speaker_left := 0.0
var speaker_lane := -1
var books: Array[Dictionary] = []
var thunder_caption := 0.0
var hammer_result := -1
var attachments: Array = []


func setup(main) -> void:
	game = main
	for runner in game.runners:
		var arms := preload("res://scripts/ItemPose.gd").new()
		runner.find_children("*", "Skeleton3D", true, false)[0].add_child(arms)
		arms.setup(runner)
		attachments.append(arms)
	rng.randomize()
	var hud: Control = game.get_node("HUD/Root")
	hud.add_child(fx)
	hud.move_child(fx, 0)
	fx.setup(self)
	reset()


func reset() -> void:
	game.void_audio.reset()
	paint_left = 0.0
	speaker_left = 0.0
	speaker_lane = -1
	for book in books:
		book.node.queue_free()
	books.clear()
	round_trip = false
	blackout = 0.0
	thunder_caption = 0.0
	hammer_result = -1
	for arms in attachments:
		arms.carry(false)
		arms.pose("", 0.0)
	for d in drops:
		d.node.queue_free()
	drops.clear()
	feedback.clear()
	slots.clear()
	for i in 4:
		slots.append(Slot.new())
		var r: Node3D = game.runners[i]
		r.process_mode = PROCESS_MODE_INHERIT
		r.autopilot = false
		r.speed_factor = 1.0
		r.clear_fall()
	next_mark = 0
	next_spawn = 1.0 if game.selected_map == District.Map.ZHICHENG else 30.0
	power = ""
	owner_lane = -1
	power_left = 0.0
	weather = ""
	weather_left = 0.0
	phone_left = 0.0
	refresh_left = 0.0
	_sync_freeze()
	fx.visible = false


func live(lane: int) -> bool:
	if not game.participants.has(lane):
		return false
	var r: Node3D = game.runners[lane]
	return not (r.finished or r.eliminated or r.stunned)


func locked(lane: int) -> bool:
	return slots[lane].dazed > 0.0 or (power != "" and lane != owner_lane and not shielded(lane))


func privileged(lane: int) -> bool:
	return shielded(lane) or (power != "" and lane == owner_lane)


func shielded(lane: int) -> bool:
	return slots[lane].banner > 0.0


func _opponents(lane: int) -> Array[int]:
	var result: Array[int] = []
	for i in game.participants:
		if lane != i and live(i):
			result.append(i)
	return result


func _draw_item(lane: int, from_dice := false) -> String:
	var pool := NAMES.keys()
	pool.erase("dice" if from_dice else "peel")
	if _targets(lane).is_empty():
		for kind in TARGETED:
			pool.erase(kind)
	return pool[rng.randi_range(0, pool.size() - 1)]


func give(lane: int, kind: String) -> void:
	var slot := slots[lane]
	serial += 1
	slot.serial = serial
	slot.item = kind
	slot.uses = 3 if kind == "horn" else 1
	phone_left = 0.0
	_flash(lane, "获得" + NAMES[kind], Color("ffda49"))


func _flash(lane: int, title: String, color: Color) -> void:
	for previous in feedback.duplicate():
		if previous.lane == lane:
			feedback.erase(previous)
	feedback.append({"lane": lane, "text": title, "color": color, "left": 0.85})


func _available(lane: int) -> bool:
	if not game.round_active or game.paused or not game.item_mode_enabled or not live(lane):
		return false
	var s := slots[lane]
	var r: Node3D = game.runners[lane]
	if s.item.is_empty() or s.cast_left > 0 or s.banner > 0 or s.confused or r.fall_left > 0 or r.obstacle_stun_timer > 0:
		return false
	if locked(lane) or power == "stop" or (power != "" and s.item in ["void", "stop"]):
		return false
	return s.item not in TARGETED or not _targets(lane).is_empty()


func _targets(lane: int) -> Array[int]:
	return _opponents(lane).filter(func(i): return not shielded(i))


func request(data: Dictionary) -> void:
	var lane: int = game.phone_to_lane.get(str(data.get("phoneId", "")), -1)
	if lane < 0 or not game.runners[lane].connected:
		return
	if int(data.get("serial", -1)) == slots[lane].serial:
		use(lane, int(data.get("target", 0)) - 1)


func use(lane: int, target := -1) -> bool:
	if not _available(lane):
		return false
	var s := slots[lane]
	var kind := s.item
	if kind in TARGETED and not _targets(lane).has(target):
		return false
	# The committed action, never preview/selection or a passive buff, is the
	# red-light decision point. Rotate serials even for repeat horn presses.
	serial += 1
	s.serial = serial
	s.uses -= 1
	if s.uses == 0:
		s.item = ""
	if kind == "banner":
		s.banner = BANNER_SECONDS
		s.shock = 0.0
		if not round_trip:
			round_trip = true
			for i in game.participants:
				game.runners[i].round_trip = true
	elif kind == "speaker":
		# Switching the music never contributes movement or grants red-light immunity.
		speaker_left = SPEAKER_SECONDS
		speaker_lane = lane
		game.phase_warning_player.stop()
		game.void_audio.start_speaker()
	elif kind in ["stop", "void"]:
		owner_lane = lane
		power = kind
		power_left = STOP_SECONDS if kind == "stop" else VOID_SECONDS
		power_center = game.runners[lane].position + Vector3.UP
		if kind == "void":
			game.void_audio.start()
		_sync_freeze()
	else:
		s.casting = kind
		s.cast_left = HAMMER_CAST if kind == "hammer" else CAST_SECONDS
		s.fatal = game.light_phase == "red" and not privileged(lane)
		match kind:
			"book":
				_throw_book(lane, target)
			"paint":
				paint_left = PAINT_SECONDS
			"horn":
				game._play_phase_warning_beep(true)
			"swap":
				var z: float = game.runners[lane].position.z
				var back: bool = game.runners[lane].returning
				game.runners[lane].position.z = game.runners[target].position.z
				game.runners[lane].set_returning(game.runners[target].returning)
				game.runners[target].position.z = z
				game.runners[target].set_returning(back)
				_flash(target, "交换位置", Color("81eaff"))
			"dice":
				give(lane, _draw_item(lane, true))
			"blackout":
				blackout = BLACKOUT_SECONDS
				game.game_backdrop.refresh(true)
			"warp":
				_teleport(lane)
			"banana":
				s.boost = 15.0
				give(lane, "peel")
			"peel":
				var candidates := _opponents(-1)
				var victim := candidates[rng.randi_range(0, candidates.size() - 1)]
				_spawn_ahead(victim, "peel", 1.0)
	if kind != "horn":
		var title: String = NAMES[kind]
		if kind == "dice": title = "抽到" + NAMES[s.item]
		if kind == "banana": title = "加速 +20%"
		_flash(lane, title, Color("b6fcff"))
		game.sfx.play("click", -6.0, 1.2)
	phone_left = 0.0
	return true


func _throw_book(lane: int, target: int) -> void:
	var node := Props.create("book")
	add_child(node)
	node.position = game.runners[lane].position + Vector3(0.62, 2.3, 0)
	books.append({"node": node, "from": node.position, "target": target, "elapsed": 0.0})


func _fly_books(delta: float) -> void:
	for i in range(books.size() - 1, -1, -1):
		var book := books[i]
		var target: int = book.target
		var node: Node3D = book.node
		book.elapsed += delta
		if live(target) and book.elapsed < BOOK_FLIGHT - 0.000001:
			var t: float = book.elapsed / BOOK_FLIGHT
			var origin: Vector3 = book.from
			var goal: Vector3 = game.runners[target].position + Vector3.UP * 2.0
			node.position = origin.lerp(goal, t) + Vector3.UP * 19.0 * t * (1.0 - t)
			node.rotation = Vector3(-0.6 + TAU * t, sin(t * TAU) * 0.45, TAU * t)
			continue
		node.queue_free()
		books.remove_at(i)
		if live(target) and not shielded(target):
			slots[target].dazed = DAZE_SECONDS
			game.runners[target].current_speed = 0.0
			game.sfx.play("wood", -3.0, 1.33)
			_flash(target, "眩晕 5 秒", Color("ffe574"))
			phone_left = 0.0


func _teleport(lane: int) -> void:
	var r: Node3D = game.runners[lane]
	var s := slots[lane]
	s.warp_from = r.position
	s.warp_left = 0.6
	var current: float = r.get_progress(game.course.START_Z, game.course.FINISH_Z)
	var ahead := rng.randf() < 0.5
	var dest := rng.randf_range(current, 0.9) if ahead and current < 0.9 else rng.randf_range(0, minf(current, 0.9))
	var tracks: Array[int] = []
	for other in _opponents(lane):
		var track: int = game.runners[other].track_index
		if track != r.track_index and track not in tracks:
			tracks.append(track)
	if rng.randf() < 0.5 and not tracks.is_empty():
		r.track_index = tracks[rng.randi_range(0, tracks.size() - 1)]
	r.place_at_progress(minf(dest, 0.9), game.course.FINISH_Z)
	_layout_tracks()


func _layout_tracks() -> void:
	for track in 4:
		var group: Array[int] = []
		for lane in game.participants:
			if game.runners[lane].track_index == track and not game.runners[lane].eliminated:
				group.append(lane)
		var count := group.size()
		for j in count:
			var r: Node3D = game.runners[group[j]]
			var offset := (j - (count - 1) * 0.5) * 2.95 / count
			r.position.x = game.course.LANE_X[track] + offset
			r.visual_root.scale = Vector3.ONE * minf(1.0, 1.42 / count)


func _strike(lane: int) -> void:
	hammer_result = rng.randi_range(0, 3)
	var targets := _opponents(lane)
	match hammer_result:
		0:
			targets = [lane]
		1:
			if not targets.is_empty():
				targets = [targets[rng.randi_range(0, targets.size() - 1)]]
		2:
			targets.append(lane)
		3:
			slots[lane].electric = true
			thunder_caption = 2.65
	for i in targets:
		if live(i) and not shielded(i):
			slots[i].shock = 3.0
	if not targets.is_empty():
		game.sfx.play("break", -8.0, 0.52)
	phone_left = 0.0


func _animate_items(delta: float) -> void:
	for lane in game.participants:
		var s := slots[lane]
		var arms = attachments[lane]
		arms.carry(lane == speaker_lane and live(lane))
		if not live(lane):
			arms.pose("", 0)
			continue
		if power != "stop":
			s.dazed = maxf(0.0, s.dazed - delta)
			if s.dazed < 0.00001: s.dazed = 0.0
			s.warp_left = maxf(0.0, s.warp_left - delta)
			s.shock = maxf(0.0, s.shock - delta)
			if s.shock < 0.00001: s.shock = 0.0
		if s.banner > 0:
			s.banner = maxf(0.0, s.banner - delta)
			if s.banner < 0.00001:
				s.banner = 0.0
				if power == "stop":
					_sync_freeze()
			arms.pose("banner", minf(smoothstep(0, 0.32, BANNER_SECONDS - s.banner), smoothstep(0, 0.2, s.banner)))
		elif s.casting == "hammer":
			arms.pose("hammer", smoothstep(0, 0.47, HAMMER_CAST - s.cast_left))
		elif s.casting == "book":
			arms.pose("throw", 1.0 - s.cast_left / CAST_SECONDS)
		elif s.shock > 0:
			arms.pose("shock", s.shock)
		elif lane == speaker_lane:
			arms.pose("speaker", 1.0)
		else:
			arms.pose("", 0.0)


func _sync_freeze() -> void:
	game.void_audio.frozen = power == "stop"
	game.void_audio.mix_channels()
	for i in game.runners.size():
		game.runners[i].process_mode = PROCESS_MODE_DISABLED if power == "stop" and locked(i) else PROCESS_MODE_INHERIT
	if game.course.districts.has(game.selected_map):
		game.course.districts[game.selected_map].process_mode = PROCESS_MODE_DISABLED if power == "stop" else PROCESS_MODE_INHERIT
	for cue in ["barrel", "spring", "stomp", "wood"]:
		game.sfx.players[cue].stream_paused = power == "stop"


func _end_power() -> void:
	if power == "void":
		game.void_audio.end_effect()
	if power == "void" and live(owner_lane):
		var s := slots[owner_lane]
		s.confused = true
		s.step_left = rng.randf_range(1.0, 5.0)
		game.runners[owner_lane].autopilot = true
		game.runners[owner_lane].auto_run = true
	power = ""
	power_left = 0.0
	owner_lane = -1
	_sync_freeze()
	phone_left = 0.0


func _add_drop(track: int, kind: String, z: float, leg := -1) -> void:
	var node := Props.create(kind, game.selected_map == District.Map.ZHICHENG)
	add_child(node)
	node.position = Vector3(game.course.LANE_X[track], 0.17, z)
	drops.append({"kind": kind, "lane": track, "z": z, "node": node, "touched": {}, "leg": leg})


func _spawn_ahead(lane: int, kind: String, limit: float, air_drop := false) -> void:
	var r: Node3D = game.runners[lane]
	var current: float = r.get_progress(game.course.START_Z, game.course.FINISH_Z)
	if current >= limit:
		return
	# Use total progress to keep return-leg boxes ahead of the intended runner.
	var track: int = r.track_index
	var length: float = (game.course.START_Z - game.course.FINISH_Z) * (2 if r.round_trip else 1)
	var span := limit - current
	var best := current
	var best_gap := -1.0
	for attempt in 24:
		var progress := rng.randf_range(current + minf(1.85 / length, span * 0.55),
			limit - minf(0.6 / length, span * 0.12))
		var pos: float = r.z_for_progress(progress, game.course.FINISH_Z)
		var gap := INF
		for d in drops:
			if d.lane == track and (not air_drop or d.leg == int(r.returning)):
				gap = minf(gap, absf(d.z - pos))
		for spike in game.obstacle_data:
			if spike.lane == track:
				gap = minf(gap, absf(spike.z - pos))
		if gap > best_gap:
			best_gap = gap
			best = progress
		if gap > 1.7:
			break
	var leg := 1 if r.round_trip and best >= 0.5 else 0
	var z: float = r.z_for_progress(best, game.course.FINISH_Z)
	if air_drop and best_gap < 1.48:
		# A stationary pack or a short final stretch can fill every landing spot.
		# Replace only overlapping crates, never a player-thrown peel.
		for d in drops.duplicate():
			if d.kind == "box" and d.lane == track and d.leg == leg and absf(d.z - z) < 1.48:
				d.node.queue_free()
				drops.erase(d)
	_add_drop(track, kind, z, leg)
	if air_drop:
		var crate := drops.back() as Dictionary
		crate.duration = clampf(absf(r.position.z - z) / 2.0, 0.001, Props.FALL_TIME)
		crate.landing = game.round_elapsed + crate.duration
		Props.place_crate(crate.node, game.round_elapsed, 0.0)


func _campus_drop() -> void:
	# A shared track gets one chance even after teleportation. Aim beyond
	# its leader on the current leg, so the box is visible and reachable.
	var leaders := {}
	for lane in game.participants:
		if not live(lane):
			continue
		var r: Node3D = game.runners[lane]
		var distance: float = r.get_progress(game.course.START_Z, game.course.FINISH_Z)
		var limit := 0.5 if r.round_trip and not r.returning else 1.0
		if distance >= limit:
			continue
		if not leaders.has(r.track_index) or leaders[r.track_index].progress < distance:
			leaders[r.track_index] = {"lane": lane, "progress": distance, "limit": limit}
	if leaders.is_empty():
		return
	var selected: Dictionary = leaders.values()[rng.randi_range(0, leaders.size() - 1)]
	_spawn_ahead(selected.lane, "box", selected.limit, true)


func check_spawns() -> void:
	if not game.item_mode_enabled:
		return
	if game.selected_map == District.Map.ZHICHENG:
		while game.round_elapsed + 0.000001 >= next_spawn:
			_campus_drop()
			next_spawn += 1.0
		return
	var first := -1
	var lead := -1.0
	for lane in game.participants:
		if live(lane):
			var dist: float = game.runners[lane].get_progress(game.course.START_Z, game.course.FINISH_Z)
			if dist > lead:
				first = lane
				lead = dist
	while next_mark < MILESTONES.size() and lead >= MILESTONES[next_mark]:
		var candidates := _opponents(first)
		if not candidates.is_empty():
			var lane := candidates[rng.randi_range(0, candidates.size() - 1)]
			_spawn_ahead(lane, "box", MILESTONES[next_mark] + 0.15)
		next_mark += 1
	while game.round_elapsed + 0.000001 >= next_spawn:
		for lane in game.participants:
			if live(lane):
				_spawn_ahead(lane, "box", 1.0)
		next_spawn += 30.0


func _clear_water() -> void:
	for d in drops.duplicate():
		if d.kind == "water":
			d.node.queue_free()
			drops.erase(d)


func update_weather() -> void:
	var time: float = game.round_elapsed + 0.000001
	var new_weather := ""
	weather_left = 0.0
	if game.selected_map == District.Map.GUSHAN and time >= 20.0:
		var t := fmod(time, 20.0)
		if t < 10.0:
			new_weather = "rain"
			weather_left = 10.0 - t
		elif t < 15.0:
			new_weather = "sun"
			weather_left = 15.0 - t
	elif game.selected_map == District.Map.YANTAI and time >= 30.0:
		var t := fmod(time, 30.0)
		if t < 20.0:
			new_weather = "wind"
			weather_left = 20.0 - t
	if new_weather == weather:
		return
	weather = new_weather
	if weather == "rain":
		_clear_water()
		for lane in 4:
			for half in 2:
				var dist := rng.randf_range(1.5, 14.7) + half * 15.5
				_add_drop(lane, "water", game.course.START_Z - dist)
	elif weather != "sun":
		_clear_water()
	phone_left = 0.0


func touch(lane: int, old_z: float) -> void:
	var r: Node3D = game.runners[lane]
	if not live(lane) or r.fall_left > 0:
		return
	for d in drops.duplicate():
		if d.has("landing") and game.round_elapsed < d.landing:
			continue
		if d.lane != r.track_index or d.touched.has(lane):
			continue
		if shielded(lane) and d.kind != "box":
			continue
		if d.leg >= 0 and d.leg != int(r.returning):
			continue
		var radius := 0.58 if d.kind == "water" else 0.3
		if d.z < minf(old_z, r.position.z) - radius or d.z > maxf(old_z, r.position.z) + radius:
			continue
		if d.kind == "water":
			d.touched[lane] = true
			if slots[lane].skip_water:
				slots[lane].skip_water = false
				_flash(lane, "水潭免疫", Color("8ff7ff"))
				continue
			slots[lane].skip_water = true
			r.slip(true)
			game.sfx.play("spring", -8.0, 0.8)
			break
		drops.erase(d)
		d.node.queue_free()
		if d.kind == "peel":
			r.slip(false)
			game.sfx.play("spring", -8.0, 1.2)
			break
		give(lane, _draw_item(lane))
		game.sfx.play("click", -6.0, 1.45)


func move(lane: int, delta: float, can_move: bool) -> void:
	var r: Node3D = game.runners[lane]
	var s := slots[lane]
	var frozen := power == "stop"
	if frozen and locked(lane):
		return
	if not frozen and not locked(lane) and s.confused and live(lane):
		s.step_left -= delta
		if s.step_left <= 0.0:
			s.step_left = rng.randf_range(1.0, 5.0)
			r.auto_run = not r.auto_run
	var before: float = r.position.z
	var falling: bool = r.fall_left > 0.0
	var wind := weather == "wind" and not frozen
	r.speed_factor = (1.2 if s.boost > 0 else 1.0) * (0.5 if wind else 1.0)
	if locked(lane):
		r.current_speed = 0.0
	r.update_runner(delta, (can_move or privileged(lane)) and not locked(lane), game.course.FINISH_Z)
	if not game.round_active or not live(lane) or frozen:
		return
	if wind and not locked(lane) and not falling and r.obstacle_stun_timer <= 0 and not r.input_active():
		r.current_speed = 0.0
		r.position.z = before
		r.retreat(delta * r.MAX_SPEED * 0.5, game.course.FINISH_Z)
	touch(lane, before)


func tick_world(delta: float) -> void:
	if paint_left > 0:
		paint_left -= delta
		if paint_left < 0.00001: paint_left = 0.0
	if speaker_left > 0:
		speaker_left -= delta
		if speaker_left < 0.00001:
			speaker_left = 0.0
			speaker_lane = -1
			game.void_audio.end_speaker()
	blackout = maxf(0.0, blackout - delta)
	if blackout < 0.00001: blackout = 0.0
	thunder_caption = maxf(0.0, thunder_caption - delta)
	var sky: ShaderMaterial = game.get_node("WorldEnvironment").environment.sky.sky_material
	sky.set_shader_parameter("race_time", game.round_elapsed)
	update_weather()
	for d in drops:
		if d.leg >= 0 and round_trip:
			d.node.visible = false
			for lane in game.participants:
				var r: Node3D = game.runners[lane]
				if live(lane) and r.track_index == d.lane and int(r.returning) == d.leg:
					d.node.visible = true
		if d.kind == "box":
			var fall: float = 1.0 + (game.round_elapsed - d.landing) / d.duration if d.has("landing") else 2.0
			Props.place_crate(d.node, game.round_elapsed, fall)
	for lane in game.participants:
		var slot := slots[lane]
		slot.boost = maxf(0.0, slot.boost - delta)
		if slot.cast_left > 0.0:
			slot.cast_left = maxf(0.0, slot.cast_left - delta)
			if slot.cast_left <= 0.000001:
				if slot.casting == "hammer" and live(lane):
					_strike(lane)
				slot.cast_left = 0.0
				slot.casting = ""
				if slot.fatal and not game.runners[lane].eliminated:
					game.runners[lane].eliminate("item")
					game.sfx.play("break", -4.0)
				slot.fatal = false
				phone_left = 0.0


func end_frame(delta: float) -> void:
	_animate_items(delta)
	if power != "stop" and not books.is_empty():
		_fly_books(delta)
	if power != "":
		power_left -= delta
		if power_left < 0.000001:
			_end_power()
	for f in feedback.duplicate():
		if power != "stop" or f.lane == owner_lane:
			f.left -= delta
		if f.left <= 0.0:
			feedback.erase(f)
	fx.refresh()
	phone_left -= delta
	refresh_left -= delta
	if phone_left <= 0.0:
		send_states(refresh_left <= 0.0)


func status(lane: int) -> String:
	var r: Node3D = game.runners[lane]
	var s := slots[lane]
	if r.eliminated: return "已出局"
	if game.paused: return "已暂停"
	if s.fatal: return "红灯使用 · 即将出局"
	if s.dazed > 0: return "眩晕 %d秒" % ceili(s.dazed)
	if shielded(lane): return "横幅保护 %d秒" % ceili(s.banner)
	if s.shock > 0: return "雷击算动 %d秒" % ceili(s.shock)
	if power == "stop":
		return ("时间停止" if privileged(lane) else "时间冻结") + " %d秒" % ceili(power_left)
	if r.fall_left > 0:
		return "滑退 · 免判" if r.water_slide else "摔倒 · 算动"
	if power == "void":
		return ("无量空处" if privileged(lane) else "发呆") + " %d秒" % ceili(power_left)
	if s.confused: return "失神 · 自动行动"
	if s.cast_left > 0: return "正在使用"
	if lane == speaker_lane: return "音响播放 %d秒" % ceili(speaker_left)
	if s.electric: return "雷神之力 · 闪电脚步"
	if s.boost > 0: return "加速 %d秒" % ceili(s.boost)
	if weather == "wind": return "台风 · 停下会倒退"
	if weather == "rain": return "暴雨 · 小心水潭"
	if weather == "sun": return "放晴 · 水潭尚未干"
	if blackout > 0: return "拉闸 %d秒" % ceili(blackout)
	if round_trip: return "返程 · 跑回起点" if r.returning else "折返赛 · 先到对面"
	return ""


func send_states(force := false) -> void:
	phone_left = 0.1
	if force:
		refresh_left = 1.0
	if not game.round_active or not game.item_mode_enabled:
		return
	for lane in game.participants:
		var s := slots[lane]
		var targets: Array = []
		if s.item in TARGETED:
			for other in _targets(lane):
				targets.append({"lane": other + 1, "name": game.lane_names[other]})
		var packet := {
			"type": "item-state", "phoneId": game.lane_phone_ids[lane],
			"serial": s.serial, "item": s.item, "uses": s.uses, "targets": targets,
			"status": status(lane), "enabled": _available(lane),
			"red": game.light_phase == "red", "protected": privileged(lane),
			"track": game.runners[lane].track_index + 1, "trip": round_trip, "returning": game.runners[lane].returning
		}
		if force or packet != s.last_packet:
			game._send_game_message(packet)
			s.last_packet = packet
