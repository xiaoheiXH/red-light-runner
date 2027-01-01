extends Control

signal map_chosen(index: int)

const District = preload("res://scripts/FuzhouScenery.gd")

const INK := Color("101338")
const MILK := Color("fff9e7")
const SKY := Color("95dfff")
const GOLD := Color("ffda46")
const TIPS := ["红灯累计移动超过 0.5 秒就出局", "黄灯仍能跑，准备停下摆臂", "手持手机摆臂，率先冲线获胜！"]
const LAMPS := [Color("ff475b"), Color("ffca39"), Color("47ff9a")]
const CUES := ["红灯  不许动", "黄灯  准备停", "绿灯  摆臂跑"]
const ARCADE = preload("res://assets/vendor/kenney/ui/fonts/KenneyFuture.ttf")

@onready var loop_fade: ColorRect = $LoopFade
@onready var players: Control = $Players
@onready var join: Control = $Join
@onready var start: Button = $Actions/Start
@onready var settings: Button = $Actions/Settings
@onready var refresh: Button = $Join/Actions/Refresh
@onready var maps: HBoxContainer = $Maps

var colors: Array
var slots: Array[Dictionary] = []
var active_lamp := 2
var foul := false
var ready_count := 0
var online_count := 0
var item_mode := false


func _ready() -> void:
	_add_maps()
	var yellow := _button_style(Color("ffdd46"), Color("f79920"))
	var ice := _button_style(Color("e5f1ff"), Color("8799d8"))
	settings.icon = _gear_icon()
	settings.add_theme_constant_override("h_separation", 8)
	settings.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ice.content_margin_left = 20.0
	ice.content_margin_right = 16.0
	start.add_theme_stylebox_override("normal", _button_style(Color("73ffae"), Color("20b983")))
	start.add_theme_stylebox_override("disabled", yellow)
	settings.add_theme_stylebox_override("normal", ice)
	for button in [start, settings, refresh]:
		var hover := button.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
		hover.bg_color = GOLD
		hover.border_color = Color("f79920")
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", hover)
	resized.connect(queue_redraw)


func _add_maps() -> void:
	var choices := ButtonGroup.new()
	for i in District.TITLES.size():
		var tab := Button.new()
		tab.text = District.TITLES[i]
		tab.tooltip_text = "切换到" + tab.text
		if i == District.Map.ZHICHENG:
			tab.tooltip_text = "福州大学至诚学院 · 无陷阱，开启道具模式后全场每秒掉落一个道具"
		tab.button_group = choices
		tab.toggle_mode = true
		tab.focus_mode = FOCUS_NONE
		tab.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		tab.size_flags_horizontal = SIZE_EXPAND_FILL
		tab.size_flags_stretch_ratio = 0.8 + tab.text.length() * 0.5
		tab.add_theme_font_size_override("font_size", 18)
		for state in ["normal","hover","pressed","hover_pressed"]:
			var chosen: bool = state.ends_with("pressed")
			var fill := GOLD if chosen else Color("191d42")
			var edge := Color("f29422") if chosen else Color("6976ae")
			var skin := _button_style(fill.lightened(0.13) if state.begins_with("hover") else fill, edge)
			skin.set_corner_radius_all(15)
			skin.set_border_width_all(2)
			skin.border_width_bottom = 5
			tab.add_theme_stylebox_override(state, skin)
			var font_key: String = "font_color" if state == "normal" else "font_"+state+"_color"
			tab.add_theme_color_override(font_key, INK if chosen else MILK)
		tab.pressed.connect(map_chosen.emit.bind(i))
		maps.add_child(tab)


func _gear_icon() -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="26" height="26" viewBox="0 0 26 26"><path fill="#1a1f4a" fill-rule="evenodd" d="M10.6 1h4.8l.8 3 1.7.7 2.8-1.45 3.1 3.5-1.6 2.65.7 1.6L26 11.8v4.1l-3.2.6-.7 1.6 1.1 2.8-3.2 2.8-2.9-1.45-1.5.45L15 26h-4.4l-.7-3.3-1.6-.75-2.8 1.4-3-3.3L4 17.4l-.8-1.6L0 15v-4.3l3.2-.8.7-1.6-1.3-3 3.2-2.7 2.6 1.8L10 4zm2.4 8a4.4 4.4 0 1 0 0 8.8A4.4 4.4 0 0 0 13 9"/></svg>'
	var image := Image.new()
	image.load_svg_from_string(svg)
	return ImageTexture.create_from_image(image)


func _button_style(fill: Color, bevel: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = bevel
	style.border_width_bottom = 7
	style.set_corner_radius_all(21)
	style.shadow_color = Color(INK, .86)
	style.shadow_offset = Vector2(0, 4)
	style.shadow_size = 4
	return style


func show_cue(phase: String, eliminated: bool) -> void:
	active_lamp = ["red", "warning", "green"].find(phase)
	foul = eliminated
	queue_redraw()


func set_slot(lane: int, player: String, status: String, online: bool, ready: bool) -> void:
	if slots.size() <= lane:
		slots.append({})
	var slot := slots[lane]
	if (slot.get("player") == player and slot.status == status
			and slot.online == online and slot.ready == ready):
		return
	slot.player = player
	slot.status = status
	slot.online = online
	slot.ready = ready
	queue_redraw()


func set_roster(online: int, ready: int, can_start: bool, items: bool) -> void:
	if (online_count == online and ready_count == ready
			and start.disabled == (not can_start) and item_mode == items):
		return
	online_count = online
	ready_count = ready
	item_mode = items
	start.disabled = not can_start
	if can_start:
		start.text = "开始游戏   SPACE"
	elif online > 0:
		start.text = "等待玩家就绪"
	else:
		start.text = "等待玩家加入"
	queue_redraw()


func _draw() -> void:
	_draw_cue()
	_draw_roster()
	_draw_ticket()
	draw_set_transform(Vector2.ZERO)
	var mode := "道具模式" if item_mode else "纯净模式"
	var detail := "1–4 人"
	if maps.get_child(District.Map.ZHICHENG).button_pressed:
		detail = "全场每秒掉落 1 个道具" if item_mode else "开启道具模式体验道具雨"
	_text(Vector2(32, size.y - 38), mode + "   /   " + detail, 17, MILK)
	_text(Vector2(size.x - 300, size.y - 38), TIPS[active_lamp], 17, MILK, 270, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_cue() -> void:
	draw_set_transform(Vector2(roundf(size.x * .5), 24))
	_box(Rect2(-199, 0, 398, 62), Color("17183b"), 31, Color("8485be"), 2)
	_box(Rect2(-190, 9, 128, 44), Color("0b0d2b"), 23)
	for i in 3:
		var pos := Vector2(-164 + i * 38, 31)
		var on := active_lamp == i
		var tint: Color = LAMPS[i]
		if on:
			for radius in [26, 22, 19]:
				draw_circle(pos, radius, Color(tint, .13), true, -1, true)
		draw_circle(pos, 14, tint if on else tint.darkened(.7), true, -1, true)
		draw_circle(pos + Vector2(-4, -5), 4, Color(Color.WHITE, .85 if on else .14), true, -1, true)
	var color: Color = LAMPS[active_lamp]
	_text(Vector2(-48, 40), CUES[active_lamp], 25, color)
	_box(Rect2(106, 11, 74, 40), Color("33365e"), 13)
	_text(Vector2(106, 36), "玩法演示", 14, MILK, 74)
	if foul:
		_text(Vector2(-260, 305), "红灯还在跑，出局！", 24, Color("ff9b87"), 520, HORIZONTAL_ALIGNMENT_CENTER, 7)


func _draw_roster() -> void:
	draw_set_transform(players.position)
	_box(Rect2(0, -8, 266, 37), Color("141735db"), 14)
	_text(Vector2(12, 18), "参赛选手", 21, MILK, -1, HORIZONTAL_ALIGNMENT_LEFT)
	_text(Vector2(100, 17), "%d / 4 在线    %d 就绪" % [online_count, ready_count], 15, MILK, 154, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in slots.size():
		var slot := slots[i]
		var tint: Color = colors[i]
		var pos := players.position + Vector2(0, 37 + i * 60)
		draw_set_transform(pos)
		_box(Rect2(0, 0, 266, 51), Color("141735ef"), 17, tint if slot.online else Color("626997"), 2)
		_robot(tint)
		draw_string(ARCADE, Vector2(59, 31), "P%d" % (i+1), HORIZONTAL_ALIGNMENT_LEFT, -1, 17, tint)
		if slot.player.is_empty():
			_text(Vector2(105, 32), "等待加入", 17, Color("c2c8df"))
			draw_line(Vector2(225, 26), Vector2(241, 26), Color("818ab0"), 3, true)
			draw_line(Vector2(233, 18), Vector2(233, 34), Color("818ab0"), 3, true)
		else:
			var player: String = slot.player
			if get_theme_default_font().get_string_size(player, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x > 84:
				player = player.left(4) + "…"
			_text(Vector2(100, 31), player, 16, MILK, 85, HORIZONTAL_ALIGNMENT_LEFT)
			_text(Vector2(183, 31), slot.status, 15, tint if slot.ready else GOLD, 74)
	if online_count > 0:
		draw_set_transform(players.position)
		var hint := "按空格键开始比赛" if not start.disabled else "请在手机上完成校准"
		_text(Vector2(0, 300), hint, 16, MILK, 266, HORIZONTAL_ALIGNMENT_CENTER, 4)


func _robot(tint: Color) -> void:
	draw_line(Vector2(31, 16), Vector2(31, 8), tint, 3)
	draw_circle(Vector2(31, 8), 3, MILK, true, -1, true)
	_box(Rect2(11, 21, 40, 13), tint.darkened(.2), 4)
	_box(Rect2(14, 13, 34, 26), tint, 10)
	_box(Rect2(17, 19, 28, 15), INK, 7)
	for x in [24, 35]:
		_box(Rect2(x, 23, 4, 7), MILK, 2)


func _draw_ticket() -> void:
	draw_set_transform(join.position)
	_box(Rect2(0, 5, 256, 382), INK, 26)
	_box(Rect2(0, 0, 256, 382), Color("181d45f5"), 26, Color("8fcbff"), 3)
	# Phone silhouette with a rising pair of radio waves.
	_box(Rect2(52, 16, 19, 31), SKY, 4)
	_box(Rect2(55, 19, 13, 21), INK, 2)
	draw_circle(Vector2(61, 43), 1.4, INK)
	for r in [6, 11]:
		draw_arc(Vector2(72, 29), r, -1.44, -.14, 14, SKY, 2, true)
	_text(Vector2(94, 40), "扫码加入", 26, MILK)
	_box(Rect2(21, 61, 214, 214), Color("f7f3e8"), 17)


func _box(rect: Rect2, fill: Color, radius: int, border := Color.TRANSPARENT, width := 0) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(width)
	draw_style_box(style, rect)


func _text(pos: Vector2, text: String, pixels: int, color: Color, width := -1, alignment := HORIZONTAL_ALIGNMENT_CENTER, outline := 0) -> void:
	var font := get_theme_default_font()
	if width < 0:
		alignment = HORIZONTAL_ALIGNMENT_LEFT
	if outline > 0:
		draw_string_outline(font, pos, text, alignment, width, pixels, outline, INK)
	draw_string(font, pos, text, alignment, width, pixels, color)
