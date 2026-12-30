extends "res://scripts/MatchArt.gd"

const LIGHTS := [Color("ff455a"), Color("ffca32"), Color("43fda0")]
const PHASES := ["red", "warning", "green"]
const WORDS := ["不许动", "准备停", "摆臂跑"]
const CAPTIONS := ["红灯   保持静止", "黄灯   准备停下", "绿灯   摆臂前进"]
var game
var active := 0
var next_draw := 0
@onready var signal_lamp: Control = $TrafficLight2D
@onready var phase: Control = $PhasePanel
@onready var bottom: Control = $BottomBar
@onready var pause_button: Button = $Pause


func _ready() -> void:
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
	label(Vector2(157, 35), "道具赛" if game.item_mode_enabled else "纯净赛", 16, GOLD, 88)
	for lane in 4:
		_lane(lane)
	draw_set_transform(Vector2(31, size.y - 124))
	box(Rect2(0, 0, 264, 93), PANEL, 19, EDGE, 2)
	label(Vector2(18, 30), "比赛用时", 16, MIST)
	number(Vector2(16, 70), "%02d:%02d.%01d" % [int(game.round_elapsed / 60.0), int(game.round_elapsed) % 60, int(game.round_elapsed * 10) % 10], 26, PAPER)
	var online: bool = game.connected
	draw_circle(Vector2(168, 24), 5, LIGHTS[2] if online else GOLD)
	label(Vector2(180, 30), "已连接" if online else "重连中", 15, MIST)
	draw_set_transform(Vector2.ZERO)
	if game.item_mode_enabled and game.barrel_warning_left > 0:
		_draw_barrel_warning()
	for lane in game.participants:
		var runner: Node3D = game.runners[lane]
		if runner.eliminated:
			continue
		var pos: Vector2 = game.camera.unproject_position(runner.position + Vector3.UP * 3.9)
		pos = pos.round()
		if runner.obstacle_stun_timer > 0.0:
			label(pos + Vector2(-35, -6), "跺脚！", 16, GOLD, 70, HORIZONTAL_ALIGNMENT_CENTER, 5)
		else:
			var tint: Color = game.LANE_COLORS[lane]
			box(Rect2(pos + Vector2(-17,-23), Vector2(34,19)), INK, 7, tint, 1)
			number(pos + Vector2(-17,-9), "P%d" % (lane+1), 12, tint, 34)
	if game.paused:
		draw_rect(Rect2(Vector2.ZERO, size), Color("07082999"))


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
	label(Vector2(68, y + 24), short_name(nickname, 97, 16), 16)
	var status := "%d%%" % floori(progress * 100.0)
	if runner.eliminated:
		status = "撞桶" if runner.elimination_reason == "barrel" else "犯规"
		ink = LIGHTS[0]
	elif runner.stunned:
		status = "掉线"
		ink = GOLD
	elif runner.obstacle_stun_timer > 0.0:
		status = "跺脚"
		ink = GOLD
	elif runner.finished:
		status = "冲线"
	elif active == 0 and game.red_movement_seconds[lane] > 0:
		status = "%.2f 秒" % game.red_movement_seconds[lane]
		ink = LIGHTS[0]
	label(Vector2(166, y + 25), status, 16, ink, 75, HORIZONTAL_ALIGNMENT_RIGHT)
	bar(Vector2(25, y + 42), 216, progress, ink)


func _draw_barrel_warning() -> void:
	var left: bool = game.barrel_origin < 0
	var center: Vector2 = game.camera.unproject_position(Vector3(game.barrel_origin, 1.15, game.barrel_spawn_z))
	var pos := center + Vector2(-31, -47)
	box(Rect2(pos, Vector2(62, 31)), GOLD, 10, INK, 3)
	var seconds := ceili(game.barrel_warning_left)
	label(pos + Vector2(0, 22), "%d秒 >" % seconds if left else "< %d秒" % seconds, 16, INK, 62)
	draw_colored_polygon(PackedVector2Array([center + Vector2(-6, -18), center + Vector2(6, -18), center + Vector2(0, -10)]), GOLD)


func _draw_signal() -> void:
	if game == null:
		return
	var c := signal_lamp
	var tint: Color = LIGHTS[active]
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
	c.draw_string(get_theme_default_font(), Vector2(0, 351), WORDS[active], HORIZONTAL_ALIGNMENT_CENTER, 162, 29, tint)
	var rule := ["累计动作超过 0.5 秒出局", "黄灯时仍可前进", "手持手机，原地摆臂"][active] as String
	c.draw_string_outline(get_theme_default_font(), Vector2(-49, 438), rule, HORIZONTAL_ALIGNMENT_CENTER, 260, 17, 5, INK)
	c.draw_string(get_theme_default_font(), Vector2(-49, 438), rule, HORIZONTAL_ALIGNMENT_CENTER, 260, 17, PAPER)


func _draw_caption() -> void:
	if game == null:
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
	if runner.obstacle_stun_timer > 0: state = "跺脚中"
	if runner.stunned: state = "已掉线"
	if runner.eliminated: state = "已出局"
	if runner.finished: state = "已冲线"
	var stats := "P%d  %s      置信度 %d%%      步频 %.2f Hz      %.1f / %.1f 米" % [
		lane + 1, state, roundi(float(info.get("confidence", 0)) * 100.0), float(info.get("cadenceHz", 0)),
		progress * (game.course.START_Z - game.course.FINISH_Z), game.course.START_Z - game.course.FINISH_Z,
	]
	bottom.draw_string(get_theme_default_font(), Vector2(0, 29), stats, HORIZONTAL_ALIGNMENT_CENTER, 590, 16, PAPER)
	bottom.draw_line(Vector2(24, 46), Vector2(566, 46), INK, 7)
	if progress > 0.0:
		bottom.draw_line(Vector2(24, 46), Vector2(24 + 542 * progress, 46), tint, 7)
