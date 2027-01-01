extends Node3D

## Low-poly interpretations of Fuzhou landmarks. Only decorations live
## here. Building a district never consumes the random stream used by a race.
const Builder = preload("res://scripts/SceneryMesh.gd")
enum Map { LANES, GUSHAN, YANTAI, ZHICHENG }
const TITLES := ["三坊七巷", "鼓山", "烟台山", "至诚学院"]
const WOOD := Color("713934")
const TILE := Color("303950")
const TRIM := Color("ffeac3")
const BRASS := Color("e29639")
const LAMP := Color("ffdb86")
const STONE := Color("b4bab6")
const BARK := Color("704335")
const GLASS := Color("284560")
const GREEN := [Color("297259"), Color("368a61"), Color("69ad65")]
const GINKGO := [Color("dc691c"), Color("f8a414"), Color("ffe144")]
const CABLE_A := Vector3(-25, 7.35, -5)
const CABLE_B := Vector3(-10.25, 9.45, -23.1)
var _random := RandomNumberGenerator.new()
var g: Builder
var _cars: Array[Node3D] = []
var _clock := 2.2


func build(index: int) -> void:
	_random.seed = 9190 + index
	g = Builder.new()
	match index:
		Map.LANES:
			_lanes()
		Map.GUSHAN:
			_mountain()
		Map.YANTAI:
			_riverside()
		Map.ZHICHENG:
			preload("res://scripts/ZhichengCampus.gd").new().build(self)
	if index != Map.ZHICHENG:
		_gate(index)
	g.bake(self, "Architecture")
	g = null
	set_process(not _cars.is_empty())


func _process(delta: float) -> void:
	_clock = fmod(_clock + delta, 32.0)
	for i in _cars.size():
		var t := fposmod(_clock / 32.0 + float(i) / _cars.size(), 1.0)
		_cars[i].position = _cable_point(t) - Vector3.UP * 2.1
		_cars[i].rotation.z = 0.03 * sin(_clock * 1.7 + i)
		_cars[i].visible = t > 0.018 and t < 0.982


func _local(at: Vector3, yaw := 0.0) -> void:
	g.frame = Transform3D(Basis(Vector3.UP, yaw), at)


func _sign(text: String, at: Vector3, pixel: float, tint: Color, yaw := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 72
	label.outline_size = 6
	label.outline_modulate = Color("452420")
	label.modulate = tint
	label.pixel_size = pixel
	label.position = at
	label.rotation.y = yaw
	label.double_sided = false
	add_child(label)


func _gate(index: int) -> void:
	_local(Vector3(0, 0, -23.72))
	if index != Map.LANES:
		var pillar := STONE if index == Map.GUSHAN else Color("b35b49")
		for x in [-7.32, -3.48, 3.48, 7.32]:
			g.block(Vector3(x, 1.67, 0), Vector3(0.45, 3.34, 0.61), pillar)
			for y in [0.25, 2.91, 3.28]:
				g.block(Vector3(x, y, 0), Vector3(0.66, 0.19, 0.79), TRIM)
		g.block(Vector3(0, 3.32, 0), Vector3(15.65, 0.48, 0.8), pillar)
		g.block(Vector3(0, 3.62, 0), Vector3(15.96, 0.2, 1.08), TRIM)
		for x in [-5.4, 5.4]:
			if index == Map.GUSHAN:
				_roof(Vector3(x, 3.61, 0), 4.2, 1.8, 0.55, TILE, 0.25)
			else:
				_arch(Vector3(x, 1.52, 0.37), 1.66, 0.18, TRIM)
				g.block(Vector3(x, 3.83, 0), Vector3(3.52, 0.24, 0.83), Color("ba5138"))
		for x in [-7.32, 7.32]:
			g.oval(Vector3(x, 4.12, 0), Vector3.ONE * 0.77, TRIM)
	g.block(Vector3(0, 2.97, 0.78), Vector3(4.8, 1.32, 0.17), BRASS)
	g.block(Vector3(0, 2.97, 0.89), Vector3(4.62, 1.16, 0.14), Color("262b40"))
	_sign(TITLES[index], Vector3(0, 2.97, -22.72), 0.0133, Color("ffdf86"))
	if index == Map.LANES:
		for x in [-6.9, -4.15, 4.15, 6.9]:
			_lantern(Vector3(x, 2.56, 0.85), 0.8)


func _tree(at: Vector3, height: float, palette: Array) -> void:
	var head := at + Vector3.UP * height * 0.68
	g.beam(at, head, height * 0.089, BARK)
	for i in 8:
		var angle := i * 2.4
		var offset := Vector3(cos(angle) * 0.22, 0.28 - i * 0.056, sin(angle) * 0.19)
		if i == 0:
			offset = Vector3(0, 0.24, 0)
		var pos := head + height * offset
		if i > 0 and i % 2 == 1:
			g.beam(at + Vector3.UP * height * 0.32, pos, height * 0.045, BARK)
		g.oval(pos, Vector3(0.56, 0.4, 0.51) * height * _random.randf_range(0.76, 1.08), palette[2 - floori(i / 3.0)])


func _lantern(p: Vector3, scale_factor: float) -> void:
	var h := Vector3.UP * scale_factor
	g.beam(p - h * 0.87, p + h * 0.87, 0.05 * scale_factor, BRASS)
	g.oval(p, Vector3(0.91, 1.06, 0.91) * scale_factor, Color("ff3b25"), true)
	for sign_y in [-1.0, 1.0]:
		g.beam(p + h * 0.43 * sign_y, p + h * 0.54 * sign_y, 0.43 * scale_factor, LAMP, true)
	g.beam(p - h * 0.53, p - h * 0.89, 0.09 * scale_factor, Color("ffe577"), true)


# Swept eaves. Slender tile ribs follow the same profile as the roof surface.
func _roof(p: Vector3, width: float, depth: float, rise: float, tint: Color, lift: float) -> void:
	var count := ceili(width * 2.1)
	for side: float in [-1.0, 1.0]:
		var last_a: Vector3
		var last_b: Vector3
		for i in count + 1:
			var u := 2.0 * i / count - 1.0
			var up := pow(absf(u), 4.0) * lift
			var a := p + Vector3(width * 0.5 * u, up, depth * 0.5 * side)
			var b := p + Vector3((width * 0.5 - lift) * u, rise + up * 0.52, 0)
			if i > 0:
				g.quad(last_a, last_b, b, a, tint)
				g.beam(last_a, a, 0.14, tint.lightened(0.21))
			g.beam(a, b, 0.08, tint.lightened(0.10))
			if side > 0 and i > 0:
				g.beam(last_b, b, 0.15, tint.lightened(0.26))
			last_a = a
			last_b = b


func _arch(center: Vector3, radius: float, width: float, tint: Color) -> void:
	var prev := center + Vector3.RIGHT * radius
	for i in range(1, 11):
		var theta := PI * i / 10.0
		var next := center + Vector3(cos(theta), sin(theta), 0) * radius
		g.beam(prev, next, width, tint)
		prev = next


func _sidewalk(color: Color, width: float) -> void:
	for side: float in [-1.0, 1.0]:
		_local(Vector3(side * (8.64 + width * 0.5), -0.19, -9))
		g.block(Vector3(0, -0.83, 0), Vector3(width, 1.92, 54), color.darkened(0.32))
		for j in 36:
			g.block(Vector3(0, 0.12, j * 1.5 - 26.25), Vector3(width, 0.15, 1.47), color.darkened(_random.randf_range(0, 0.12)))
		for j in 18:
			g.block(Vector3(-side * (width * 0.5 - 0.17), 0.23, j * 3.0 - 25.5), Vector3(0.31, 0.13, 2.95), color.lightened(0.18))
	_local(Vector3.ZERO)


# Nanhou Street. Shopfronts face into the track, leaving a strip of open
# paving along each kerb for the three-second barrel warning.
func _lanes() -> void:
	_sidewalk(Color("92858b"), 12.0)
	for side: float in [-1.0, 1.0]:
		for i in 8:
			var z := -28.0 + i * 5.82
			_local(Vector3(side * 18.0, 0, z), -side * PI * 0.5)
			_shop(5.78, 4.35 + float(i % 3) * 0.55)
		for z: float in [-23, -16.7, -10.3, -3.9, 2.5, 8.9, 15.3]:
			if (side < 0 and (z == -3.9 or z == 2.5 or z == 8.9)) or (side > 0 and z == -10.3):
				continue
			_local(Vector3(side * 13.55, 0, z), -side * PI * 0.5)
			_shop(6.12, 3.08 + _random.randf_range(-0.15, 0.65))
		_local(Vector3.ZERO)
		for j in 4:
			var z := -22.7 + 10.6 * j
			_tree(Vector3(side * 17.5, 0, z), 7.6, GREEN)
		for i in 7:
			var z := -23.0 + 6.3 * i
			g.beam(Vector3(side * 10.92, 0, z), Vector3(side * 10.92, 4.17, z), 0.14, WOOD)
			g.oval(Vector3(side * 10.92, 4.24, z), Vector3.ONE * 0.33, BRASS)
			var last := Vector3(side * 10.92, 4.12, z)
			for j in 5:
				var u := (j + 1) * 0.2
				var p := Vector3(side * 10.92, 4.12 - 0.65 * sin(PI * u), z + u * 6.3)
				g.beam(last, p, 0.045, WOOD)
				if j == 1 or j == 3:
					_lantern(p - Vector3.UP * 0.49, 0.87)
				last = p
		for z in [-17.5, -1.2]:
			var pool := OmniLight3D.new()
			pool.position = Vector3(side * 10.97, 2.17, z)
			pool.light_color = Color("ff8b36")
			pool.light_energy = 1.55
			pool.omni_range = 5.7
			add_child(pool)
		for i in 10:
			var z := -30.0 + i * 5.0
			g.oval(Vector3(19.6 * side, 0.75, z), Vector3(4, 2.9, 5.3), GREEN[i % 3])
	for x in [-7.21, 7.21]:
		_tree(Vector3(x, 0, -34.1), 5.68, GREEN)
	# A short lantern garland at the end of the lane.
	for side: float in [-1.0, 1.0]:
		var last := Vector3(side * 3.8, 5.32, -30)
		for i in 7:
			var t := float(i + 1) / 7.0
			var anchor := Vector3(side * (3.8 + 12.5 * t), 5.32 - 1.4 * sin(PI * t), -30)
			g.beam(last, anchor, 0.045, WOOD)
			if i < 6:
				_lantern(anchor - Vector3.UP * 0.67, 0.87)
			last = anchor


func _shop(w: float, h: float) -> void:
	var wall := Color("f9e5cc")
	g.block(Vector3(0, h * 0.5, 0), Vector3(w, h, 4.34), wall)
	g.block(Vector3(0, h * 0.46, 2.18), Vector3(w - 0.46, h * 0.85, 0.08), WOOD)
	for i in 6:
		var x := (i - 2.5) * (w - 0.45) / 6.0
		g.block(Vector3(x, 1.58, 2.24), Vector3(0.68, 1.56, 0.06), Color("ffc477") if i % 3 else Color("ed8041"), 0, true)
		g.block(Vector3(x, 1.58, 2.29), Vector3(0.06, 1.65, 0.08), WOOD)
		g.block(Vector3(x, 0.52, 2.28), Vector3(0.68, 0.52, 0.09), Color("a65339"))
	for y in [1.24, 1.98, 2.44]:
		g.block(Vector3(0, y, 2.29), Vector3(w - 0.47, 0.075, 0.1), WOOD)
	g.block(Vector3(0, h - 0.44, 2.32), Vector3(w * 0.44, 0.6, 0.18), BRASS)
	g.block(Vector3(0, h - 0.44, 2.43), Vector3(w * 0.42, 0.49, 0.08), Color("452c2a"))
	for i in 4:
		g.block(Vector3((i - 1.5) * 0.44, h - 0.44, 2.49), Vector3(0.25, 0.28, 0.05), LAMP)
	_roof(Vector3(0, h, 0), w, 5.35, 1.22, TILE, 0.09)
	# Stepped white firewalls and dark tile caps.
	for s: float in [-1, 1]:
		for j in 3:
			var ht := h + 0.52 + 0.55 * j
			var length := 4.97 - j * 1.46
			g.block(Vector3(s * (w * 0.5 - 0.09), ht - 0.56, 0), Vector3(0.23, 1.13, length), wall)
			g.block(Vector3(s * (w * 0.5 - 0.09), ht, 0), Vector3(0.38, 0.14, length + 0.13), TILE)
		g.block(Vector3(s * (w * 0.5 - 0.33), h * 0.5, 2.45), Vector3(0.19, h, 0.22), WOOD)


func _mountain() -> void:
	_sidewalk(Color("939d91"), 8.8)
	for side: float in [-1, 1]:
		_local(Vector3.ZERO)
		for row in 3:
			for i in 11:
				var z := -35.0 + i * 5.2
				var x := 16.6 + row * 6.7 + _random.randf_range(-0.4, 0.84)
				var height := _random.randf_range(1.1, 3.75) + row * 2.1
				# A clearing under the moving gondolas.
				var clearing := side < 0 and z < 2.0 and z > -29.0
				if clearing:
					height *= 0.33
				var rock := Vector3(side * x, height - 5.7, z)
				g.oval(rock, Vector3(10.9, 11.4, 10.8), Color("718780") if i % 2 == 0 else Color("657677"))
				g.oval(rock + Vector3.UP * 0.57, Vector3(10.7, 10.5, 10.6), GREEN[i % 3])
				for n in 4:
					var place := Vector3(side * (x + _random.randf_range(-2, 2)), height - 0.71, z + _random.randf_range(-2.6, 2.6))
					_pine(place, _random.randf_range(1.1, 2.35) if clearing else _random.randf_range(2.6, 6.8))
		for i in 17:
			var z := -28.0 + 2.8 * i
			g.oval(Vector3(side * 13.4, 0.38, z), Vector3(4.6, 3.36, 3.85), Color("697c80"))
			if i % 3:
				g.oval(Vector3(side * 13.08, 1.35, z), Vector3(3.6, 1.8, 2.68), GREEN[i % 3])
		for j in 4:
			_local(Vector3(side * 11.74, 0, 10 - j * 10.0))
			for i in 12:
				var h := 0.11 + i * 0.075
				g.block(Vector3(0, h * 0.5, -i * 0.78), Vector3(2.38, h, 0.78), STONE)
			for i in 4:
				var p := Vector3(-side * 1.14, 0.17 + i * 0.27, -2.48 * i)
				g.block(p + Vector3.UP * 0.51, Vector3(0.28, 1.02, 0.28), STONE)
				g.oval(p + Vector3.UP * 1.1, Vector3.ONE * 0.4, TRIM)
				if i < 3:
					g.beam(p + Vector3.UP * 0.74, p + Vector3(0, 1.01, -2.48), 0.18, STONE)
			_stone_lamp(Vector3(-side * 0.78, 1, -8.56))
		_local(Vector3.ZERO)
		for i in 10:
			_pine(Vector3(side * (5.3 + i * 1.29), 0.1, -34.1 + _random.randf_range(-1, 1)), _random.randf_range(5.8, 9.9))
		_local(Vector3(side * 10.7, 0, -27.3), -side * 0.3)
		_hall(1.0)
		_local(Vector3(side * 16.5, 1.2, -9 if side > 0 else 2), -side * 0.85)
		_hall(0.82)
	_local(Vector3.ZERO)
	for i in 9:
		g.block(Vector3(0, i * 0.12, -25.72 - 0.52 * i), Vector3(15.8, 0.29, 0.62), STONE)
	g.block(Vector3(0, 0.08, -33.36), Vector3(15.8, 2.04, 7.94), STONE)
	_local(Vector3(0, 1, -36))
	_hall(1.03, true)
	_local(Vector3.ZERO)
	# Two granite boulders beside the mountain path.
	for i in 2:
		var p := Vector3(-13.2 - i * 0.27, 1.32, -8.25 - 2.25 * i)
		g.oval(p, Vector3(4.1, 5.5, 4.8), Color("aaaca5"))
	_sign("鼓 山", Vector3(-12.08, 2.8, -6.48), 0.018, Color("f96032"), 0.36)
	_build_cableway()


func _stone_lamp(at: Vector3) -> void:
	g.block(at + Vector3.UP * 0.6, Vector3(0.34, 1.25, 0.34), STONE)
	for y in [0.22, 1.17, 1.98]:
		g.block(at + Vector3.UP * y, Vector3(0.95, 0.22, 0.95), Color("788582"))
	g.block(at + Vector3.UP * 1.58, Vector3(0.66, 0.69, 0.66), LAMP, 0, true)
	g.cone(at + Vector3.UP * 2.28, 1.63, 0.58, TILE)


func _pine(at: Vector3, h: float) -> void:
	var bark := Color("614643")
	g.beam(at, at + Vector3.UP * h * 0.94, h * 0.073, bark)
	var leaf := [Color("15574b"), Color("24745b"), Color("3a9866"), Color("76ad68")]
	for i in 4:
		var angle := i * 2.5 + at.z
		var p := at + Vector3.UP * h * (0.43 + i * 0.16)
		var tip := p + Vector3(cos(angle), 0.3, sin(angle)) * h * (0.25 - i * 0.073)
		g.beam(p, tip, 0.095, bark)
		g.oval(tip, Vector3(0.68 - i * 0.08, 0.27, 0.53 - i * 0.05) * h, leaf[i])


func _hall(s: float, central := false) -> void:
	var prev := g.frame
	g.frame = prev.scaled_local(Vector3.ONE * s)
	g.block(Vector3(0, 0.33, 0), Vector3(8.8, 0.67, 6.5), STONE)
	g.block(Vector3(0, 2.06, 0), Vector3(7.6, 3.1, 4.9), Color("e9a03d"))
	for x in [-3.64, -1.83, 0, 1.83, 3.64]:
		g.beam(Vector3(x, 0.62, 2.9), Vector3(x, 3.98, 2.9), 0.29, Color("a13125"))
		g.block(Vector3(x, 3.5, 2.9), Vector3(0.65, 0.28, 0.72), BRASS)
	for x in [-2.65, -0.91, 0.91, 2.65]:
		g.block(Vector3(x, 1.96, 2.49), Vector3(1.46, 2.72, 0.23), Color("7d2722"))
		g.block(Vector3(x, 2.14, 2.62), Vector3(1.17, 1.41, 0.14), LAMP, 0, true)
		for j in 3:
			g.block(Vector3(x + (j - 1) * 0.35, 2.14, 2.71), Vector3(0.09, 1.51, 0.07), WOOD)
	g.block(Vector3(0, 3.77, 0), Vector3(8.65, 0.29, 6.43), Color("b22b24"))
	_roof(Vector3(0, 3.86, 0), 9.8, 7.95, 1.95, TILE if central else Color("ac5324"), 0.79)
	g.block(Vector3(0, 5.34, 0), Vector3(6.65, 0.82, 3.28), Color("a9361e"))
	_roof(Vector3(0, 5.69, 0), 8.55, 5.45, 1.52, Color("536575") if central else Color("dc801e"), 0.77)
	for x in [-3.58, 3.58]:
		g.oval(Vector3(x, 7.72, 0), Vector3(0.35, 0.66, 0.35), BRASS)
	g.frame = prev


func _cable_point(t: float) -> Vector3:
	return CABLE_A.lerp(CABLE_B, t) - Vector3.UP * 1.48 * sin(t * PI)


func _build_cableway() -> void:
	for i in 20:
		g.beam(_cable_point(i * 0.05), _cable_point((i + 1) * 0.05), 0.12, GLASS)
	for p in [CABLE_A, CABLE_B]:
		g.beam(Vector3(p.x, 0, p.z), p, 0.36, GLASS)
		g.block(p, Vector3(2.9, 0.38, 0.66), GLASS)
		g.block(p + Vector3.UP * 0.24, Vector3(3.16, 0.11, 0.75), BRASS)
	for i in 4:
		var car := Node3D.new()
		add_child(car)
		car.rotation.y = -0.42
		var cabin := Builder.new()
		var paint: Color = [Color("df3725"), Color("ffbc1c"), Color("269ce5"), Color("f05423")][i]
		cabin.block(Vector3.ZERO, Vector3(2.12, 1.56, 1.52), paint)
		cabin.block(Vector3(0, 0.27, 0), Vector3(2.15, 0.76, 1.55), GLASS)
		cabin.block(Vector3(0, 0.74, 0), Vector3(2.28, 0.2, 1.7), TRIM)
		for x in [-1.01, 0, 1.01]:
			for z in [-0.77, 0.77]:
				cabin.block(Vector3(x, 0.25, z), Vector3(0.13, 0.82, 0.13), paint)
		cabin.beam(Vector3(0, 0.74, 0), Vector3.UP * 2.1, 0.14, GLASS)
		cabin.bake(car,"Gondola")
		_cars.append(car)
	_process(0.0)


func _riverside() -> void:
	_sidewalk(Color("c69476"), 13.1)
	for side: float in [-1, 1]:
		for i in 5:
			var z := -27.3 + 9.2 * i
			if side > 0 and i == 0:
				continue
			var angle := -side * _random.randf_range(0.68, 1.17)
			_local(Vector3(side * 16.26, 0, z), angle)
			g.frame = g.frame.scaled_local(Vector3(1.0, [0.9, 0.97, 0.82, 1.08, 0.88][i], 1.0))
			_villa(i % 2 == 0)
		_local(Vector3.ZERO)
		for i in 8:
			var z := -25.0 + 5.6 * i
			g.block(Vector3(10.89 * side, 0.23, z), Vector3(0.87, 0.5, 5.49), TRIM)
			for j in 4:
				g.oval(Vector3(10.89 * side, 0.77, z + j * 1.28 - 1.9), Vector3(1.17, 1.31, 1.67), GREEN[j % 3])
			if i % 2 == 0:
				_tree(Vector3(13.04 * side, 0, z + 2), 5.85, GINKGO if i % 4 == 0 else GREEN)
			_streetlight(Vector3(10.81 * side, 0, z - 0.7))
		for i in 120:
			var z := _random.randf_range(-24, 13)
			g.block(Vector3(side * _random.randf_range(8.75, 10.55), 0.04, z), Vector3(0.16, 0.03, 0.26),
				GINKGO[i % 3], z)
		for i in 4:
			_tree(Vector3(side * (2.5 + i * 3.9), 0, -37.2), _random.randf_range(5.3, 7.4), GREEN)
	_local(Vector3(11.64, 0, -29.6), -0.32)
	_chapel()
	_local(Vector3.ZERO)
	_tree(Vector3(5.8, 0.1, -27.7), 8.26, GINKGO)
	_tree(Vector3(16.59, 0.0, -25), 7.34, GINKGO)
	_local(Vector3(-7.14, 0, -31.8), 0.19)
	_villa(true)
	_local(Vector3.ZERO)
	# River retaining walls and a small arch bridge, beyond the playable lanes.
	for side: float in [-1, 1]:
		g.block(Vector3(side * 21.74, -1.05, -8.4), Vector3(0.53, 2.1, 55), Color("866667"))
		for j in 18:
			var post := Vector3(side * 21.65, 0.52, 3 * j - 34.5)
			g.block(post, Vector3(0.38, 1.24, 0.38), TRIM)
			g.block(post + Vector3.UP * 0.61, Vector3(0.46, 0.16, 0.46), TRIM)
			if j < 17:
				g.block(post + Vector3(0, 0.42, 1.5), Vector3(0.19, 0.18, 3), TRIM)
		for j in 8:
			var p := Vector3((24.2 + 5 * j) * side, -2.32, -14.5)
			_arch(p, 2.34, 0.58, TRIM)
			g.block(p + Vector3(0, 2.4, 0), Vector3(5.02, 0.53, 2.17), Color("ba7a68"))
			g.block(p + Vector3(2.5, 0.99, 0), Vector3(0.57, 2.89, 2.1), TRIM)
			g.block(p + Vector3(0, 2.84, 0.94), Vector3(5.02, 0.31, 0.29), TRIM)
			_streetlight(p + Vector3(2.5, 2.61, 0.71))


func _streetlight(at: Vector3) -> void:
	g.beam(at, at + Vector3.UP * 3.25, 0.14, GLASS)
	g.beam(at, at + Vector3.UP * 0.84, 0.32, GLASS)
	for dx in [-0.43, 0.43]:
		var p := at + Vector3(dx, 3.38, 0)
		g.beam(at + Vector3.UP * 2.69, p, 0.08, GLASS)
		g.oval(p, Vector3(0.46, 0.66, 0.46), Color("fff2b5"), true)
		g.cone(p + Vector3.UP * 0.38, 0.68, 0.32, GLASS)


func _villa(cream: bool) -> void:
	var paint := Color("ebbd7b") if cream else Color("b3513e")
	var roof := Color("ae452d")
	g.block(Vector3(0, 3.05, 0), Vector3(7.35, 6.1, 5.66), paint)
	for y in [0.29, 3.15, 5.93]:
		g.block(Vector3(0, y, 0), Vector3(7.73, 0.28, 6.04), TRIM)
	for side: float in [-1, 1]:
		for z in [-2.72, 2.72]:
			g.block(Vector3(side * 3.58, 3.01, z), Vector3(0.44, 5.91, 0.44), TRIM)
		for y in [1.66, 4.58]:
			for z in [-1.35, 0, 1.35]:
				g.block(Vector3(side * 3.7, y, z), Vector3(0.11, 1.85, 1.02), TRIM)
				g.block(Vector3(side * 3.81, y, z), Vector3(0.11, 1.54, 0.77), GLASS)
				g.block(Vector3(side * 3.9, y + 0.28, z), Vector3(0.06, 0.09, 0.78), TRIM)
	for y in [1.37, 4.26]:
		for x in [-2.51, -0.82, 0.82, 2.51]:
			var a := Vector3(x, y, 2.92)
			g.block(a, Vector3(1.12, 1.9, 0.16), GLASS)
			g.oval(a + Vector3.UP * 0.91, Vector3(1.13, 1.11, 0.15), GLASS)
			_arch(a + Vector3(0, 0.91, 0.11), 0.61, 0.14, TRIM)
			for dx in [-0.61, 0, 0.61]:
				g.block(a + Vector3(dx, 0, 0.1), Vector3(0.105, 1.94, 0.14), TRIM)
			g.block(a + Vector3(0, 0.86, 0.1), Vector3(1.22, 0.13, 0.14), TRIM)
	# Balcony, railing and striped canvas awning.
	g.block(Vector3(0, 3.11, 3.38), Vector3(7.6, 0.21, 1.18), TRIM)
	for i in 22:
		g.block(Vector3(i * 0.35 - 3.67, 3.57, 3.91), Vector3(0.087, 0.85, 0.09), TRIM)
	g.block(Vector3(0, 3.96, 3.91), Vector3(7.55, 0.11, 0.15), WOOD)
	for i in 19:
		var stripe := TRIM if i % 2 else (Color("ce4031") if cream else Color("297368"))
		g.block(Vector3(i * 0.39 - 3.51, 2.73, 3.63), Vector3(0.39, 0.17, 1.64), stripe)
		g.block(Vector3(i * 0.39 - 3.51, 2.48, 4.41), Vector3(0.39, 0.48, 0.14), stripe)
	_roof(Vector3(0, 6.11, 0), 8.14, 6.57, 1.95, roof, 0.0)
	for x in [-3.68, 3.68]:
		g.quad(Vector3(x, 6, -2.98), Vector3(x, 8.06, -0.06), Vector3(x, 8.06, 0.06), Vector3(x, 6, 2.98), paint)
	g.block(Vector3(2.47, 7.36, -0.64), Vector3(0.68, 2.71, 0.76), paint)
	g.block(Vector3(2.47, 8.75, -0.64), Vector3(0.85, 0.21, 0.96), TRIM)


func _chapel() -> void:
	var granite := Color("777788")
	var chalk := Color("e9e2ce")
	g.block(Vector3(0, 2.75, 0), Vector3(7.6, 5.5, 10.6), granite)
	for side: float in [-1, 1]:
		for j in 5:
			var z := j * 2.38 - 4.76
			g.block(Vector3(side * 3.86, 2.56, z), Vector3(0.49, 5.32, 0.55), chalk)
			if j < 4:
				g.block(Vector3(side * 3.86, 2.73, z + 1.19), Vector3(0.2, 2.87, 0.82), GLASS)
				g.block(Vector3(side * 4.0, 2.73, z + 1.19), Vector3(0.13, 2.98, 0.11), chalk)
		g.block(Vector3(side * 3.91, 5.41, 0), Vector3(0.35, 0.29, 11.2), chalk)
	for z in [-5.3, 5.3]:
		g.quad(Vector3(-3.8, 5.49, z), Vector3(-0.04, 9.62, z), Vector3(0.04, 9.62, z), Vector3(3.8, 5.49, z), granite)
	g.frame = g.frame.rotated_local(Vector3.UP, PI * 0.5)
	_roof(Vector3(0, 5.55, 0), 11.5, 8.35, 4.07, TILE, 0.0)
	g.frame = g.frame.rotated_local(Vector3.UP, -PI * 0.5)
	for x in [-2.31, 0, 2.31]:
		var h := 3.65 if x == 0 else 2.61
		var base := 0.1 if x == 0 else 1.25
		g.block(Vector3(x, base + h * 0.5, 5.38), Vector3(1.39, h, 0.21), GLASS)
		_arch(Vector3(x, base + h, 5.45), 0.73, 0.19, chalk)
		g.oval(Vector3(x, base + h, 5.38), Vector3(1.31, 1.35, 0.15), GLASS)
		for dx in [-0.74, 0.74]:
			g.block(Vector3(x + dx, base + h * 0.5, 5.48), Vector3(0.15, h, 0.15), chalk)
		g.block(Vector3(x, base + h * 0.5, 5.55), Vector3(0.11, h, 0.08), BRASS)
	var rose := Vector3(0, 6.28, 5.43)
	g.oval(rose, Vector3(2.44, 2.44, 0.25), chalk)
	g.oval(rose + Vector3.BACK * 0.11, Vector3(2.03, 2.03, 0.27), Color("306981"))
	for i in 8:
		var p := rose + Vector3.BACK * 0.26
		g.beam(p, p + Vector3(cos(i * PI / 4), sin(i * PI / 4), 0), 0.11, chalk)
	g.block(Vector3(0, 10.11, 5.24), Vector3(0.19, 2.08, 0.23), TRIM)
	g.block(Vector3(0, 10.38, 5.24), Vector3(1.17, 0.2, 0.23), TRIM)
