extends Control

# The filter runs below the race HUD so the real traffic light always keeps its color.
const SHADER = preload("res://shaders/race_effects.gdshader")
const TITLES := {"rain": "鼓山暴雨", "sun": "雨后放晴", "wind": "烟台山台风",
	"stop": "时间停止", "void": "无量空处", "blackout": "拉闸"}
const COLORS := {"rain": Color("7ae3ff"), "sun": Color("ffe572"), "wind": Color("77ffd3"),
	"stop": Color.WHITE, "void": Color("c9b6ff"), "blackout": Color("ffe178")}
var items
var layer := ColorRect.new()
var filter := ShaderMaterial.new()
var lines := Control.new()


func setup(source) -> void:
	items = source
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for control in [layer, lines]:
		add_child(control)
		control.mouse_filter = MOUSE_FILTER_IGNORE
		control.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	filter.shader = SHADER
	layer.material = filter
	lines.draw.connect(_paint)


func _project(point: Vector3) -> Vector2:
	return items.game.camera.unproject_position(point)


func refresh() -> void:
	layer.visible = items.weather != "" or items.power != "" or items.blackout > 0.0
	visible = layer.visible or not items.feedback.is_empty() or items.game.item_mode_enabled
	if not visible:
		return
	if layer.visible:
		filter.set_shader_parameter("blackout", items.blackout > 0.0)
		if items.blackout > 0:
			var spots := PackedVector3Array()
			for i in 4:
				var p := _project(items.game.runners[i].position + Vector3.UP * 1.55) / size.max(Vector2.ONE)
				var radius := 0.21 if items.shielded(i) else 0.112
				spots.append(Vector3(p.x, p.y, radius) if items.live(i) else Vector3(-3,-3,0))
			filter.set_shader_parameter("spots", spots)
		filter.set_shader_parameter("power", ["", "stop", "void"].find(items.power))
		filter.set_shader_parameter("weather", ["", "rain", "sun", "wind"].find(items.weather))
		filter.set_shader_parameter("origin", _project(items.power_center) / size.max(Vector2.ONE))
		filter.set_shader_parameter("elapsed", (5.0 if items.power == "stop" else 15.0) - items.power_left)
		filter.set_shader_parameter("remaining", items.power_left)
		filter.set_shader_parameter("clock_time", items.game.round_elapsed)
	lines.queue_redraw()


func _text(pos: Vector2, value: String, tint: Color, font_size: int) -> void:
	var font := get_theme_default_font()
	lines.draw_string_outline(font, pos - Vector2(110, 0), value, HORIZONTAL_ALIGNMENT_CENTER, 220, font_size, 6, Color("191532"))
	lines.draw_string(font, pos - Vector2(110, 0), value, HORIZONTAL_ALIGNMENT_CENTER, 220, font_size, tint)


func _bolt(a: Vector2, b: Vector2, seed: float, width: float) -> void:
	var points := PackedVector2Array([a])
	var normal := (b - a).orthogonal().normalized()
	var segments := clampi(int(a.distance_to(b) / 12), 5, 26)
	for i in range(1, segments):
		var offset := sin(seed * 17.1 + i * 26.9) * cos(i * 2.4 + seed)
		points.append(a.lerp(b, float(i) / segments) + normal * offset * width * 7.0)
	points.append(b)
	lines.draw_polyline(points, Color("466aff75"), width * 4.5, true)
	lines.draw_polyline(points, Color("41ddff"), width * 2.0, true)
	lines.draw_polyline(points, Color("f6ffff"), width, true)


func _draw_tricks(lane: int, r: Node3D, s, time: float) -> void:
	var foot := _project(r.position)
	var mid := _project(r.position + Vector3.UP * 1.55)
	var tick := floorf(time * 19.0) + lane * 29
	if s.dazed > 0:
		var center := _project(r.position + Vector3.UP * 3.25) + Vector2(0, -6)
		lines.draw_set_transform(center, 0.0, Vector2(1, 0.34))
		lines.draw_arc(Vector2.ZERO, 31, 0, TAU, 48, Color("fff5a6"), 3.0, true)
		lines.draw_set_transform(Vector2.ZERO)
		for i in 3:
			var angle: float = i * TAU / 3.0 - s.dazed * 4.6
			var p := center + Vector2(cos(angle) * 31, sin(angle) * 10)
			var star := PackedVector2Array()
			for j in 10:
				star.append(p + Vector2.from_angle(j * PI / 5.0 - 1.55 + 0.3 * sin(angle)) * (10.0 if j % 2 == 0 else 4.8))
			star.append(star[0])
			lines.draw_polyline(star, Color("6f380a"), 3.6, true)
			lines.draw_colored_polygon(star, Color("ffdd3a"))
	if items.speaker_lane == lane:
		var side := -1 if r.returning else 1
		var origin := _project(r.position + Vector3(1.55 * side, 2.7, 0.0))
		for i in 2:
			var beat: float = fposmod(-items.speaker_left * 0.91 + i * 0.5, 1.0)
			var p := origin + Vector2(side * (9.0 + 15.0 * sin(beat * 2.9)), -42.0 * beat)
			var tone := Color("53fff0") if i == 0 else Color("ff68aa")
			for outline in [true, false]:
				var color := Color("141534") if outline else tone
				var width := 7.0 if outline else 3.5
				lines.draw_circle(p, width * 0.5 + 2.6, color, true, -1, true)
				lines.draw_polyline(PackedVector2Array([p + Vector2(2, 0), p + Vector2(4, -13), p + Vector2(10, -10)]), color, width, true)
	if s.shock > 0:
		var face := _project(r.position + Vector3.UP * 2.7)
		if s.shock > 2.5:
			var start := Vector2(mid.x + sin(tick) * 45, 0)
			_bolt(start, face, tick, 3.25)
			_bolt(start.lerp(face, 0.62), face + Vector2(64 * cos(tick), -16), tick, 1.1)
			lines.draw_circle(mid, 44.0, Color(0.5, 0.88, 1, 0.19))
		for i in 3:
			var from := mid + Vector2.from_angle(i * TAU / 3 + tick * 0.42) * 27
			_bolt(from, mid + (mid - from) * 0.57, tick + i, 1.3)
	elif s.electric and r.current_speed > 0.05 and not items.locked(lane):
		var back := -1.0 if r.returning else 1.0
		for side in [-1, 1]:
			_bolt(foot + Vector2(side * 8, 0), foot + Vector2(side * 16, back * 34), tick + side, 1.15)
	if s.warp_left > 0 and items.blackout <= 0:
		for center in [foot, _project(s.warp_from)]:
			var rad := 40 * sin(PI * s.warp_left / 0.6)
			lines.draw_arc(center, rad, time * 16, time * 16 + 5.6, 30, Color("5dfff8"), 4.0, true)
			lines.draw_arc(center, rad * 0.74, -time * 18, -time * 18 + 5.6, 30, Color("ff9bef"), 3.0, true)
	if s.banner > 0:
		lines.draw_set_transform(foot, 0, Vector2(1.0, 0.48))
		lines.draw_arc(Vector2.ZERO, 26, 0, TAU, 48, Color("ffdf75"), 3.2, true)
		lines.draw_arc(Vector2.ZERO, 30, -PI/2, -PI/2 + TAU * s.banner / 5.0, 48, Color.WHITE, 2.5, true)
		lines.draw_set_transform(Vector2.ZERO)


func _drop_rings(time: float) -> void:
	for d in items.drops:
		if not d.has("landing") or d.landing + 0.24 < time or not d.node.visible:
			continue
		var floor_pos := _project(Vector3(d.node.position.x, 0.2, d.z))
		var remain: float = (d.landing - time) / d.duration
		var spread: float = maxf(0.0, time - d.landing) / 0.24
		var color := Color("ffe470")
		color.a = 1.0 - spread
		lines.draw_set_transform(floor_pos, 0, Vector2(1, 0.57))
		var radius := 13.0 + 10.0 * maxf(0, remain) + 16.0 * spread
		lines.draw_arc(Vector2.ZERO, radius, 0, TAU, 32, color, 2.4, true)
		lines.draw_set_transform(Vector2.ZERO)
		if remain > 0.0:
			var top := _project(d.node.position + Vector3.UP * 1.22)
			for i in 3:
				var a := top + Vector2((i - 1) * 6, 0)
				var length := (26.0 if i == 1 else 16.0) * sin(PI * remain)
				lines.draw_line(a, a + Vector2.UP * length, Color("fff8a5dc"), 2.0, true)


func _paint() -> void:
	var time: float = items.game.round_elapsed
	if items.game.selected_map == items.District.Map.ZHICHENG and items.blackout <= 0:
		_drop_rings(time)
	if items.round_trip and items.blackout <= 0:
		var goal := _project(Vector3(0, 0.23, items.game.course.START_Z))
		_text(goal + Vector2(0, 27), "折返终点", Color("ffeb90"), 17)
		for lane in items.game.participants:
			var actor: Node3D = items.game.runners[lane]
			if actor.returning and items.live(lane):
				var at := _project(actor.position) + Vector2(0, 16 + sin(time * 6.0) * 3.0)
				var arrow := PackedVector2Array([at + Vector2(-9,-6), at, at + Vector2(9,-6)])
				lines.draw_polyline(arrow, Color("191532"), 7.0, true)
				lines.draw_polyline(arrow, items.game.LANE_COLORS[lane], 3.5, true)
	if items.weather == "rain" and items.blackout <= 0:
		# Each impact follows the plane of the track and fades into a ripple.
		for i in 48:
			var cycle := time * 2.5 + i * 0.76
			var t := fposmod(cycle, 1.0)
			var seed := floorf(cycle) * 23.4 + i * 31.71
			var center := _project(Vector3(sin(seed * 14.3) * 7.5, 0.21, -7.2 + sin(seed) * 15.4))
			var tint := Color(0.72, 0.93, 1.0, 0.73 * (1.0 - t))
			lines.draw_set_transform(center, 0.0, Vector2(1.0, 0.57))
			lines.draw_arc(Vector2.ZERO, 1.0 + 8.0 * t, 0, TAU, 12, tint, 1.4, true)
			lines.draw_set_transform(Vector2.ZERO)
			for side: int in [-1, 1]:
				lines.draw_circle(center + Vector2(side * t * 7.0, -6.0 * sin(t * PI)), 1.15, tint)
	if items.weather == "wind" and items.blackout <= 0:
		for i in 36:
			var p := Vector2(fposmod(i * 137.5 - time * 145.0, size.x), fposmod(i * 232.3 + time * 428.0, size.y))
			var dir := Vector2.from_angle(i + time * 6.0)
			lines.draw_line(p - dir * 5, p + dir * 5, Color("dbc252c7") if i % 2 else Color("66b693dc"), 3.0, true)
	var y := size.y - 55.0
	for id in [items.weather, items.power, "blackout" if items.blackout > 0 else ""]:
		if id == "": continue
		var special: bool = id == items.power
		var left: float = items.power_left if special else items.weather_left
		if id == "blackout": left = items.blackout
		var label: String = ("P%d " % (items.owner_lane + 1) if special else "") + TITLES[id]
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color("111435f5")
		skin.set_corner_radius_all(14)
		skin.border_color = COLORS[id]
		skin.set_border_width_all(2)
		lines.draw_style_box(skin, Rect2(size.x - 239, y - 25, 212, 39))
		_text(Vector2(size.x - 133, y), label + "   %d 秒" % ceili(left), COLORS[id], 18)
		y -= 46
	for lane in items.game.participants:
		var runner: Node3D = items.game.runners[lane]
		var slot = items.slots[lane]
		if not items.live(lane):
			continue
		_draw_tricks(lane, runner, slot, time)
		if slot.boost > 0 and runner.current_speed > 0.05:
			var point := _project(runner.position)
			for i in 5:
				var t := fposmod(time * 2.4 + i * 0.41, 1.0)
				var from := point + Vector2((i - 2) * 7.0, 28 * t)
				lines.draw_line(from, from + Vector2(0, 9.0), Color(1.0, 0.83, 0.15, 1.0 - t), 2.2, true)
		if slot.cast_left > 0 and slot.casting not in ["horn", "hammer"]:
			var t: float = 1.0 - slot.cast_left / items.CAST_SECONDS
			var tint := Color("ff5050") if slot.fatal else Color("ffe680")
			lines.draw_arc(_project(runner.position), 14 + 23 * t, 0, TAU, 48, Color(tint, 1.0 - t), 3.0, true)
	if items.power != "":
		var elapsed: float = (5.0 if items.power == "stop" else 15.0) - items.power_left
		var center := _project(items.game.runners[items.owner_lane].position)
		var tint: Color = COLORS[items.power]
		for j in 3:
			var t := fmod(elapsed * 0.8 + j / 3.0, 1.0)
			lines.draw_arc(center, 14 + t * 44, 0, TAU, 70, Color(tint, (1.0 - t) * 0.8), 2.6, true)
		if items.power == "stop":
			var face := _project(items.power_center)
			for i in 12:
				var arm := Vector2.from_angle(i * TAU / 12.0)
				lines.draw_line(face + arm * 55, face + arm * 63, tint, 2.0, true)
			lines.draw_arc(face, 64, -PI/2, -PI/2 + TAU * items.power_left / 5.0, 80, tint, 2.0, true)
		else:
			for i in items.game.participants:
				if items.locked(i) and items.live(i):
					var p := _project(items.game.runners[i].position + Vector3.UP * 2.8)
					for j in 3:
						var a := elapsed * 2.5 + j * TAU / 3.0
						lines.draw_circle(p + Vector2(22 * cos(a), 7 * sin(a)), 3.2, tint)
	for f in items.feedback:
		var p := _project(items.game.runners[f.lane].position + Vector3.UP * 4.4)
		if f.text not in ["雷神之锤", "假赛横幅"]:
			_text(p - Vector2(0, 42 - 24 * f.left), f.text, f.color, 16)
	if items.thunder_caption > 0:
		var base := Vector2(size.x * 0.5, size.y - (108 if items.game.bottom_progress_visible else 45))
		var text := "只要配得上的人就能获得雷神之力"
		var font := get_theme_default_font()
		lines.draw_string_outline(font, base - Vector2(250, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 500, 24, 8, Color("152045"))
		lines.draw_string(font, base - Vector2(250, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 500, 24, Color("fff399"))
