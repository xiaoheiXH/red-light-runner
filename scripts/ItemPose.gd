extends SkeletonModifier3D

# Apply only the arm pose after the existing run/idle clip. Legs and torso stay animated.
const MeshBuilder = preload("res://scripts/SceneryMesh.gd")
var runner: Node3D
var kind := ""
var amount := 0.0
var arms := []
var prop: Node3D
var stereo: Node3D


func setup(actor: Node3D) -> void:
	runner = actor
	var sk := get_skeleton()
	for side in [".L", ".R"]:
		arms.append([sk.find_bone("UpperArm" + side), sk.find_bone("LowerArm" + side), sk.find_bone("Palm2" + side)])
	active = false


func carry(show: bool) -> void:
	if show and stereo == null:
		stereo = preload("res://scripts/RaceProps.gd").create("speaker")
		runner.visual_root.add_child(stereo)
		stereo.position = Vector3(1.17, 2.34, 0.42)
	if stereo != null:
		stereo.visible = show
		stereo.rotation = Vector3(-0.65, PI if runner.returning else 0.0, 0.13 if runner.returning else -0.13)


func pose(action: String, value: float) -> void:
	if kind != action:
		if is_instance_valid(prop):
			prop.visible = false
			prop.queue_free()
			prop = null
		kind = action
		active = not kind.is_empty()
		if kind in ["hammer", "banner"]:
			prop = Node3D.new()
			runner.visual_root.add_child(prop)
			if kind == "hammer":
				_hammer()
			else:
				_banner()
	amount = value


func _aim(sk: Skeleton3D, bone: int, child: int, target: Vector3, weight: float) -> void:
	var transform := sk.get_bone_global_pose(bone)
	var axis := (sk.get_bone_global_pose(child).origin - transform.origin).normalized()
	var delta := Quaternion(axis, target.normalized())
	transform.basis = Basis(Quaternion.IDENTITY.slerp(delta, weight)) * transform.basis
	sk.set_bone_global_pose(bone, transform)


func _process_modification() -> void:
	if not active or runner == null:
		return
	var sk := get_skeleton()
	var space: Transform3D = sk.global_transform.affine_inverse() * runner.visual_root.global_transform
	var hands: Array[Vector3] = []
	for i in 2:
		var chain: Array = arms[i]
		var side := -1.0 if i == 0 else 1.0
		var weight := amount
		var elbow := Vector3(side * 0.43, 0.91, -0.22)
		var hand := Vector3(side * 0.22, 1.0, -0.10)
		if kind in ["speaker", "throw"]:
			if i == 0:
				continue
			if kind == "speaker":
				elbow = Vector3(1, 0.05, 0.28)
				hand = Vector3(0.21, 1, -0.05)
			else:
				var swing := smoothstep(0.0, 0.65, amount)
				elbow = Vector3(0.55, 0.65 - swing, 0.5 - 1.6 * swing)
				hand = Vector3(0.1, 1.0 - swing, -swing)
				weight = 1.0 - smoothstep(0.66, 1.0, amount)
		if kind == "hammer" and i == 0:
			elbow = Vector3(-1, 0.15, 0.12)
			hand = Vector3(-0.85, 0.15, -0.45)
		if kind == "shock":
			var tremor := sin(amount * 48.0 + i * 2.0)
			elbow = Vector3(side, 0.32 + tremor * 0.5, 0)
			hand = Vector3(side * 0.5, 1.0, tremor * 0.7)
			weight = smoothstep(0, 0.18, amount)
		_aim(sk, chain[0], chain[1], space.basis * elbow, weight)
		_aim(sk, chain[1], chain[2], space.basis * hand, weight)
		hands.append(space.affine_inverse() * sk.get_bone_global_pose(chain[2]).origin)
	if kind == "hammer":
		prop.position = hands[1]
		prop.rotation.z = -0.75 + 0.57 * amount
	elif kind == "banner":
		prop.position = (hands[0] + hands[1]) * 0.5
		prop.rotation.y = PI if runner.returning else 0.0


func _hammer() -> void:
	var g := MeshBuilder.new()
	var gold := Color("ffcd44")
	var steel := Color("496488")
	var blue := Color("63ebff")
	g.beam(Vector3.DOWN * 0.48, Vector3.UP * 1.51, 0.22, Color("502938"))
	for i in 6:
		var p := Vector3.UP * (0.25 * i - 0.44)
		g.beam(p, p + Vector3.UP * 0.068, 0.24, gold)
	g.block(Vector3.UP * 1.56, Vector3(2.05, 1.08, 0.87), steel)
	for x in [-1.02, 1.02]:
		g.block(Vector3(x, 1.56, 0), Vector3(0.24, 1.2, 0.94), gold)
		g.block(Vector3(x * 1.16, 1.56, 0), Vector3(0.14, 0.93, 0.77), blue, 0, true)
	for z in [-0.45, 0.45]:
		for y in [1.16, 1.96]:
			g.block(Vector3(0, y, z), Vector3(1.83, 0.08, 0.08), blue, 0, true)
		g.beam(Vector3(-0.22, 1.49, z), Vector3(0.13, 1.91, z), 0.17, gold, true)
		g.beam(Vector3(0.22, 1.62, z), Vector3(-0.13, 1.2, z), 0.17, gold, true)
		g.block(Vector3(0, 1.55, z), Vector3(0.4, 0.14, 0.12), gold, 0, true)
	g.bake(prop, "StormHammer")


func _banner() -> void:
	var g := MeshBuilder.new()
	for x in [-0.9, 0.9]:
		g.block(Vector3(x, 0.31, 0), Vector3(0.12, 1.23, 0.14), Color("9e5428"))
	g.frame = Transform3D(Basis(Vector3.RIGHT, -0.65), Vector3.UP * 0.99)
	g.block(Vector3.ZERO, Vector3(3.95, 1.38, 0.12), Color("a20d30"))
	g.block(Vector3.BACK * 0.07, Vector3(3.77, 1.21, 0.06), Color("ffe8b9"), 0, true)
	g.bake(prop, "ProtestSign")
	var label := Label3D.new()
	label.text = "假赛！"
	label.font_size = 80
	label.modulate = Color("bc1032")
	label.outline_size = 3
	label.outline_modulate = label.modulate
	label.pixel_size = 0.012
	label.position = g.frame * Vector3(0.12, 0, 0.14)
	label.rotation.x = -0.65
	prop.add_child(label)
