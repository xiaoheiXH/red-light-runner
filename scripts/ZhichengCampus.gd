extends RefCounted

## Yishan campus, arranged for the low lobby camera and overhead race view.
## The architecture is baked into the district's shared two-surface mesh.
const MeshBuilder = preload("res://scripts/SceneryMesh.gd")
const STONE := Color("fff3da")
const PALE := Color("c6ddd9")
const GLASS := Color("33688c")
const BRICK := Color("b4533f")
const LEAVES := [Color("105e54"), Color("218863"), Color("70c15c")]
const FLOWERS := [Color("ff4067"), Color("ff7e86"), Color("ffcf52")]
var g: MeshBuilder
var site: Node3D
var rng := RandomNumberGenerator.new()


func build(district: Node3D) -> void:
	site = district
	g = site.g
	rng.seed = 1958
	site._sidewalk(Color("c7c1ac"), 3.4)
	g.block(Vector3(0, -0.31, -32), Vector3(60, 0.55, 17), Color("75b583"))
	g.block(Vector3(0, -0.12, -28.4), Vector3(5.6, 0.21, 8.7), Color("b5c3b8"))
	g.block(Vector3(0, -0.49, -8), Vector3(56, 0.72, 55), Color("5dbd78"))
	_gateway()
	_library()
	_faculty(Vector3(15.05, 0, -31.3), -0.32, 4)
	_faculty(Vector3(-20.8, 0, -17.05), 1.02, 3)
	_faculty(Vector3(18.6, 0, -15.1), -1.26, 3)
	site._local(Vector3.ZERO)
	_lake()
	_ball_court()
	for side: float in [-1, 1]:
		for i in 7:
			site._tree(Vector3(side * (2.4 + 4.1 * i), 0, -37.5), rng.randf_range(4.1, 7.5), LEAVES)
		for i in 8:
			g.oval(Vector3(side * (3.25 + 0.86 * i), 1.49, -30.6), Vector3(2.0, 3.7, 2.8), LEAVES[1 + i % 2])
		for z: float in [-22.5, -11, 2.5, 12.5]:
			_palm(Vector3(side * 11.95, 0, z), rng.randf_range(5.5, 7.4))
		for z: float in [-18.1, -6.2, 7.5]:
			site._tree(Vector3(side * 13.28, 0, z), rng.randf_range(4.25, 5.2), LEAVES)
		for j in 8:
			var z := j * 5.0 - 22.0
			var bed := Vector3(side * 10.85, 0.22, z)
			g.block(bed, Vector3(1.17, 0.44, 4.66), STONE)
			g.block(bed + Vector3.UP * 0.34, Vector3(1.05, 0.44, 4.54), Color("308449"))
			for k in 12:
				var petal := Vector3(rng.randf_range(-0.39, 0.39), rng.randf_range(0.6, 0.74), k * 0.37 - 2.05)
				g.oval(bed + petal, Vector3(0.39, 0.29, 0.35), FLOWERS[(j + floori(k * 0.25)) % 3], true)
			if j % 2 == 0:
				_flag(bed + Vector3(0, 0, 1.6), side, j)
		for j in 10:
			site._tree(Vector3(side * rng.randf_range(22.0, 26.0), 0, -26 + 4.5 * j), rng.randf_range(6.1, 10.8), LEAVES)


func _gateway() -> void:
	var stone := Color("1c2c3e")
	var gold := Color("ffdc78")
	g.block(Vector3(0, 0.36, -24.2), Vector3(14.6, 0.72, 2.04), PALE)
	g.block(Vector3(0, 2.13, -24.25), Vector3(13.6, 2.94, 1.47), stone)
	g.block(Vector3(0, 3.64, -24.25), Vector3(13.69, 0.16, 1.52), Color("455769"))
	for y in [0.82, 3.46]:
		g.block(Vector3(0, y, -23.49), Vector3(13.5, 0.045, 0.07), gold, 0, true)
	site._sign("福州大学至诚学院", Vector3(0, 2.54, -23.42), 0.0198, gold)
	site._sign("FUZHOU UNIVERSITY  ZHICHENG COLLEGE", Vector3(0, 1.42, -23.42), 0.0076, gold)
	for side: float in [-1, 1]:
		_palm(Vector3(7.78 * side, 0, -26.95), 7.64)
		g.block(Vector3(8.65 * side, 0.5, -24.32), Vector3(3.9, 1.0, 1.08), PALE)
		for i in 5:
			g.oval(Vector3((7.2 + i * 0.71) * side, 1.18, -24.32), Vector3(0.95, 1.22, 1.21), LEAVES[1 + i % 2])
		for i in 3:
			site._tree(Vector3((2.4 + i * 2.55) * side, 0, -31.0), 5.6 + i * 0.81, LEAVES)


func _library() -> void:
	site._local(Vector3(-14.25, 0, -31.85), 0.26)
	g.block(Vector3(0, 4.95, 0), Vector3(13.2, 9.9, 5.4), STONE)
	for i in 4:
		g.block(Vector3(0, 1.15 + 2.18 * i, 2.74), Vector3(12.4, 1.42, 0.13), GLASS)
	for j in 16:
		g.block(Vector3(j * 0.8 - 6, 4.53, 2.85), Vector3(0.12, 8.7, 0.14), PALE)
	for i in 5:
		g.block(Vector3(0, 0.14 + 0.24 * i, 4.5 - i * 0.39), Vector3(10.8 - 0.4 * i, 0.28 + 0.19 * i, 4.1), STONE)
	for i in 6:
		var pillar := Vector3(i * 1.6 - 4.0, 0, 4.4)
		g.beam(pillar + Vector3.UP, pillar + Vector3.UP * 8.6, 0.63, STONE)
		for h in [1.44, 8.29]:
			g.block(pillar + Vector3.UP * h, Vector3(0.86, 0.38, 0.86), PALE)
	g.block(Vector3(0, 9.32, 3.87), Vector3(10.35, 1.94, 3.07), STONE)
	g.block(Vector3(0, 10.33, 3.86), Vector3(10.68, 0.23, 3.14), PALE)
	g.block(Vector3(0, 10.06, 0), Vector3(13.5, 0.36, 5.65), Color("779798"))
	for x in [-4.9, 3.4]:
		g.block(Vector3(x, 10.48, -0.3), Vector3(2.3, 0.64, 1.75), Color("bcc5bd"))
		g.block(Vector3(x, 10.84, -0.3), Vector3(2.5, 0.12, 1.88), Color("537888"))
	site._sign("图 书 馆", g.frame * Vector3(0, 9.37, 5.47), 0.018, Color("284360"), 0.26)


func _faculty(point: Vector3, yaw: float, floors: int) -> void:
	site._local(point, yaw)
	var h := 2.38 * floors + 0.46
	g.block(Vector3(0, h * 0.5, 0), Vector3(13.8, h, 5.55), BRICK)
	for j in floors:
		var y := 1.48 + 2.38 * j
		for i in 7:
			var p := Vector3(i * 1.86 - 5.58, y, 2.8)
			g.block(p, Vector3(1.38, 1.63, 0.08), STONE)
			g.block(p + Vector3.BACK * 0.06, Vector3(1.16, 1.41, 0.09), GLASS)
			g.block(p + Vector3.BACK * 0.12, Vector3(0.065, 1.49, 0.05), PALE)
			g.block(p + Vector3(0, 0.32, 0.13), Vector3(1.28, 0.07, 0.05), PALE)
		g.block(Vector3(0, y - 1.13, 0.0), Vector3(14.0, 0.19, 5.8), STONE)
	for x in [-6.75, 6.75]:
		g.block(Vector3(x, h * 0.5, 2.79), Vector3(0.43, h, 0.26), STONE)
	g.block(Vector3(0, h, 0), Vector3(14.3, 0.34, 5.98), STONE)
	site._roof(Vector3(0, h + 0.16, 0), 14.5, 6.26, 1.29, Color("d74e31"), 0.0)

func _palm(at: Vector3, height: float) -> void:
	var top := at + Vector3(rng.randf_range(-0.43, 0.43), height, 0)
	g.beam(at, top, 0.36, Color("9c6549"))
	for i in 9:
		var ring := at.lerp(top, 0.09 + i * 0.105)
		g.beam(ring, ring + Vector3.UP * 0.08, 0.385, Color("714c3d"))
	for i in 12:
		var angle := float(i) * TAU / 12 + top.z
		var radial := Vector3(cos(angle), 0, sin(angle))
		var edge := radial.cross(Vector3.UP) * 0.45
		var low := i % 2 == 0
		var middle := top + radial * 1.13 + Vector3.UP * (0.21 if low else 0.9)
		var tip := top + radial * (2.65 if low else 2.24) + Vector3.UP * (-1.04 if low else 0.14)
		var fold := middle + Vector3.UP * 0.25
		for sign_x in [-1, 1]:
			g.quad(top, middle + edge * sign_x, tip, fold, LEAVES[(0 if low else 1) + int(sign_x == 1)])


func _flag(at: Vector3, side: float, j: int) -> void:
	var top := at + Vector3.UP * 4.02
	g.beam(at, top, 0.084, STONE)
	g.oval(top, Vector3.ONE * 0.17, Color("ffcc55"), true)
	var color: Color = [Color("ff5260"), Color("287dfa"), Color("ffba29"), Color("05bba5")][floori(j * 0.5)]
	var edge := Vector3(side * 0.65, -0.16, 0.33)
	var p := top - Vector3.UP * 0.19
	var q := p + edge
	var r := p + Vector3(1.5 * side, 0.07, 0.21)
	g.quad(p, q, q + Vector3.DOWN * 0.96, p + Vector3.DOWN * 0.96, color)
	g.quad(q, r, r + Vector3.DOWN * 0.96, q + Vector3.DOWN * 0.96, color.lightened(0.14))


func _lake() -> void:
	var water := Color("32b6c8")
	g.block(Vector3(-19.8, -0.16, 4), Vector3(15.6, 0.21, 24), water, 0, true)
	for i in 85:
		var p := Vector3(rng.randf_range(-27.0, -12.2), -0.035, rng.randf_range(-7.8, 15.6))
		g.block(p, Vector3(rng.randf_range(0.26, 1.72), 0.018, 0.08), Color("80e7e0"), 0, true)
	for i in 36:
		var p := Vector3(rng.randf_range(-21.0, -12.6), 0, rng.randf_range(-6.8, 14.6))
		g.oval(p, Vector3(0.99, 0.10, 0.81), LEAVES[1 + i % 2])
		if i % 3 == 0:
			for k in 6:
				var petal := p + Vector3(0.18 * cos(k * PI / 3), 0.19, 0.18 * sin(k * PI / 3))
				g.oval(petal, Vector3(0.26, 0.35, 0.26), Color("ff8db7"), true)
			g.oval(p + Vector3.UP * 0.29, Vector3.ONE * 0.28, Color("ffe175"), true)
	for i in 16:
		var p := Vector3(-12.3 - i, sin(PI * i / 15.0) * 1.18 + 0.1, -2.9)
		g.block(p, Vector3(1.01, 0.33, 2.06), Color("b66b42"))
		for z in [-0.97, 0.97]:
			var post := p + Vector3(0, 0.51, z)
			g.block(post, Vector3(0.16, 1.16, 0.16), STONE)
			g.block(post + Vector3.UP * 0.46, Vector3(1.02, 0.16, 0.19), STONE)


func _ball_court() -> void:
	var court := Color("347da5")
	g.block(Vector3(18.5, -0.14, 4.5), Vector3(12.8, 0.28, 18.8), court)
	g.block(Vector3(18.5, 0.02, 4.5), Vector3(10.6, 0.05, 16.45), Color("ec8651"))
	for x in [13.26, 23.74]:
		g.block(Vector3(x, 0.066, 4.5), Vector3(0.1, 0.032, 16.45), STONE)
	for z in [-3.68, 4.5, 12.68]:
		g.block(Vector3(18.5, 0.066, z), Vector3(10.58, 0.032, 0.1), STONE)
	for j in 24:
		var angle := j * TAU / 24.0
		g.block(Vector3(18.5 + 1.65 * cos(angle), 0.08, 4.5 - 1.65 * sin(angle)), Vector3(0.11, 0.036, 0.46), STONE, angle)
	for side: float in [-1, 1]:
		var p := Vector3(18.5, 0.0, 4.5 + side * 8.67)
		g.block(p + Vector3(0, 0.07, -side * 2.04), Vector3(3.6, 0.04, 3.02), court)
		g.block(p + Vector3.UP * 1.87, Vector3(0.24, 3.74, 0.24), GLASS)
		g.block(p + Vector3(0, 3.65, -0.43 * side), Vector3(0.21, 0.21, 1.04), GLASS)
		g.block(p + Vector3(0, 3.84, -0.97 * side), Vector3(2.2, 1.47, 0.14), STONE)
		g.block(p + Vector3(0, 3.69, -1.06 * side), Vector3(0.99, 0.76, 0.07), BRICK)
		g.block(p + Vector3(0, 3.69, -1.11 * side), Vector3(0.82, 0.58, 0.07), STONE)
		g.oval(p + Vector3(0, 3.43, -1.49 * side), Vector3(0.81, 0.16, 0.81), Color("f55521"), true)
