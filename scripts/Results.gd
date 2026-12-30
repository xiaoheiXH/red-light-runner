extends "res://scripts/MatchArt.gd"

@onready var again: Button = $Again
@onready var leave: Button = $Leave
var entries: Array
var colors: Array
var winner := -1
var duration := 0.0
var opening: Tween


func _ready() -> void:
	action(again, GOLD)
	action(leave, Color("deecff"))
	resized.connect(_layout)


func present(ranking: Array, lane_colors: Array, winner_lane: int, seconds: float) -> void:
	entries = ranking
	colors = lane_colors
	winner = winner_lane
	duration = seconds
	show()
	_layout()
	if opening:
		opening.kill()
	modulate.a = 0.0
	opening = create_tween()
	opening.tween_property(self, "modulate:a", 1.0, 0.25)
	queue_redraw()


func _layout() -> void:
	var center := (size * .5).round()
	again.position = center + Vector2(-239, 187)
	leave.position = center + Vector2(34, 187)


func _draw() -> void:
	if entries.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("060621b9"))
	draw_set_transform((size * .5).round())
	var won := winner >= 0
	var accent := GOLD if won else ICE
	box(Rect2(-340, -239, 680, 514), INK, 35)
	box(Rect2(-340, -247, 680, 514), PANEL, 35, accent, 3)
	for sign_x in [-1, 1]:
		for i in 3:
			var x: int = sign_x * (86 + i * 52)
			var w := 35 - 5 * i
			draw_texture_rect(STAR, Rect2(x - w * .5, -254 + i * 13, w, w), false, PAPER if won else ICE)
	draw_circle(Vector2(0, -237), 58, INK, true, -1, true)
	draw_circle(Vector2(0, -237), 52, accent, true, -1, true)
	draw_circle(Vector2(0, -237), 45, Color("35285a"), true, -1, true)
	if won:
		draw_colored_polygon(PackedVector2Array([Vector2(-29,-251),Vector2(-12,-239),Vector2(0,-263),Vector2(12,-239),Vector2(29,-251),Vector2(21,-224),Vector2(-21,-224)]), GOLD)
		box(Rect2(-21,-220,42,6), GOLD, 3)
	else:
		draw_texture_rect(STAR, Rect2(-31, -268, 62, 62), false, ICE)
	var heading := "P%d  率先冲线！" % (winner + 1) if won else "全员出局"
	label(Vector2(-319, -139), heading, 37, accent, 638)
	var caption := "完赛用时  %.2f 秒" % duration if won else "按赛道进度排名   ·   本局 %.2f 秒" % duration
	label(Vector2(-315, -104), caption, 18, MIST, 630)
	var y := -76 + (4 - entries.size()) * 28
	for row in entries:
		var tint: Color = colors[int(row.lane) - 1]
		var champion: bool = won and row.rank == 1
		box(Rect2(-304, y, 608, 53), Color("39335d") if champion else Color("272d56"), 14, GOLD if champion else EDGE, 2 if champion else 0)
		number(Vector2(-300, y + 34), "%02d" % row.rank, 20, GOLD if champion else MIST, 65)
		number(Vector2(-224, y + 34), "P%d" % row.lane, 18, tint)
		label(Vector2(-173, y + 34), short_name(row.name, 146, 18), 18)
		label(Vector2(-29, y + 33), row.status, 16, accent if champion else MIST, 104)
		bar(Vector2(89, y + 23), 117, row.progress, tint, 8)
		label(Vector2(211, y + 33), "%d%%" % roundi(row.progress * 100), 17, tint, 72, HORIZONTAL_ALIGNMENT_RIGHT)
		y += 60
