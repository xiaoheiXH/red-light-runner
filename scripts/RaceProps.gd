extends RefCounted

const Builder = preload("res://scripts/SceneryMesh.gd")
const CAMPUS_SCALE := 0.8
const FALL_TIME := 0.60


static func place_crate(node: Node3D, time: float, fall: float) -> void:
	var z := node.position.z
	var height := 0.38 + 0.13 * sin(time * 3.5 + z)
	if fall < 1.0:
		height += 8.0 * (1.0 - fall * fall)
	elif fall < 1.45:
		height += 0.52 * sin(PI * (fall - 1.0) / 0.45)
	node.position.y = height
	node.rotation.y = 0.34 * sin(time * 2.1 + z) + maxf(0.0, 1.0 - fall) * 0.65


static func create(kind: String, campus := false) -> Node3D:
	var prop := Node3D.new()
	var mesh := Builder.new()
	match kind:
		"book":
			var cover := Color("1552c5")
			var gold := Color("ffce36")
			mesh.block(Vector3.ZERO, Vector3(1.32, 1.63, 0.39), Color("fff4ce"), 0, true)
			for side in [-1, 1]:
				mesh.block(Vector3(0, 0, side * 0.24), Vector3(1.46, 1.74, 0.10), cover)
				mesh.block(Vector3(0.08, 0.38, side * 0.30), Vector3(0.98, 0.44, 0.04), gold, 0, true)
				mesh.block(Vector3(0.08, -0.06, side * 0.30), Vector3(0.68, 0.08, 0.04), Color.WHITE, 0, true)
			mesh.block(Vector3(-0.66, 0, 0), Vector3(0.22, 1.75, 0.63), Color("123076"))
			for y in [-0.65, 0.65]:
				mesh.block(Vector3(-0.66, y, 0), Vector3(0.23, 0.11, 0.66), gold, 0, true)
			mesh.block(Vector3(0.38, -0.86, 0.02), Vector3(0.22, 0.57, 0.08), Color("ff355a"), 0, true)
		"speaker":
			var dark := Color("101534")
			var neon := Color("53fff0")
			var pink := Color("ff4682")
			mesh.block(Vector3.ZERO, Vector3(2.15, 1.11, 0.68), dark)
			for x in [-0.54, 0.54]:
				mesh.block(Vector3(x, 0.68, 0), Vector3(0.12, 0.34, 0.17), dark)
			mesh.block(Vector3(0, 0.86, 0), Vector3(1.18, 0.14, 0.17), Color("ffd340"), 0, true)
			for x in [-1.05, 1.05]:
				mesh.block(Vector3(x, 0, 0), Vector3(0.09, 1.1, 0.69), pink, 0, true)
			for x in [-0.58, 0.58]:
				mesh.oval(Vector3(x, 0, 0.36), Vector3(0.87, 0.87, 0.15), neon, true)
				mesh.oval(Vector3(x, 0, 0.41), Vector3(0.68, 0.68, 0.14), dark)
				mesh.oval(Vector3(x, 0, 0.46), Vector3(0.32, 0.32, 0.13), pink, true)
			for j in 4:
				mesh.block(Vector3(0, j * 0.155 - 0.23, 0.37), Vector3(0.19, 0.09, 0.05), Color("ffd340"), 0, true)
		"box":
			mesh.block(Vector3.UP * 0.65, Vector3.ONE * 1.28, Color("ffae1b"))
			for i in [-1, 1]:
				for j in [-1, 1]:
					mesh.block(Vector3(i * 0.62, 0.65, j * 0.62), Vector3(0.13, 1.35, 0.13), Color("fff193"), 0, true)
			for y in [0.05, 1.25]:
				mesh.block(Vector3.UP * y, Vector3(1.42, 0.15, 1.42), Color("ffdc50"), 0, true)
			var mark := Label3D.new()
			mark.text = "?"
			mark.font_size = 100
			mark.outline_size = 21
			mark.outline_modulate = Color("6b3021")
			mark.pixel_size = 0.015
			mark.position = Vector3(0.0, 1.27, 0.62)
			mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			prop.add_child(mark)
			if campus:
				prop.scale = Vector3.ONE * CAMPUS_SCALE
				mark.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				mark.pixel_size = 0.012
				mark.position = Vector3(0, 0.66, 0.69)
				var lid := mark.duplicate() as Label3D
				lid.position = Vector3(0, 1.34, 0)
				lid.rotation.x = -PI * 0.5
				prop.add_child(lid)
		"peel":
			for i in 4:
				var arm := Vector3(cos(i * PI / 2 + 0.4), 0, sin(i * PI / 2 + 0.4))
				mesh.beam(Vector3.UP * 0.51, arm * 0.33 + Vector3.UP * 0.11, 0.32, Color("ffcc13"), true)
				mesh.beam(arm * 0.31 + Vector3.UP * 0.11, arm * 0.82 + Vector3.UP * 0.18, 0.26, Color("fff265"), true)
				mesh.oval(arm * 0.83 + Vector3.UP * 0.18, Vector3.ONE * 0.17, Color("743427"))
			mesh.cone(Vector3.UP * 0.52, 0.5, 0.89, Color("ffb400"))
			mesh.beam(Vector3.UP * 0.8, Vector3(0.17, 1.05, 0), 0.17, Color("9b491a"))
		"water":
			for i in 3:
				var pos := Vector3(-0.44 + i * 0.45, 0.0, sin(i * 4.0) * 0.26)
				mesh.oval(pos, Vector3(1.35, 0.09, 1.33), Color("83deff"), true)
				mesh.oval(pos + Vector3.UP * 0.043, Vector3(1.22, 0.082, 1.25), Color("247bc1"), true)
				mesh.oval(pos + Vector3(-0.18, 0.087, 0.11), Vector3(0.52, 0.023, 0.12), Color("c2fdff"), true)
	mesh.bake(prop, kind)
	return prop
