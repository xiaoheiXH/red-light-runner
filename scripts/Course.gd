extends Node3D

const District = preload("res://scripts/FuzhouScenery.gd")
const START_Z := 8.5
const FINISH_Z := -23.0
const LANE_X := [-4.8, -1.6, 1.6, 4.8]
const LANE_WIDTH := 2.92
const COURSE_HALF_WIDTH := 7.9
const TRACK_CENTER_Z := (START_Z + FINISH_Z) * 0.5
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
var map_index := -1
var districts: Dictionary = {}
var road := ShaderMaterial.new()
var red_material: StandardMaterial3D
var warning_material: StandardMaterial3D
var green_material: StandardMaterial3D
var red_light: OmniLight3D
var warning_light: OmniLight3D
var green_light: OmniLight3D
var phase_label: Label3D
var doll: Node3D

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
	_add_lane_lights()
	_build_districts()
	select_map(District.Map.LANES)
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
	# Put the doll on the gateway ridge so the roof doesn't mask her turn.
	doll = _add_model(
		self,
		"WoodDoll",
		WOOD_DOLL_MODEL,
		Vector3(0.0, 3.72, FINISH_Z - 0.72),
		Vector3.ONE * 1.48,
		Vector3(0, 180, 0)
	)


func pose_doll(phase: String, elapsed: float, duration: float, returning: bool) -> void:
	# Use the light clock directly so pausing or restarting can't desync the turn.
	var yaw := PI
	match phase:
		"warning":
			yaw = PI * (1.0 - smoothstep(0.0, duration, elapsed))
		"red":
			yaw = 0.0
		"green":
			if returning:
				yaw = PI * smoothstep(0.0, 0.45, elapsed)
	if not is_equal_approx(doll.rotation.y, yaw):
		doll.rotation.y = yaw


func _build_districts() -> void:
	# Build once at startup so a first click never interrupts the running demo.
	for index in District.TITLES.size():
		var district := District.new()
		district.name = District.TITLES[index]
		add_child(district)
		district.build(index)
		if index == District.Map.LANES:
			_add_old_town_models(district)
		districts[index] = district


func select_map(index: int) -> void:
	if index == map_index or not districts.has(index):
		return
	for key in districts:
		var root: Node3D = districts[key]
		root.visible = key == index
		root.process_mode = PROCESS_MODE_INHERIT if key == index else PROCESS_MODE_DISABLED
	map_index = index
	road.set_shader_parameter("district", index)


func _add_old_town_models(district: Node3D) -> void:
	_add_model(
		district,
		"FuzhouFinishGateway",
		FUZHOU_GATEWAY,
		Vector3(0.0, 0.0, FINISH_Z - 0.72),
		Vector3(0.95, 0.84, 0.95)
	)
	_add_model(
		district,
		"FuzhouMainHouse",
		FUZHOU_WALL_HOUSE,
		Vector3(0.0, 0.0, FINISH_Z - 8.8),
		Vector3(1.32, 1.12, 1.32)
	)
	_add_model(
		district,
		"FuzhouHouseLeft",
		FUZHOU_WALL_HOUSE,
		Vector3(-12.25, 0.0, FINISH_Z - 6.9),
		Vector3(0.77, 0.73, 0.77)
	)
	_add_model(
		district,
		"FuzhouHouseRight",
		FUZHOU_WALL_HOUSE,
		Vector3(12.25, 0.0, FINISH_Z - 6.9),
		Vector3(0.77, 0.73, 0.77)
	)
	_add_model(
		district,
		"FuzhouPavilionStart",
		FUZHOU_PAVILION,
		Vector3(-11.75, 0.0, 5.35),
		Vector3(0.72, 0.68, 0.72)
	)
	_add_model(
		district,
		"FuzhouPavilionRight",
		FUZHOU_PAVILION,
		Vector3(11.85, 0.0, -9.4),
		Vector3(0.72, 0.68, 0.72)
	)
	_add_model(
		district,
		"FuzhouHeartTree",
		FUZHOU_HEART_TREE,
		Vector3(-11.55, 0.0, -5.2),
		Vector3(1.06, 1.06, 1.06),
		Vector3(0.0, 14.0, 0.0)
	)
	var heart_tree_light := _add_omni_light(Vector3(-10.8, 3.7, -4.4), Color("ffc86e"))
	heart_tree_light.reparent(district)
	heart_tree_light.light_energy = 2.1
	heart_tree_light.omni_range = 10.5


func _add_lane_lights() -> void:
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
