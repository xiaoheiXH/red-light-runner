extends "res://scripts/MatchArt.gd"

const Podium = preload("res://scripts/Podium.gd")
const STAGE_ORIGIN := Vector2(-432, 92)
const PITCH := 264
const TOP := [311, 351, 373]
const MEDALS := [Color("ffda47"), Color("d0e9ff"), Color("ffa978")]
const SHADE := [Color("d88317"), Color("6889c0"), Color("c05c39")]
const LANE_NAMES := ["绿色机器人", "黄色机器人", "蓝色机器人", "橙色机器人"]
const CONFETTI := [GOLD, PAPER, Color("65dfff"), Color("ff8495"), Color("71f1ac")]

@onready var again: Button = $Again
@onready var leave: Button = $Leave
var entries: Array
var colors: Array
var winner := -1
var duration := 0.0
var opening: Tween
var stage: Podium
var celebration_time := 0.0


func _ready() -> void:
	action(again, GOLD)
	action(leave, Color("deecff"))
	resized.connect(_layout)
	visibility_changed.connect(_on_visibility_changed)


func present(ranking: Array, lane_colors: Array, winner_lane: int, seconds: float) -> void:
	_clear_stage()
	entries = ranking
	colors = lane_colors
	winner = winner_lane
	duration = seconds
	celebration_time = 0.0
	if winner >= 0:
		stage = Podium.new()
		add_child(stage)
		for index in mini(3, entries.size()):
			var lane := int(entries[index].lane) - 1
			stage.add_athlete(lane, colors[lane], index + 1, _step_top(index) - STAGE_ORIGIN)
	show()
	_layout()
	modulate.a = 0.0
	opening = create_tween()
	opening.tween_property(self, "modulate:a", 1.0, 0.22)
	if stage:
		opening.parallel().tween_method(_animate_confetti, 0.0, 1.0, 2.4)
	queue_redraw()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_clear_stage()


func _clear_stage() -> void:
	if opening:
		opening.kill()
	if stage:
		stage.queue_free()
		stage = null


func _animate_confetti(t: float) -> void:
	celebration_time = t
	queue_redraw()


func _layout() -> void:
	var center := (size * .5).round()
	var y := _buttons_y()
	again.position = center + Vector2(-239, y)
	leave.position = center + Vector2(34, y)
	queue_redraw()


func _buttons_y() -> int:
	if winner < 0:
		return 44 + entries.size() * 36
	return 253 if entries.size() == 4 else 204


func _step_top(index: int) -> Vector2:
	# Keep single and two-player podiums centred without vacant places.
	var x: float = [0, -PITCH, PITCH][index]
	if entries.size() == 2:
		x += PITCH * 0.5
	return Vector2(x, TOP[index])


func _draw() -> void:
	if entries.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("090f33ce"))
	var center := (size * .5).round()
	draw_set_transform(center)
	if winner < 0:
		_draw_distance_ranking()
		return

	var origin := center - Vector2(0, 360 if entries.size() == 4 else 332)
	draw_set_transform(origin)
	_draw_spotlight(origin)
	_draw_title()
	for i in mini(3, entries.size()):
		_draw_step(i)
	if stage:
		draw_texture(stage.get_texture(), STAGE_ORIGIN)
	_draw_crown(_step_top(0) - Vector2(0, 171))
	if entries.size() == 4:
		_draw_row(entries[3], 527, 782)
	_draw_confetti(origin)


func _draw_spotlight(origin: Vector2) -> void:
	var focus := _step_top(0) - Vector2(0, 20)
	# Dim the finish line directly behind the figures.
	for i in 36:
		var a := TAU * i / 36.0
		var b := TAU * (i + 1) / 36.0
		draw_polygon(PackedVector2Array([
			focus, focus + Vector2.from_angle(a) * 620, focus + Vector2.from_angle(b) * 620
		]), PackedColorArray([Color("252158f2"), Color("25215800"), Color("25215800")]))
	# A soft fan of light behind the winner. Keep the lake visible at the sides.
	for i in range(-5, 6):
		var direction := Vector2.UP.rotated(i * 0.30)
		draw_polygon(PackedVector2Array([
			focus, focus + direction.rotated(-0.085) * 640, focus + direction.rotated(0.085) * 640
		]), PackedColorArray([Color("ffe29228"), Color.TRANSPARENT, Color.TRANSPARENT]))
	for sign_x in [-1, 1]:
		var p := focus + Vector2(365 * sign_x, -origin.y - 50)
		draw_colored_polygon(PackedVector2Array([
			p, p + Vector2(65 * sign_x, 0), focus + Vector2(161 * sign_x, 90),
			focus + Vector2(-40 * sign_x, 70)
		]), Color("ffeeb00b"))


func champion_title() -> String:
	if winner < 0:
		return "无人冲线"
	var first: Dictionary = entries[0]
	# Two phones may both report the same platform. A player's lane and
	# robot colour are the same identifiers they saw at calibration.
	var display_name := str(first.name).strip_edges()
	if display_name.is_empty() or display_name.begins_with("手机 · "):
		display_name = LANE_NAMES[winner]
	return "本局冠军   P%d  %s" % [first.lane, short_name(display_name, 334, 42)]


func _draw_title() -> void:
	var text := champion_title()
	var w := get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 42).x
	for side in [-1, 1]:
		var x: float = (w * 0.5 + 35) * side
		draw_texture_rect(STAR, Rect2(x - 18, 32, 36, 36), false)
		draw_texture_rect(STAR, Rect2(x + 36 * side - 10, 41, 20, 20), false)
	label(Vector2(-400, 69), text, 42, Color("b0662d"), 800, HORIZONTAL_ALIGNMENT_CENTER, 9)
	label(Vector2(-400, 65), text, 42, Color("ffeb82"), 800, HORIZONTAL_ALIGNMENT_CENTER, 6)
	label(Vector2(-300, 101), "冲线用时   %.2f 秒" % duration, 20, PAPER, 600, HORIZONTAL_ALIGNMENT_CENTER, 4)


func _draw_crown(p: Vector2) -> void:
	var points := PackedVector2Array([
		p + Vector2(-24, -8), p + Vector2(-11, 0), p + Vector2(0, -15),
		p + Vector2(11, 0), p + Vector2(24, -8), p + Vector2(18, 10), p + Vector2(-18, 10)
	])
	draw_colored_polygon(points, GOLD)
	for i in [0, 2, 4]:
		draw_circle(points[i], 3.8, Color("fff3ae"), true, -1, true)
	box(Rect2(p + Vector2(-19, 11), Vector2(38, 5)), Color("ffac35"), 2)
	draw_circle(p + Vector2(0, 2), 4.0, Color("ff6657"), true, -1, true)


func _draw_step(index: int) -> void:
	var row: Dictionary = entries[index]
	var top := _step_top(index)
	var base: Color = MEDALS[index]
	var shade: Color = SHADE[index]
	var tint: Color = colors[int(row.lane) - 1]
	var left := top.x - 127
	var y := top.y
	# Each block has a lip, a raised metal face and the lane's result plaque.
	box(Rect2(left - 3, y - 10, 260, 529 - y), INK, 21)
	box(Rect2(left, y, 254, 513 - y), shade, 17)
	box(Rect2(left, y + 3, 254, 422 - y), base, 14)
	box(Rect2(left, y - 7, 254, 18), base.lightened(0.42), 11)
	box(Rect2(left + 51, y - 3, 152, 9), Color(shade, .48), 5)
	box(Rect2(left + 68, y - 2, 118, 6), Color(shade, .67), 4)
	_draw_medal(Vector2(top.x, roundf((y + 428) * .5)), index)
	box(Rect2(left + 3, 418, 248, 91), Color("1c2048"), 14)
	box(Rect2(left + 17, 428, 49, 25), tint, 8)
	number(Vector2(left + 17, 446), "P%d" % row.lane, 15, INK, 49)
	label(Vector2(left + 77, 448), short_name(row.name, 160, 20), 20)
	label(Vector2(left + 18, 477), row.status, 17, GOLD if index == 0 else MIST)
	label(Vector2(left + 134, 477), _percent(row), 17, tint, 101, HORIZONTAL_ALIGNMENT_RIGHT)
	bar(Vector2(left + 18, 489), 218, row.progress, tint, 8)


func _draw_medal(p: Vector2, index: int) -> void:
	var base: Color = MEDALS[index]
	var shade: Color = SHADE[index]
	var radius: float = [38, 27, 20][index]
	var pixels: int = [45, 32, 23][index]
	draw_circle(p + Vector2.DOWN * 2, radius, base.lightened(.65), true, -1, true)
	draw_circle(p, radius, shade, true, -1, true)
	draw_circle(p, radius - 3, base.lightened(.25), true, -1, true)
	var at := p + Vector2(-40, roundf(pixels * .38))
	label(at, str(index + 1), pixels, INK, 80, HORIZONTAL_ALIGNMENT_CENTER, 2)
	for side in [-1, 1]:
		var x: float = p.x + side * (radius + 25)
		draw_texture_rect(STAR, Rect2(x - 11, p.y - 11, 22, 22), false)


func _percent(row: Dictionary) -> String:
	return "%d%%" % roundi(row.progress * 100)


func _draw_row(row: Dictionary, y: float, width: int) -> void:
	var tint: Color = colors[int(row.lane) - 1]
	var x := -width * .5
	box(Rect2(x, y, width, 56), Color("232b53"), 16, Color("535e8a"), 2)
	label(Vector2(x + 21, y + 35), "第 %d 名" % row.rank, 18, MIST)
	box(Rect2(x + 101, y + 15, 49, 25), tint, 8)
	number(Vector2(x + 101, y + 33), "P%d" % row.lane, 15, INK, 49)
	label(Vector2(x + 163, y + 35), short_name(row.name, 154, 18), 18)
	label(Vector2(x + 326, y + 35), row.status, 17, MIST, 100)
	bar(Vector2(x + 450, y + 24), width - 550, row.progress, tint, 8)
	label(Vector2(-x - 87, y + 35), _percent(row), 18, tint, 64, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_distance_ranking() -> void:
	var y := -_buttons_y() - 90
	box(Rect2(-384, y, 768, _buttons_y() * 2 + 172), PANEL, 32, EDGE, 2)
	label(Vector2(-340, y + 66), champion_title(), 36, ICE, 680)
	label(Vector2(-340, y + 105), "按赛道进度排名    本局用时 %.2f 秒" % duration, 18, MIST, 680)
	for i in entries.size():
		_draw_row(entries[i], y + 132 + 69 * i, 702)


func _draw_confetti(origin: Vector2) -> void:
	# Deterministic decorations never consume the race's random sequence.
	for i in 66:
		var side := -1 if i % 2 else 1
		var x := side * (335.0 + fmod(i * 107.3, 297.0))
		var y := fposmod(i * 79.7 + (146 + i % 9 * 7) * celebration_time, 740.0) - 50
		if absf(x) < 432:
			continue
		var tilt := i * 0.79 + TAU * celebration_time
		draw_set_transform(origin + Vector2(x + 10 * sin(tilt), y), tilt)
		var color: Color = CONFETTI[i % CONFETTI.size()]
		if i % 7 == 0:
			draw_texture_rect(STAR, Rect2(-10, -10, 20, 20), false)
		else:
			draw_rect(Rect2(-3, -6, 6, 12), color)
