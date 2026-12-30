extends Control

const INK := Color("101334")
const PANEL := Color("181d45f5")
const EDGE := Color("777fb1")
const PAPER := Color("fff9ea")
const GOLD := Color("ffda46")
const ICE := Color("addfff")
const MIST := Color("c3cbee")
const ARCADE = preload("res://assets/vendor/kenney/ui/fonts/KenneyFuture.ttf")
const STAR = preload("res://assets/vendor/kenney/ui/icons/yellow_star.png")

# Reuse nine-slice geometry and fonts across live race updates.
var styles: Dictionary = {}


func box(rect: Rect2, fill: Color, radius := 14, edge := Color.TRANSPARENT, border := 0) -> void:
	var key := [fill, radius, edge, border]
	if not styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = fill
		style.set_corner_radius_all(radius)
		style.border_color = edge
		style.set_border_width_all(border)
		styles[key] = style
	draw_style_box(styles[key], rect)


func label(pos: Vector2, value: String, pixels: int, color := PAPER, width := -1, align := HORIZONTAL_ALIGNMENT_CENTER, stroke := 0) -> void:
	var font := get_theme_default_font()
	if width < 0:
		align = HORIZONTAL_ALIGNMENT_LEFT
	if stroke > 0:
		draw_string_outline(font, pos, value, align, width, pixels, stroke, INK)
	draw_string(font, pos, value, align, width, pixels, color)


func number(pos: Vector2, value: String, pixels: int, tint: Color, width := -1) -> void:
	var align := HORIZONTAL_ALIGNMENT_LEFT if width < 0 else HORIZONTAL_ALIGNMENT_CENTER
	draw_string(ARCADE, pos, value, align, width, pixels, tint)


func bar(at: Vector2, width: float, fraction: float, tint: Color, height := 9.0) -> void:
	box(Rect2(at, Vector2(width, height)), Color("090e2a"), 6)
	if fraction > 0.0:
		box(Rect2(at, Vector2(maxf(height, width * clampf(fraction, 0, 1)), height)), tint, 6)


func short_name(value: String, max_width: float, pixels: int) -> String:
	var font := get_theme_default_font()
	if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x <= max_width:
		return value
	while value.length() > 1 and font.get_string_size(value + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > max_width:
		value = value.left(-1)
	return value + "…"


func action(button: Button, tint: Color) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = tint
	normal.border_width_bottom = 5
	normal.border_color = tint.darkened(0.32)
	normal.set_corner_radius_all(15)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = tint.lightened(0.25)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.border_width_bottom = 1
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, INK)
	button.add_theme_font_size_override("font_size", 19)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
