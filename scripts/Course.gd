extends Node3D

const START_Z := 8.5
const FINISH_Z := -23.0
const LANE_X := [-4.8, -1.6, 1.6, 4.8]
const LANE_WIDTH := 2.92
const COURSE_HALF_WIDTH := 7.9
const TRACK_CENTER_Z := (START_Z + FINISH_Z) * 0.5
const GUILD_BANNER := preload("res://assets/vendor/kenney/guild/banner.glb")
const GUILD_BARREL := preload("res://assets/vendor/kenney/guild/barrel.glb")
const GUILD_CHAIR := preload("res://assets/vendor/kenney/guild/chair.glb")
const GUILD_POT := preload("res://assets/vendor/kenney/guild/pot.glb")
const GUILD_ROCKS := preload("res://assets/vendor/kenney/guild/rocks.glb")
const GUILD_STONES := preload("res://assets/vendor/kenney/guild/stones.glb")
const GUILD_TABLE := preload("res://assets/vendor/kenney/guild/table.glb")
const GUILD_WOOD_STRUCTURE := preload("res://assets/vendor/kenney/guild/wood-structure.glb")
const TRAFFIC_LIGHT_MODEL := preload("res://assets/models/generated/traffic_light.glb")
const FUZHOU_WALL_HOUSE := preload("res://assets/models/generated/fuzhou_wall_house.glb")
const FUZHOU_PAVILION := preload("res://assets/models/generated/fuzhou_pavilion.glb")
const FUZHOU_GATEWAY := preload("res://assets/models/generated/fuzhou_gateway.glb")
const FUZHOU_HEART_TREE := preload("res://assets/models/generated/heart_tree.glb")
const WOOD_DOLL_MODEL := preload("res://assets/models/generated/wood_doll.glb")
const SPIKE_TRAP_MODEL := preload("res://assets/models/generated/spike_trap.glb")
const ROLLING_BARREL_MODEL := preload("res://assets/models/generated/rolling_barrel.glb")
const UI_FONT := preload("res://assets/vendor/kenney/ui/fonts/KenneyFuture.ttf")
const SPIKE_ACTIVE_SECONDS := 1.0
const SPIKE_HIDDEN_SECONDS := 8.0
const SPIKE_CYCLE_SECONDS := SPIKE_ACTIVE_SECONDS + SPIKE_HIDDEN_SECONDS

const ROAD_SHADER = preload("res://shaders/lobby_track.gdshader")
var road := ShaderMaterial.new()
var red_material: StandardMaterial3D
var warning_material: StandardMaterial3D
var green_material: StandardMaterial3D
var red_light: OmniLight3D
var warning_light: OmniLight3D
var green_light: OmniLight3D
var phase_label: Label3D

var material_cache: Dictionary = {}
var obstacle_root: Node3D
var spike_traps: Array[Node3D] = []
var rolling_barrel_root: Node3D
var rolling_barrel_model: Node3D


func _ready() -> void:
	build_course()
	set_light("red")


func build_course() -> void:
	_add_ground()
	_add_lanes()
	_add_start_and_finish()
	_add_boundaries()
	_build_runway()
	_add_traffic_light()
	_add_doll()
	_add_environment_details()
	obstacle_root = Node3D.new()
	obstacle_root.name = "RandomObstacles"
	add_child(obstacle_root)


func _build_runway() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(12.8, START_Z - FINISH_Z)
	road.shader = ROAD_SHADER
	mesh.material = road
	var runway := MeshInstance3D.new()
	runway.mesh = mesh
	runway.position = Vector3(0.0, 0.144, TRACK_CENTER_Z)
	runway.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(runway)


func _add_ground() -> void:
	_add_box(
		self,
		"Ground",
		Vector3(21.0, 0.24, 56.0),
		Vector3(0.0, -0.16, -7.0),
		_material(Color("39665a"))
	)
	_add_box(
		self,
		"CourseBase",
		Vector3(17.2, 0.14, 37.5),
		Vector3(0.0, -0.02, TRACK_CENTER_Z),
		_material(Color("333b3c"))
	)
	_add_lakeshore()


func _add_lakeshore() -> void:
	# Keep the grass level under the houses and pavilions. Only the outer
	# bank slopes into the lake, clear of the barrel's warning positions.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var colors := [Color("39665a"), Color("538866"), Color("46775c"), Color("304c50"),
		Color("404766"), Color("52668b"), Color("708fb3")]
	for side in [-1.0, 1.0]:
		var previous: Array[Vector3] = []
		for step in 29:
			var z := -35.0 + 2.0 * step
			var bend := sin(z * 0.56 + side) * 0.42 + sin(z * 1.82) * 0.16
			var width := 13.45 + 4.1 * (1.0 - smoothstep(-26.0, -18.0, z)) + bend
			var row: Array[Vector3] = [
				Vector3(side * 10.5, -0.04, z),
				Vector3(side * (width - 0.6), -0.04, z),
				Vector3(side * width, -0.04, z),
				Vector3(side * (width + 0.25), -0.38 + bend * 0.3, z),
				Vector3(side * (width + 0.38), -1.3 + bend, z),
				Vector3(side * (width + 0.74 + bend * 0.4), -1.65, z),
				Vector3(side * (width + 0.95 + bend * 0.4), -1.66, z),
			]
			if not previous.is_empty():
				var near := row if side > 0 else previous
				var far := previous if side > 0 else row
				for k in row.size() - 1:
					for corner in [0, 1, 2, 2, 1, 3]:
						var column: int = k + corner % 2
						surface.set_color(colors[column])
						surface.add_vertex(far[column] if corner < 2 else near[column])
			previous = row
	_add_shrubs(surface)
	surface.generate_normals()
	var grass := StandardMaterial3D.new()
	grass.vertex_color_use_as_albedo = true
	grass.vertex_color_is_srgb = true
	surface.set_material(grass)
	var shore := MeshInstance3D.new()
	shore.name = "Lakeshore"
	shore.mesh = surface.commit()
	add_child(shore)


func _add_shrubs(surface: SurfaceTool) -> void:
	# Bake the shrub clusters into the bank mesh, without extra draw calls.
	var leaf := SphereMesh.new()
	leaf.radial_segments = 7
	leaf.rings = 3
	var triangles := leaf.get_faces()
	var random := RandomNumberGenerator.new()
	random.seed = 306
	var shades := [Color("258367"), Color("4ca573"), Color("72b879"), Color("396864")]
	for side in [-1.0, 1.0]:
		for group in [Vector3(6.2, 2.1, -32), Vector3(16.1, 2.35, -31),
				Vector3(15.9, 1.4, -25), Vector3(12.2, 1.1, -18),
				Vector3(12.5, 0.82, -12), Vector3(12.6, 0.94, -1), Vector3(12.2, 0.78, 7)]:
			for n in 5:
				var radius: float = group.y * random.randf_range(0.56, 1.0)
				var center := Vector3((group.x + random.randf_range(-0.6, 0.6)) * side, 0.15, group.z + n - 2)
				var size := Vector3(2.3, random.randf_range(1.7, 3.1), 2.5) * radius
				surface.set_color(shades[random.randi_range(0, shades.size() - 1)])
				if (side < 0 and absf(center.z - 5.35) < 2.0) or (side > 0 and absf(center.z + 9.4) < 2.0):
					continue
				for point in triangles:
					surface.add_vertex(center + point * size)


func _add_lanes() -> void:
	var lane_colors := [
		Color("25362e"),
		Color("263235"),
		Color("25362e"),
		Color("263235"),
	]
	for index in LANE_X.size():
		var panel := _add_box(
			self,
			"Lane%d" % (index + 1),
			Vector3(LANE_WIDTH, 0.05, 33.2),
			Vector3(LANE_X[index], 0.08, TRACK_CENTER_Z),
			_material(lane_colors[index])
		)
		panel.material_override = _material(lane_colors[index])

	for boundary in range(0, 5):
		var x := -6.4 + boundary * 3.2
		_add_box(
			self,
			"LaneLine%d" % boundary,
			Vector3(0.055, 0.025, 33.2),
			Vector3(x, 0.115, TRACK_CENTER_Z),
			_material(Color("6d7774"), 0.18)
		)

	for marker_z in [5.5, 0.0, -5.5, -11.0, -16.5]:
		for index in LANE_X.size():
			_add_box(
				self,
				"Tick_%d_%d" % [index, marker_z],
				Vector3(0.42, 0.018, 0.055),
				Vector3(LANE_X[index] - 0.8, 0.125, marker_z),
				_material(Color("7e8985"), 0.05)
			)
			_add_box(
				self,
				"TickB_%d_%d" % [index, marker_z],
				Vector3(0.42, 0.018, 0.055),
				Vector3(LANE_X[index] + 0.8, 0.125, marker_z),
				_material(Color("7e8985"), 0.05)
			)


func _add_start_and_finish() -> void:
	_add_box(
		self,
		"StartLine",
		Vector3(15.9, 0.055, 0.28),
		Vector3(0.0, 0.14, START_Z),
		_material(Color("eee8d8"), 0.1)
	)
	_add_box(
		self,
		"FinishBase",
		Vector3(16.1, 0.07, 0.5),
		Vector3(0.0, 0.145, FINISH_Z),
		_material(Color("f0d46c"), 0.36)
	)
	for column in range(-8, 8, 2):
		for row in range(2):
			var color := Color("f2eee4") if (column + row) % 2 == 0 else Color("20272b")
			_add_box(
				self,
				"FinishCheck_%d_%d" % [column, row],
				Vector3(0.98, 0.025, 0.38),
				Vector3(column + 0.5, 0.19, FINISH_Z - 0.8 + row * 0.44),
				_material(color, 0.08)
			)

	_add_model(
		self,
		"FuzhouFinishGateway",
		FUZHOU_GATEWAY,
		Vector3(0.0, 0.0, FINISH_Z - 0.72),
		Vector3(0.95, 0.84, 0.95)
	)
	var finish_label := _make_world_sign("FINISH", 86, Color("fff0a6"), Color("43240e"))
	finish_label.position = Vector3(0.0, 5.15, FINISH_Z - 0.15)
	add_child(finish_label)

	_add_distance_sign("10m", Vector3(9.15, 1.55, START_Z - 10.0))
	_add_distance_sign("20m", Vector3(9.15, 1.55, START_Z - 20.0))
	_add_distance_sign("30m", Vector3(-9.15, 1.55, FINISH_Z + 0.0))


func _add_boundaries() -> void:
	var wall_material := _material(Color("24302b"))
	var stripe_material := _material(Color("f1c85b"), 0.2)
	_add_box(
		self,
		"LeftWall",
		Vector3(0.35, 0.62, 38.0),
		Vector3(-8.35, 0.31, TRACK_CENTER_Z),
		wall_material
	)
	_add_box(
		self,
		"RightWall",
		Vector3(0.35, 0.62, 38.0),
		Vector3(8.35, 0.31, TRACK_CENTER_Z),
		wall_material
	)
	for z in range(-22, 11, 3):
		_add_box(
			self,
			"LeftStripe_%d" % z,
			Vector3(0.05, 0.08, 1.3),
			Vector3(-8.14, 0.42, z),
			stripe_material
		)
		_add_box(
			self,
			"RightStripe_%d" % z,
			Vector3(0.05, 0.08, 1.3),
			Vector3(8.14, 0.42, z),
			stripe_material
		)


func _add_traffic_light() -> void:
	var light_position := Vector3(9.6, 0.0, FINISH_Z + 3.2)
	var traffic_scale := Vector3(0.92, 0.92, 0.92)
	var traffic_model := _add_model(
		self,
		"TrafficLightModel",
		TRAFFIC_LIGHT_MODEL,
		light_position,
		traffic_scale
	)
	red_material = _lamp_material(Color("ff4d57"))
	warning_material = _lamp_material(Color("f5c453"))
	green_material = _lamp_material(Color("49e28a"))
	_override_model_lamp(traffic_model, "RedLens", red_material)
	_override_model_lamp(traffic_model, "AmberLens", warning_material)
	_override_model_lamp(traffic_model, "GreenLens", green_material)

	var red_height := 4.94 * traffic_scale.y
	var warning_height := 4.05 * traffic_scale.y
	var green_height := 3.16 * traffic_scale.y
	var light_z := light_position.z + 0.86 * traffic_scale.z
	red_light = _add_omni_light(Vector3(light_position.x, red_height, light_z), Color("ff4d57"))
	warning_light = _add_omni_light(Vector3(light_position.x, warning_height, light_z), Color("f5c453"))
	green_light = _add_omni_light(Vector3(light_position.x, green_height, light_z), Color("49e28a"))

	phase_label = Label3D.new()
	phase_label.name = "PhaseSign"
	phase_label.font_size = 52
	phase_label.outline_size = 14
	phase_label.outline_modulate = Color(0.02, 0.03, 0.04, 0.95)
	phase_label.no_depth_test = true
	phase_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	phase_label.position = Vector3(9.6, 0.72, FINISH_Z + 4.7)
	phase_label.text = "不许动"
	add_child(phase_label)


func _override_model_lamp(model: Node, node_name: String, material: Material) -> void:
	var lamp := model.find_child(node_name, true, false) as MeshInstance3D
	if lamp == null or lamp.mesh == null:
		push_warning("Traffic-light lens node was not found: %s" % node_name)
		return
	for surface in lamp.mesh.get_surface_count():
		lamp.set_surface_override_material(surface, material)
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_doll() -> void:
	var base_z := FINISH_Z - 6.2
	_add_model(
		self,
		"WoodDoll",
		WOOD_DOLL_MODEL,
		Vector3(0.0, 0.0, base_z),
		Vector3(0.96, 0.96, 0.96)
	)

	var label := Label3D.new()
	label.text = "一 二 三 · 木 头 人"
	label.font_size = 64
	label.outline_size = 16
	label.modulate = Color("f4e7cd")
	label.outline_modulate = Color(0.04, 0.02, 0.02, 0.95)
	label.no_depth_test = true
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 4.75, base_z)
	add_child(label)


func _add_environment_details() -> void:
	_add_model(
		self,
		"FuzhouMainHouse",
		FUZHOU_WALL_HOUSE,
		Vector3(0.0, 0.0, FINISH_Z - 8.8),
		Vector3(1.32, 1.12, 1.32)
	)
	_add_model(
		self,
		"FuzhouHouseLeft",
		FUZHOU_WALL_HOUSE,
		Vector3(-12.25, 0.0, FINISH_Z - 6.9),
		Vector3(0.77, 0.73, 0.77)
	)
	_add_model(
		self,
		"FuzhouHouseRight",
		FUZHOU_WALL_HOUSE,
		Vector3(12.25, 0.0, FINISH_Z - 6.9),
		Vector3(0.77, 0.73, 0.77)
	)
	_add_model(
		self,
		"FuzhouPavilionStart",
		FUZHOU_PAVILION,
		Vector3(-11.75, 0.0, 5.35),
		Vector3(0.72, 0.68, 0.72)
	)
	_add_model(
		self,
		"FuzhouPavilionRight",
		FUZHOU_PAVILION,
		Vector3(11.85, 0.0, -9.4),
		Vector3(0.72, 0.68, 0.72)
	)
	_add_model(
		self,
		"FuzhouHeartTree",
		FUZHOU_HEART_TREE,
		Vector3(-11.55, 0.0, -5.2),
		Vector3(1.06, 1.06, 1.06),
		Vector3(0.0, 14.0, 0.0)
	)
	var heart_tree_light := _add_omni_light(Vector3(-10.8, 3.7, -4.4), Color("ffc86e"))
	heart_tree_light.light_energy = 2.6
	heart_tree_light.omni_range = 10.5

	_add_model(self, "RockClusterB", GUILD_ROCKS, Vector3(11.2, 0.0, -4.3), Vector3(3.3, 2.2, 3.0), Vector3(0.0, -31.0, 0.0))
	_add_model(self, "StoneClusterA", GUILD_STONES, Vector3(11.0, 0.0, 5.1), Vector3(2.5, 1.9, 2.5), Vector3(0.0, 22.0, 0.0))
	_add_model(self, "StoneClusterB", GUILD_STONES, Vector3(-11.0, 0.0, -9.2), Vector3(2.7, 2.0, 2.7), Vector3(0.0, -18.0, 0.0))

	_add_model(self, "ToyTowerR", GUILD_WOOD_STRUCTURE, Vector3(11.2, 0.0, -13.0), Vector3(2.25, 2.25, 2.25), Vector3(0.0, -17.0, 0.0))

	_add_model(self, "BarrelA", GUILD_BARREL, Vector3(-9.75, 0.0, 4.9), Vector3(1.6, 1.6, 1.6), Vector3(0.0, 17.0, 0.0))
	_add_model(self, "BarrelB", GUILD_BARREL, Vector3(9.8, 0.0, -1.8), Vector3(1.5, 1.5, 1.5), Vector3(0.0, -24.0, 0.0))
	_add_model(self, "PotA", GUILD_POT, Vector3(-9.85, 0.0, -0.5), Vector3(1.45, 1.45, 1.45))
	_add_model(self, "PotB", GUILD_POT, Vector3(9.8, 0.0, -8.4), Vector3(1.4, 1.4, 1.4), Vector3(0.0, 44.0, 0.0))

	_add_model(self, "RestTable", GUILD_TABLE, Vector3(-11.2, 0.0, -15.0), Vector3(3.0, 2.4, 2.8), Vector3(0.0, 8.0, 0.0))
	_add_model(self, "RestChairA", GUILD_CHAIR, Vector3(-12.4, 0.0, -13.7), Vector3(2.2, 2.0, 2.2), Vector3(0.0, 165.0, 0.0))
	_add_model(self, "RestChairB", GUILD_CHAIR, Vector3(-10.2, 0.0, -14.0), Vector3(2.2, 2.0, 2.2), Vector3(0.0, -160.0, 0.0))

	_add_model(self, "BannerStart", GUILD_BANNER, Vector3(10.1, 0.15, 2.3), Vector3(1.8, 1.8, 1.8), Vector3(0.0, -12.0, 0.0))
	_add_model(self, "BannerFinishL", GUILD_BANNER, Vector3(-9.4, 0.15, FINISH_Z + 1.8), Vector3(1.75, 1.75, 1.75), Vector3(0.0, 16.0, 0.0))
	_add_model(self, "BannerFinishR", GUILD_BANNER, Vector3(9.45, 0.15, FINISH_Z - 3.2), Vector3(1.75, 1.75, 1.75), Vector3(0.0, -16.0, 0.0))

	for side in [-1, 1]:
		for index in range(4):
			var z: float = 9.0 - index * 9.5
			_add_cylinder(
				self,
				"LampPole_%d_%d" % [side, index],
				0.07,
				3.0,
				Vector3(side * 7.65, 1.5, z),
				_material(Color("3e474a"), 0.1)
			)
			_add_sphere(
				self,
				"LampGlow_%d_%d" % [side, index],
				Vector3(0.18, 0.18, 0.18),
				Vector3(side * 7.65, 3.05, z),
				_material(Color("ffd68a"), 1.8)
			)


func _add_distance_sign(text_value: String, position_value: Vector3) -> void:
	var label := _make_world_sign(text_value, 68, Color("f5e7bd"), Color("10171a"))
	label.position = position_value
	add_child(label)


func _make_world_sign(text_value: String, font_size_value: int, color: Color, outline_color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text_value
	label.font = UI_FONT
	label.font_size = font_size_value
	label.outline_size = 15
	label.modulate = color
	label.outline_modulate = outline_color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	return label


func _add_model(
	parent: Node3D,
	node_name: String,
	packed_scene: PackedScene,
	position_value: Vector3,
	scale_value := Vector3.ONE,
	rotation_value := Vector3.ZERO
) -> Node3D:
	var model := packed_scene.instantiate() as Node3D
	model.name = node_name
	model.position = position_value
	model.rotation_degrees = rotation_value
	model.scale = scale_value
	parent.add_child(model)
	return model


func clear_spike_traps() -> void:
	for trap in spike_traps:
		if is_instance_valid(trap):
			trap.queue_free()
	spike_traps.clear()
	hide_rolling_barrel()


func add_spike_trap(lane: int, z_value: float, yaw_degrees: float) -> void:
	var trap := _add_model(
		obstacle_root,
		"SpikeTrap_L%d_%d" % [lane + 1, spike_traps.size()],
		SPIKE_TRAP_MODEL,
		Vector3(LANE_X[lane], -0.92, z_value),
		Vector3(0.88, 0.88, 0.88),
		Vector3(0.0, yaw_degrees, 0.0)
	)
	trap.visible = false
	spike_traps.append(trap)


func update_spike_cycle(cycle_elapsed: float) -> bool:
	var cycle_time := fmod(cycle_elapsed, SPIKE_CYCLE_SECONDS)
	var active := cycle_time < SPIKE_ACTIVE_SECONDS
	var height := -0.92
	if active:
		var pop_time := clampf(cycle_time / 0.14, 0.0, 1.0)
		height = lerpf(-0.92, 0.12, 1.0 - pow(1.0 - pop_time, 3.0))
	elif cycle_time < SPIKE_ACTIVE_SECONDS + 0.18:
		var hide_time := clampf((cycle_time - SPIKE_ACTIVE_SECONDS) / 0.18, 0.0, 1.0)
		height = lerpf(0.12, -0.92, hide_time * hide_time)
	for trap in spike_traps:
		if is_instance_valid(trap):
			trap.position.y = height
			trap.visible = height > -0.76
	return active and cycle_time >= 0.10


func hide_spike_traps() -> void:
	for trap in spike_traps:
		if is_instance_valid(trap):
			trap.position.y = -0.92
			trap.visible = false


func ensure_rolling_barrel() -> Node3D:
	if rolling_barrel_root != null and is_instance_valid(rolling_barrel_root):
		return rolling_barrel_root
	rolling_barrel_root = Node3D.new()
	rolling_barrel_root.name = "RollingBarrel"
	rolling_barrel_root.visible = false
	obstacle_root.add_child(rolling_barrel_root)
	rolling_barrel_model = _add_model(
		rolling_barrel_root,
		"RollingBarrelModel",
		ROLLING_BARREL_MODEL,
		Vector3.ZERO,
		Vector3.ONE,
		Vector3(90.0, 0.0, 0.0)
	)
	return rolling_barrel_root


func update_rolling_barrel_visual(x_value: float, z_value: float, roll_degrees: float, shown: bool) -> void:
	var barrel := ensure_rolling_barrel()
	barrel.visible = shown
	if not shown:
		return
	barrel.position = Vector3(x_value, 0.63, z_value)
	barrel.rotation_degrees.z = roll_degrees


func hide_rolling_barrel() -> void:
	if rolling_barrel_root != null and is_instance_valid(rolling_barrel_root):
		rolling_barrel_root.visible = false


func set_light(mode: String) -> void:
	if red_material == null:
		return
	road.set_shader_parameter("lamp", {"green": Color("44ffa2"), "warning": Color("ffcd47"), "red": Color("ff4a61")}.get(mode, Color("ffd974")))
	_set_lamp(red_material, red_light, mode == "red")
	_set_lamp(warning_material, warning_light, mode == "warning")
	_set_lamp(green_material, green_light, mode == "green")

	match mode:
		"green":
			phase_label.text = "可以跑"
			phase_label.modulate = Color("4ce58a")
		"warning":
			phase_label.text = "要变红了"
			phase_label.modulate = Color("f5c453")
		"finished":
			phase_label.text = "比赛结束"
			phase_label.modulate = Color("f5d269")
		_:
			phase_label.text = "不许动"
			phase_label.modulate = Color("ff5b63")


func _set_lamp(material: StandardMaterial3D, light: OmniLight3D, active: bool) -> void:
	material.emission_energy_multiplier = 1.0 if active else 0.1
	material.albedo_color.a = 1.0 if active else 0.3
	light.light_energy = 0.85 if active else 0.0


func _lamp_material(color: Color) -> StandardMaterial3D:
	var material := _material(color, 0.1)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material


func _add_omni_light(position_value: Vector3, color: Color) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.position = position_value
	light.light_color = color
	light.omni_range = 8.0
	light.light_energy = 0.0
	add_child(light)
	return light


func _material(color: Color, emission_energy := 0.0) -> StandardMaterial3D:
	var key := "%s_%.2f" % [color.to_html(), emission_energy]
	if material_cache.has(key):
		return material_cache[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.78
	material.metallic = 0.04
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission_energy
	material_cache[key] = material
	return material


func _add_box(parent: Node3D, node_name: String, size: Vector3, position_value: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position_value
	parent.add_child(instance)
	return instance


func _add_sphere(parent: Node3D, node_name: String, scale_value: Vector3, position_value: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 24
	mesh.rings = 12
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position_value
	instance.scale = scale_value
	parent.add_child(instance)
	return instance


func _add_cylinder(
	parent: Node3D,
	node_name: String,
	radius_value: float,
	height_value: float,
	position_value: Vector3,
	material: Material,
	rotation_value := Vector3.ZERO
) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius_value
	mesh.bottom_radius = radius_value
	mesh.height = height_value
	mesh.radial_segments = 24
	mesh.rings = 1
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position_value
	instance.rotation_degrees = rotation_value
	parent.add_child(instance)
	return mesh


func _add_torus(parent: Node3D, node_name: String, inner: float, outer: float, position_value: Vector3, material: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 32
	mesh.ring_segments = 10
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position_value
	parent.add_child(instance)
	return instance
