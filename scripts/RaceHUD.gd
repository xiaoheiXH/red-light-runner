extends "res://scripts/MatchArt.gd"

const LIGHTS := [Color("ff455a"), Color("ffca32"), Color("43fda0")]
const PHASES := ["red", "warning", "green"]
const WORDS := ["不许动", "准备停", "摆臂跑"]
const CAPTIONS := ["红灯   保持静止", "黄灯   准备停下", "绿灯   摆臂前进"]
const ITEM_ATLAS = preload("res://assets/ui/item-icons.png")
const ICON_ORDER := ["swap", "horn", "banana", "peel", "stop", "void", "hammer", "banner",
	"dice", "blackout", "warp", "book", "paint", "speaker", "box", "finish"]
const ICON_CELL := 160
var game
var active := 0
var next_draw := 0
@onready var signal_lamp: Control = $TrafficLight2D
@onready var phase: Control = $PhasePanel
@onready var bottom: Control = $BottomBar
@onready var pause_button: Button = $Pause


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	action(pause_button, Color("e5f1ff"))
	signal_lamp.draw.connect(_draw_signal)
	phase.draw.connect(_draw_caption)
	bottom.draw.connect(_draw_metrics)
	resized.connect(refresh.bind(true))


func refresh(force := false) -> void:
	if game == null:
		return
	var lamp := maxi(PHASES.find(game.light_phase), 0)
	var now := Time.get_ticks_msec()
	if not force and active == lamp and now < next_draw:
		return
	active = lamp
	next_draw = now + 32
	queue_redraw()
	signal_lamp.queue_redraw()
	phase.queue_redraw()
	bottom.queue_redraw()


func _draw() -> void:
	if game == null:
		return
	draw_set_transform(Vector2(30, roundf(size.y * .5) - 178))
	box(Rect2(0, 5, 266, 359), INK, 24)
	box(Rect2(0, 0, 266, 359), PANEL, 24, EDGE, 2)
	draw_texture_rect(STAR, Rect2(17, 15, 27, 27), false)
	label(Vector2(52, 37), "选手进度", 21)
	var mode := "道具赛" if game.item_mode_enabled else "纯净赛"
	if game.item_mode_enabled and game.selected_map == game.District.Map.ZHICHENG:
		mode = "每秒 1 个道具"
	label(Vector2(135, 35), "折返 · 63 米" if game.items.round_trip else mode, 16, GOLD, 112)
	for lane in 4:
		_lane(lane)
	draw_set_transform(Vector2(31, size.y - 124))
	box(Rect2(0, 0, 264, 93), PANEL, 19, EDGE, 2)
	label(Vector2(18, 30), game.District.TITLES[game.selected_map] + "  /  用时", 16, MIST)
	number(Vector2(16, 70), "%02d:%02d.%01d" % [int(game.round_elapsed / 60.0), int(game.round_elapsed) % 60, int(game.round_elapsed * 10) % 10], 26, PAPER)
	var online: bool = game.connected
	draw_circle(Vector2(168, 24), 5, LIGHTS[2] if online else GOLD)
	label(Vector2(180, 30), "已连接" if online else "重连中", 15, MIST)
	draw_set_transform(Vector2.ZERO)
	if game.item_mode_enabled and game.barrel_warning_left > 0 and game.items.blackout <= 0:
		_draw_barrel_warning()
	for lane in game.participants:
		var runner: Node3D = game.runners[lane]
		if runner.eliminated:
			continue
		var pos: Vector2 = game.camera.unproject_position(runner.position + Vector3.UP * 3.9)
		pos = pos.round()
		var slot = game.items.slots[lane]
		if slot.banner > 0 or slot.casting == "hammer" or slot.dazed > 0:
			pos.y -= 34.0
		for other in game.participants:
			var sibling: Node3D = game.runners[other]
			if other < lane and sibling.track_index == runner.track_index and absf(sibling.position.z - runner.position.z) < 2.2:
				pos.y -= 20
		if runner.fall_left > 0:
			var word := "滑退" if runner.water_slide else "摔倒"
			label(pos + Vector2(-40, -6), word, 16, ICE if runner.water_slide else GOLD, 80, HORIZONTAL_ALIGNMENT_CENTER, 5)
		elif runner.obstacle_stun_timer > 0.0:
			label(pos + Vector2(-35, -6), "跺脚！", 16, GOLD, 70, HORIZONTAL_ALIGNMENT_CENTER, 5)
		else:
			var tint: Color = game.LANE_COLORS[lane]
			box(Rect2(pos + Vector2(-17,-23), Vector2(34,19)), INK, 7, tint, 1)
			number(pos + Vector2(-17,-9), "P%d" % (lane+1), 12, tint, 34)
	if game.paused:
		draw_rect(Rect2(Vector2.ZERO, size), Color("07082999"))


func _item_slot(lane: int, y: int) -> void:
	var slot = game.items.slots[lane]
	var runner: Node3D = game.runners[lane]
	var kind: String = slot.item
	if runner.eliminated or runner.stunned:
		return
	if runner.finished:
		kind = "finish"
	var empty := kind.is_empty()
	var index := ICON_ORDER.find("box" if empty else kind)
	if index < 0:
		return
	var source := Rect2((index % 4) * ICON_CELL, floori(index / 4.0) * ICON_CELL, ICON_CELL, ICON_CELL)
	var rect := Rect2(194, y + 8, 50, 50)
	box(rect, Color("151a3e"), 12, Color("454d79"), 1)
	draw_texture_rect_region(ITEM_ATLAS, rect.grow(-7 if empty else -1), source,
		Color(1, 1, 1, 0.22 if empty else 1.0))
	if kind == "horn":
		var at := Vector2(238, y + 51)
		draw_circle(at, 11, INK, true, -1, true)
		draw_circle(at, 9, GOLD, true, -1, true)
		label(at + Vector2(-9, 5), str(slot.uses), 14, INK, 18)


func _lane(lane: int) -> void:
	var runner: Node3D = game.runners[lane]
	var color: Color = game.LANE_COLORS[lane]
	var y := 56 + lane * 74
	var progress: float = runner.get_progress(game.course.START_Z, game.course.FINISH_Z)
	var playing: bool = runner.participating
	var ink := color if playing else Color("7986aa")
	box(Rect2(13, y, 240, 66), Color("272e59") if playing else Color("1f2449"), 13)
	number(Vector2(24, y + 24), "P%d" % (lane + 1), 16, ink)
	if not playing:
		label(Vector2(72, y + 25), "未参赛", 16, ink)
		bar(Vector2(25, y + 42), 216, 0, ink)
		return
	var nickname: String = game.lane_names[lane] if game.lane_assigned[lane] else "体验选手"
	var status := "%d%%" % floori(progress * 100.0)
	if runner.eliminated:
		status = "撞桶" if runner.elimination_reason == "barrel" else "犯规"
		ink = LIGHTS[0]
	elif runner.stunned:
		status = "掉线"
		ink = GOLD
	elif game.items.shielded(lane):
		status = "抗议 %d" % ceili(game.items.slots[lane].banner)
	elif game.items.slots[lane].dazed > 0:
		status = "眩晕 %d" % ceili(game.items.slots[lane].dazed)
		ink = GOLD
	elif game.items.slots[lane].shock > 0:
		status = "雷击 %d" % ceili(game.items.slots[lane].shock)
		ink = ICE
	elif runner.fall_left > 0:
		status = "滑退免判" if runner.water_slide else "摔倒"
		ink = GOLD
	elif game.items.locked(lane):
		status = "冻结" if game.items.power == "stop" else "发呆"
	elif game.items.privileged(lane):
		status = "自由行动"
	elif runner.autopilot:
		status = "失神"
	elif game.items.slots[lane].fatal:
		status = "红灯使用"
		ink = LIGHTS[0]
	elif game.items.slots[lane].boost > 0.0:
		status = "加速 %d" % ceili(game.items.slots[lane].boost)
	elif runner.obstacle_stun_timer > 0.0:
		status = "跺脚"
		ink = GOLD
	elif runner.finished:
		status = "冲线"
	elif runner.returning:
		status = "返 %d%%" % floori(progress * 100.0)
	elif active == 0 and game.red_movement_seconds[lane] > 0:
		status = "%.2f 秒" % game.red_movement_seconds[lane]
		ink = LIGHTS[0]
	elif game.items.speaker_lane == lane:
		status = "音响 %d" % ceili(game.items.speaker_left)
		ink = ICE
	var right := 184 if game.item_mode_enabled else 241
	var status_width := get_theme_default_font().get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	label(Vector2(65, y + 24), short_name(nickname, right - 73 - status_width, 16), 16)
	label(Vector2(right - 75, y + 25), status, 16, ink, 75, HORIZONTAL_ALIGNMENT_RIGHT)
	bar(Vector2(25, y + 42), right - 25, progress, ink)
	if game.item_mode_enabled:
		_item_slot(lane, y)


func _draw_barrel_warning() -> void:
	var left: bool = game.barrel_origin < 0
	var center: Vector2 = game.camera.unproject_position(Vector3(game.barrel_origin, 1.15, game.barrel_spawn_z))
	var pos := center + Vector2(-31, -47)
	box(Rect2(pos, Vector2(62, 31)), GOLD, 10, INK, 3)
	var seconds := ceili(game.barrel_warning_left)
	label(pos + Vector2(0, 22), "%d秒 >" % seconds if left else "< %d秒" % seconds, 16, INK, 62)
	draw_colored_polygon(PackedVector2Array([center + Vector2(-6, -18), center + Vector2(6, -18), center + Vector2(0, -10)]), GOLD)


func _paint_signal(c: Control) -> void:
	# Keep the top cap of the red bulb and bottom cap of the green bulb readable.
	var purple := Color("8835df")
	var pink := Color("ff418f")
	var lemon := Color("ffed76")
	var spread: float = smoothstep(0.0, 0.55, game.items.PAINT_SECONDS - game.items.paint_left)
	for spot in [Vector3(-8, 56, 7), Vector3(143, 20, 10), Vector3(171, 64, 5),
			Vector3(-23, 170, 8), Vector3(166, 261, 10), Vector3(-10, 301, 6)]:
		c.draw_circle(Vector2(spot.x, spot.y), spot.z, purple, true, -1, true)
	for drop in [Vector3(21, 72, 19), Vector3(48, 48, 10), Vector3(125, 89, 16), Vector3(151, 42, 8)]:
		var end := Vector2(drop.x, 218 + drop.y * spread)
		c.draw_line(Vector2(drop.x, 193), end, purple, drop.z, true)
		c.draw_circle(end, drop.z * 0.54, purple, true, -1, true)
	# Overlapping rounded strokes form a solid, irregular splash across the glass.
	for spot in [Vector3(44, 93, 44), Vector3(82, 94, 48), Vector3(125, 89, 49),
			Vector3(83, 161, 93), Vector3(42, 214, 50), Vector3(82, 225, 50),
			Vector3(118, 220, 48), Vector3(146, 195, 36), Vector3(22, 189, 36)]:
		c.draw_circle(Vector2(spot.x, spot.y), spot.z, purple, true, -1, true)
	for stroke in [Vector3(11, 138, 119), Vector3(6, 180, 157), Vector3(30, 219, 128), Vector3(75, 235, 71)]:
		var a := Vector2(stroke.x, stroke.y)
		var b := a + Vector2(stroke.z, -stroke.z * 0.39)
		c.draw_line(a, b, pink, 41.0, true)
		c.draw_circle(a, 20.5, pink, true, -1, true)
		c.draw_circle(b, 20.5, pink, true, -1, true)
	for spot in [Vector3(24, 92, 7), Vector3(-12, 112, 6), Vector3(147, 62, 6),
			Vector3(169, 175, 5), Vector3(131, 251, 8), Vector3(32, 253, 4)]:
		c.draw_circle(Vector2(spot.x, spot.y), spot.z, pink, true, -1, true)
	for center in [Vector2(52, 150), Vector2(106, 135)]:
		for dir in [Vector2(10, 9), Vector2(7, -12)]:
			c.draw_line(center - dir, center + dir, lemon, 8, true)
	c.draw_arc(Vector2(83, 164), 43, 0.13, 2.55, 28, lemon, 8, true)
	c.draw_line(Vector2(113, 172), Vector2(136, 166), lemon, 7, true)


func _draw_signal() -> void:
	if game == null:
		return
	var c := signal_lamp
	var tint: Color = LIGHTS[active]
	if game.items.blackout > 0:
		var point := Vector2(81, 64 + 97 * active)
		for radius in [72, 60, 49]:
			c.draw_circle(point, radius, Color(tint, 0.09), true, -1, true)
		c.draw_circle(point, 37, tint, true, -1, true)
		c.draw_circle(point + Vector2(-10, -11), 7, Color.WHITE, true, -1, true)
		if game.items.paint_left > 0: _paint_signal(c)
		return
	var frame := StyleBoxFlat.new()
	frame.bg_color = INK
	frame.set_corner_radius_all(48)
	frame.set_border_width_all(4)
	frame.border_color = Color("888fb7")
	frame.shadow_color = Color("0d123483")
	frame.shadow_offset = Vector2(0, 8)
	frame.shadow_size = 10
	c.draw_style_box(frame, Rect2(0, 0, 162, 393))
	for i in 3:
		var p := Vector2(81, 64 + 97 * i)
		var light: Color = LIGHTS[i]
		var on := active == i
		c.draw_circle(p, 47, Color("323b62"), true, -1, true)
		c.draw_circle(p, 43, Color("060c20"), true, -1, true)
		if on:
			for r in [54, 48, 42]:
				c.draw_circle(p, r, Color(light, 0.10), true, -1, true)
		c.draw_circle(p, 36, light if on else light.darkened(.77), true, -1, true)
		c.draw_arc(p, 33, 0.20, 2.8, 28, Color("09112c45"), 4, true)
		c.draw_arc(p, 27, 3.56, 4.68, 20, Color(Color.WHITE, .8 if on else .08), 5, true)
		c.draw_circle(p + Vector2(-10,-11), 6, Color(Color.WHITE, .68 if on else .06), true, -1, true)
	if game.items.paint_left > 0:
		_paint_signal(c)
		c.draw_string(get_theme_default_font(), Vector2(0, 349), "染料 %d 秒" % ceili(game.items.paint_left), HORIZONTAL_ALIGNMENT_CENTER, 162, 22, PAPER)
		return
	c.draw_string(get_theme_default_font(), Vector2(0, 351), WORDS[active], HORIZONTAL_ALIGNMENT_CENTER, 162, 29, tint)
	var rule := ["累计动作超过 0.5 秒出局", "黄灯时仍可前进", "手持手机，原地摆臂"][active] as String
	c.draw_string_outline(get_theme_default_font(), Vector2(-49, 438), rule, HORIZONTAL_ALIGNMENT_CENTER, 260, 17, 5, INK)
	c.draw_string(get_theme_default_font(), Vector2(-49, 438), rule, HORIZONTAL_ALIGNMENT_CENTER, 260, 17, PAPER)


func _draw_caption() -> void:
	if game == null or game.items.blackout > 0:
		return
	var tint: Color = LIGHTS[active]
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.border_color = tint
	style.set_border_width_all(2)
	style.set_corner_radius_all(26)
	phase.draw_style_box(style, Rect2(0, 0, 306, 52))
	phase.draw_string(get_theme_default_font(), Vector2(10, 35), CAPTIONS[active], HORIZONTAL_ALIGNMENT_CENTER, 204, 24, tint)
	phase.draw_string(get_theme_default_font(), Vector2(205, 34), "%d 秒" % ceili(game._phase_remaining()), HORIZONTAL_ALIGNMENT_CENTER, 87, 22, PAPER)


func _draw_metrics() -> void:
	if game == null:
		return
	var lane: int = game.focus_lane
	var runner: Node3D = game.runners[lane]
	var tint: Color = game.LANE_COLORS[lane]
	var info: Dictionary = game.get_meta("last_telemetry", {})
	var progress: float = runner.get_progress(game.course.START_Z, game.course.FINISH_Z)
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL
	style.set_corner_radius_all(18)
	bottom.draw_style_box(style, Rect2(0, 0, 590, 64))
	var state := "跑步中" if runner.input_active() else "静止"
	if game.items.slots[lane].cast_left > 0: state = "使用中"
	if runner.fall_left > 0: state = "滑退中" if runner.water_slide else "摔倒中"
	if game.items.locked(lane): state = "冻结中" if game.items.power == "stop" else "发呆中"
	if runner.autopilot: state = "失神中"
	if runner.obstacle_stun_timer > 0: state = "跺脚中"
	if game.items.slots[lane].dazed > 0: state = "眩晕中"
	if runner.stunned: state = "已掉线"
	if runner.eliminated: state = "已出局"
	if runner.finished: state = "已冲线"
	var total: float = (game.course.START_Z - game.course.FINISH_Z) * (2 if runner.round_trip else 1)
	var stats := "P%d  %s      置信度 %d%%      步频 %.2f Hz      %.1f / %.1f 米" % [
		lane + 1, state, roundi(float(info.get("confidence", 0)) * 100.0), float(info.get("cadenceHz", 0)),
		progress * total, total,
	]
	bottom.draw_string(get_theme_default_font(), Vector2(0, 29), stats, HORIZONTAL_ALIGNMENT_CENTER, 590, 16, PAPER)
	bottom.draw_line(Vector2(24, 46), Vector2(566, 46), INK, 7)
	if progress > 0.0:
		bottom.draw_line(Vector2(24, 46), Vector2(24 + 542 * progress, 46), tint, 7)
