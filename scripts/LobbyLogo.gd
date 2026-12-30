extends Control

# Hand-lettered, so the title keeps the same weight on different Windows fonts.
const INK := Color("151239")
const WHITE := Color("fffbed")
const GOLD := Color("ffdc42")
const STAR = preload("res://assets/vendor/kenney/ui/icons/yellow_star.png")
const STROKES := [
	# 一二三
	[[29, 46], [86, 42]],
	[[123, 25], [165, 25]], [[112, 58], [177, 58]],
	[[212, 14], [266, 16]], [[216, 34], [262, 35]], [[201, 57], [274, 58]],
	# 木
	[[21, 103], [89, 98]], [[54, 82], [58, 158]],
	[[53, 103], [39, 126], [17, 145]], [[60, 103], [74, 124], [93, 137]],
	# 头
	[[126, 82], [140, 89]], [[115, 101], [131, 107]],
	[[110, 122], [187, 120]], [[163, 80], [161, 112], [154, 133], [136, 146], [115, 153]],
	[[155, 126], [184, 151]],
	# 人
	[[241, 79], [236, 111], [225, 134], [202, 151]],
	[[239, 98], [254, 128], [279, 148]],
]


func _lettering(offset: Vector2, extra: float, top: Color, bottom: Color) -> void:
	for i in STROKES.size():
		var pts := PackedVector2Array()
		for point in STROKES[i]:
			var pos := Vector2(point[0], point[1])
			if i < 6:
				pos.y = pos.y * 0.88 - 2.0
			pts.append(pos + offset)
		var ink := top if i < 6 else bottom
		var weight := (12.0 if i < 6 else 15.0) + extra
		draw_polyline(pts, ink, weight, true)
		for pt in pts:
			draw_circle(pt, weight * 0.49, ink, true, -1, true)


func _draw() -> void:
	draw_set_transform(Vector2(0, 21), deg_to_rad(-6))
	_lettering(Vector2(1, 7), 21, INK, INK)
	_lettering(Vector2.ZERO, 20, INK, INK)
	_lettering(Vector2(0, 4), 10, WHITE, WHITE)
	_lettering(Vector2.ZERO, 9, WHITE, WHITE)
	_lettering(Vector2(0, 4), 1, Color("84b8fd"), Color("f57e23"))
	_lettering(Vector2.ZERO, 0, Color("dcfaff"), GOLD)
	draw_texture_rect(STAR, Rect2(49, -9, 33, 33), false)
	draw_texture_rect(STAR, Rect2(271, 69, 36, 36), false)

	draw_set_transform(Vector2(47, 184), deg_to_rad(-3))
	for i in [0, 1]:
		var rect := Rect2(-4 + i * 4, -4 + i * 4, 223 - i * 8, 42 - i * 9)
		var style := StyleBoxFlat.new()
		style.bg_color = INK if i == 0 else Color("f23e57")
		style.set_corner_radius_all(12 - i * 3)
		style.skew = Vector2(-0.16, 0)
		draw_style_box(style, rect)
	var font := get_theme_default_font()
	draw_string(font, Vector2(0, 24), "福州玩具运动会", HORIZONTAL_ALIGNMENT_CENTER, 215, 20, WHITE)
	for side in [8, 180]:
		for x in 3:
			for y in 2:
				if (x + y) % 2 == 0:
					draw_rect(Rect2(side + x * 8, 9 + y * 8, 8, 8), Color(WHITE, .9))
