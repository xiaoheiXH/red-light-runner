extends Node3D

const BODY_HEIGHT := 1.72
const MAX_SPEED := 1.05
const ACCELERATION := 3.5
const DECELERATION := 8.5
const ROBOT_SCENE := preload("res://assets/vendor/quaternius/robot/Robot.fbx")
const ANIM_IDLE := "RobotArmature|Robot_Idle"
const ANIM_RUN := "RobotArmature|Robot_Running"
const ANIM_STOMP := "reactions/Stomp"
const ANIM_DEATH := "RobotArmature|Robot_Death"
const ANIM_FINISH := "RobotArmature|Robot_ThumbsUp"
const ANIM_VICTORY := "RobotArmature|Robot_Wave"
const FOUL_ANIMATION_NAME := "Death Shatter"
const SHATTER_GRAVITY := 9.2
const OBSTACLE_HIT_DURATION := 1.1

var lane_index := 0
# lane_index and phone identity never change. track_index is the physical path.
var track_index := 0
var round_trip := false
var returning := false
var accent_color := Color("4ce58a")
var start_position := Vector3.ZERO
var current_speed := 0.0
var run_phase := 0.0
var phone_running := false
var phone_state := "idle"
var connected := false
var debug_running := false
var eliminated := false
var elimination_reason := ""
var finished := false
var finish_time := 0.0
var stunned := false
var stun_reason := ""
var final_rank := 0
var participating := false
var obstacle_stun_timer := 0.0
const FALL_DURATION := 1.5
const WATER_SLIDE := 1.5
var fall_left := 0.0
var water_slide := false
var speed_factor := 1.0
var autopilot := false
var auto_run := false

var visual_root: Node3D
var robot_root: Node3D
var shatter_root: Node3D
var shatter_fragments: Array[Node3D] = []
var shatter_rng := RandomNumberGenerator.new()
var animation_player: AnimationPlayer
var current_animation := ""
var body_materials: Array[StandardMaterial3D] = []
var neutral_materials: Array[StandardMaterial3D] = []
var ring_material: StandardMaterial3D
var name_label: Label3D


func setup(index: int, color: Color, lane_x: float, start_z: float) -> void:
	lane_index = index
	track_index = index
	accent_color = color
	shatter_rng.seed = 20261223 + index * 7919
	start_position = Vector3(lane_x, 0.15, start_z)
	position = start_position
	_build_avatar()
	set_connected(false)


func _build_avatar() -> void:
	visual_root = Node3D.new()
	visual_root.name = "Visual"
	add_child(visual_root)
	shatter_root = Node3D.new()
	shatter_root.name = "DeathShatter"
	add_child(shatter_root)

	ring_material = _material(accent_color, 2.8, true)

	var shadow := MeshInstance3D.new()
	var shadow_mesh := CylinderMesh.new()
	shadow_mesh.top_radius = 0.5
	shadow_mesh.bottom_radius = 0.5
	shadow_mesh.height = 0.025
	shadow_mesh.radial_segments = 32
	var shadow_material := StandardMaterial3D.new()
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_material.albedo_color = Color(0.0, 0.0, 0.0, 0.34)
	shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_mesh.material = shadow_material
	shadow.mesh = shadow_mesh
	shadow.position.y = 0.02
	shadow.scale = Vector3(1.25, 1.0, 0.72)
	visual_root.add_child(shadow)

	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.52
	ring_mesh.outer_radius = 0.58
	ring_mesh.rings = 40
	ring_mesh.ring_segments = 8
	ring_mesh.material = ring_material
	ring.mesh = ring_mesh
	ring.position.y = 0.035
	visual_root.add_child(ring)

	robot_root = Node3D.new()
	robot_root.name = "RobotModel"
	robot_root.scale = Vector3(0.7, 0.7, 0.7)
	robot_root.position.y = 0.025
	robot_root.rotation_degrees.y = 180.0
	visual_root.add_child(robot_root)

	var robot := ROBOT_SCENE.instantiate()
	robot.name = "QuaterniusRobot"
	robot_root.add_child(robot)
	_prepare_robot_materials(robot)
	_add_runner_accessory()

	animation_player = robot.find_child("AnimationPlayer", true, false) as AnimationPlayer
	for key in [ANIM_RUN, ANIM_IDLE]:
		animation_player.get_animation(key).loop_mode = Animation.LOOP_LINEAR
	_build_stomp()
	_play_animation(ANIM_IDLE)

	name_label = Label3D.new()
	name_label.text = "P%d" % (lane_index + 1)
	name_label.font_size = 64
	name_label.outline_size = 10
	name_label.modulate = accent_color
	name_label.outline_modulate = Color(0.02, 0.03, 0.04, 0.9)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.no_depth_test = true
	name_label.position = Vector3(0.0, 2.35, 0.0)
	visual_root.add_child(name_label)


# Alternate raised knees with a planted foot. Sample the rig's own high-step
# poses, then key them against its idle stance so there is no forward stride.
func _build_stomp() -> void:
	var stance := animation_player.get_animation(ANIM_IDLE)
	var stride := animation_player.get_animation(ANIM_RUN)
	var stomp := Animation.new()
	stomp.length = OBSTACLE_HIT_DURATION
	var beat := stomp.length / 4.0
	for index in stance.get_track_count():
		var path := stance.track_get_path(index)
		var bone := String(path.get_subname(0))
		var kind := stance.track_get_type(index)
		var source := stride.find_track(path, kind)
		if source < 0 or kind not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D]:
			continue
		var track := stomp.add_track(kind)
		stomp.track_set_path(track, path)
		var rest: Variant = stance.track_get_key_value(index, 0)
		stomp.track_insert_key(track, 0, rest)
		for step in 4:
			var side := ".L" if step % 2 == 0 else ".R"
			var lift_time := stride.length * (0.50 if step % 2 == 0 else 0.02)
			var up: Variant = rest
			if kind == Animation.TYPE_ROTATION_3D:
				if bone.ends_with(side) and ("Leg" in bone or "Foot" in bone):
					up = rest.slerp(stride.rotation_track_interpolate(source, lift_time), 0.76)
				elif "Arm" in bone or bone == "Torso":
					up = rest.slerp(stride.rotation_track_interpolate(source, lift_time), 0.62)
			elif bone == "Foot" + side:
				up = rest.lerp(stride.position_track_interpolate(source, lift_time), 0.76)
			elif bone == "Body":
				up = rest + Vector3(-0.0018 if step % 2 == 0 else 0.0018, 0.002, 0.0)
			stomp.track_insert_key(track, (step + 0.55) * beat, up)
			stomp.track_insert_key(track, (step + 0.85) * beat, rest)
			stomp.track_insert_key(track, (step + 1.0) * beat, rest)
	var library := AnimationLibrary.new()
	library.add_animation("Stomp", stomp)
	animation_player.add_animation_library("reactions", library)


func _prepare_robot_materials(robot: Node) -> void:
	var material_map: Dictionary = {}
	for node in robot.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			var source_id := source.get_instance_id()
			if not material_map.has(source_id):
				var material := source.duplicate() as StandardMaterial3D
				var material_name := source.resource_name.to_lower()
				if material_name.contains("main"):
					material.albedo_color = accent_color
					material.emission_enabled = true
					material.emission = accent_color
					material.emission_energy_multiplier = 0.36
					material.roughness = 0.42
					body_materials.append(material)
				elif material_name.contains("grey"):
					material.albedo_color = Color("f3e7c9")
					material.emission_enabled = false
					material.roughness = 0.5
					neutral_materials.append(material)
				else:
					material.albedo_color = Color("262b31")
					material.metallic = 0.18
					material.roughness = 0.34
				material_map[source_id] = material
			mesh_instance.set_surface_override_material(surface, material_map[source_id])


func _add_runner_accessory() -> void:
	var bright := _material(accent_color.lightened(0.18), 1.15)
	var cream := _material(Color("f3e7c9"), 0.22)
	var dark := _material(Color("252b32"), 0.1)
	match lane_index:
		0:
			_add_local_cylinder(robot_root, Vector3(0.0, 1.58, 0.0), 0.05, 0.38, bright)
			_add_local_sphere(robot_root, Vector3(0.0, 1.82, 0.0), 0.19, bright)
		1:
			_add_local_cylinder(robot_root, Vector3(0.0, 1.36, 0.0), 0.5, 0.16, cream)
			_add_local_box(robot_root, Vector3(0.0, 1.29, 0.36), Vector3(0.92, 0.08, 0.52), dark)
		2:
			for side in [-1.0, 1.0]:
				var ear := _add_local_cylinder(
					robot_root,
					Vector3(side * 0.58, 0.82, 0.0),
					0.22,
					0.16,
					bright,
					Vector3(0.0, 0.0, 90.0)
				)
				ear.name = "Headphone_%s" % ("L" if side < 0.0 else "R")
			_add_local_box(robot_root, Vector3(0.0, 1.28, 0.02), Vector3(0.92, 0.12, 0.25), cream)
		3:
			_add_local_box(robot_root, Vector3(0.0, 0.34, -0.48), Vector3(0.82, 0.86, 0.34), dark)
			_add_local_box(robot_root, Vector3(0.0, 0.38, -0.68), Vector3(0.48, 0.48, 0.12), bright)


func _add_local_box(parent: Node3D, position_value: Vector3, size_value: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size_value
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position_value
	parent.add_child(instance)
	return instance


func _add_local_cylinder(
	parent: Node3D,
	position_value: Vector3,
	radius_value: float,
	height_value: float,
	material: Material,
	rotation_value := Vector3.ZERO
) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius_value
	mesh.bottom_radius = radius_value
	mesh.height = height_value
	mesh.radial_segments = 18
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position_value
	instance.rotation_degrees = rotation_value
	parent.add_child(instance)
	return instance


func _add_local_sphere(parent: Node3D, position_value: Vector3, size_value: float, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = size_value * 0.5
	mesh.height = size_value
	mesh.radial_segments = 16
	mesh.rings = 8
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = position_value
	parent.add_child(instance)
	return instance


func _play_animation(animation_name: String, speed := 1.0, restart := false) -> void:
	if animation_player == null or not animation_player.has_animation(animation_name):
		return
	if current_animation == animation_name and not restart:
		animation_player.speed_scale = speed
		return
	current_animation = animation_name
	animation_player.play(animation_name, 0.12)
	animation_player.speed_scale = speed


func _material(color: Color, emission_energy: float, alpha_enabled := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.58
	material.metallic = 0.08
	if alpha_enabled:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emission_energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission_energy
	return material


func set_connected(value: bool) -> void:
	connected = value
	ring_material.emission = accent_color
	ring_material.albedo_color = accent_color
	var alpha := 1.0 if connected else 0.46
	for material in body_materials:
		_set_alpha(material, alpha)
	for material in neutral_materials:
		_set_alpha(material, alpha * 0.9)
	ring_material.emission_energy_multiplier = 3.0 if connected else 0.55
	ring_material.albedo_color.a = 0.95 if connected else 0.34
	if obstacle_stun_timer > 0.0 and not eliminated and not finished:
		name_label.text = "P%d · 跺脚" % (lane_index + 1)
		name_label.modulate = Color("ffd166")
	elif stunned:
		name_label.text = "P%d · 眩晕" % (lane_index + 1)
		name_label.modulate = Color("f5c453")
	elif final_rank == 0 and not eliminated and not finished:
		name_label.text = "P%d" % (lane_index + 1)
		name_label.modulate = accent_color if connected else Color(accent_color, 0.38)


func _set_alpha(material: StandardMaterial3D, value: float) -> void:
	material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if value >= 0.89 else BaseMaterial3D.TRANSPARENCY_ALPHA
	var color := material.albedo_color
	color.a = value
	material.albedo_color = color


func apply_telemetry(data: Dictionary) -> void:
	if stunned and stun_reason == "disconnected":
		_clear_stun_visuals()
	phone_running = data.get("running", false) == true
	phone_state = str(data.get("state", "idle"))
	connected = true
	set_connected(true)


func set_phone_online(value: bool) -> void:
	connected = value
	phone_running = false if not value else phone_running
	debug_running = false if not value else debug_running
	set_connected(value)


func stun(reason := "disconnected") -> void:
	if finished or eliminated:
		return
	clear_fall()
	stunned = true
	obstacle_stun_timer = 0.0
	stun_reason = reason
	connected = false
	phone_running = false
	debug_running = false
	set_connected(false)
	ring_material.emission_energy_multiplier = 0.8
	ring_material.albedo_color = Color("f5c453", 0.55)
	_play_animation(ANIM_DEATH, 0.9, true)


func _clear_stun_visuals() -> void:
	stunned = false
	stun_reason = ""
	visual_root.rotation = Vector3.ZERO
	visual_root.position = Vector3.ZERO
	_restore_default_visuals()
	_play_animation(ANIM_IDLE, 1.0, true)


func _restore_default_visuals() -> void:
	for material in body_materials:
		material.albedo_color = Color(accent_color, 1.0)
		material.emission_enabled = true
		material.emission = accent_color
		material.emission_energy_multiplier = 0.36


func reset_runner(round_time_value := 0.0) -> void:
	track_index = lane_index
	round_trip = false
	set_returning(false)
	visual_root.scale = Vector3.ONE
	clear_fall()
	process_mode = PROCESS_MODE_INHERIT
	speed_factor = 1.0
	autopilot = false
	auto_run = false
	_clear_death_shatter()
	position = start_position
	current_speed = 0.0
	phone_running = false
	debug_running = false
	phone_state = "idle"
	eliminated = false
	elimination_reason = ""
	finished = false
	stunned = false
	stun_reason = ""
	final_rank = 0
	participating = false
	obstacle_stun_timer = 0.0
	finish_time = round_time_value
	visual_root.rotation = Vector3.ZERO
	visual_root.position = Vector3.ZERO
	_restore_default_visuals()
	_play_animation(ANIM_IDLE, 1.0, true)
	set_connected(connected)


func eliminate(reason := "foul") -> void:
	if eliminated or finished:
		return
	eliminated = true
	elimination_reason = reason
	obstacle_stun_timer = 0.0
	phone_running = false
	debug_running = false
	current_speed = maxf(current_speed, 0.0)
	for material in body_materials:
		material.albedo_color = Color("5b2026")
		material.emission = Color("ff4e5a")
		material.emission_energy_multiplier = 0.5
	if reason == "barrel":
		name_label.text = "P%d · 撞桶破碎" % (lane_index + 1)
	else:
		name_label.text = "P%d · 犯规" % (lane_index + 1)
	name_label.modulate = Color("ff6670")
	visual_root.rotation = Vector3.ZERO
	_shatter_robot()
	clear_fall()


func _shatter_robot() -> void:
	_clear_death_shatter()
	visual_root.set_meta("animation_name", FOUL_ANIMATION_NAME)
	var center := robot_root.global_position + Vector3(0.0, 1.05, 0.0)
	var inherited_velocity := Vector3(0.0, 0.0, -current_speed * 1.25)
	var sources := robot_root.find_children("*", "MeshInstance3D", true, false)
	for source_node in sources:
		var source := source_node as MeshInstance3D
		if source == null or source.mesh == null:
			continue
		var fragment := MeshInstance3D.new()
		fragment.name = "Shatter_%s" % source.name
		fragment.mesh = source.mesh
		fragment.cast_shadow = source.cast_shadow
		for surface in source.mesh.get_surface_count():
			var surface_material := source.get_surface_override_material(surface)
			if surface_material == null:
				surface_material = source.get_active_material(surface)
			fragment.set_surface_override_material(surface, surface_material)
		shatter_root.add_child(fragment)
		fragment.top_level = true
		fragment.global_transform = source.global_transform

		var radial := source.global_position - center
		radial.y = 0.0
		if radial.length_squared() < 0.01:
			var angle := shatter_rng.randf_range(0.0, TAU)
			radial = Vector3(cos(angle), 0.0, sin(angle))
		radial = radial.normalized()
		var burst := Vector3(
			radial.x * shatter_rng.randf_range(2.3, 4.1),
			shatter_rng.randf_range(2.7, 4.4),
			radial.z * shatter_rng.randf_range(2.3, 4.1)
		)
		fragment.set_meta("shatter_velocity", burst + inherited_velocity)
		fragment.set_meta(
			"shatter_angular",
			Vector3(
				shatter_rng.randf_range(-7.5, 7.5),
				shatter_rng.randf_range(-6.5, 6.5),
				shatter_rng.randf_range(-7.5, 7.5)
			)
		)
		shatter_fragments.append(fragment)
	robot_root.visible = false


func _clear_death_shatter() -> void:
	for fragment in shatter_fragments:
		if is_instance_valid(fragment):
			fragment.queue_free()
	shatter_fragments.clear()
	if robot_root != null:
		robot_root.visible = true
	if visual_root != null and visual_root.has_meta("animation_name"):
		visual_root.remove_meta("animation_name")


func _update_shatter_fragments(delta: float) -> void:
	for fragment in shatter_fragments:
		if not is_instance_valid(fragment):
			continue
		var velocity: Vector3 = fragment.get_meta("shatter_velocity", Vector3.ZERO)
		var angular: Vector3 = fragment.get_meta("shatter_angular", Vector3.ZERO)
		velocity.y -= SHATTER_GRAVITY * delta
		var next_position := fragment.global_position + velocity * delta
		if next_position.y < 0.22 and velocity.y < 0.0:
			next_position.y = 0.22
			velocity.y = -velocity.y * 0.34
			if velocity.y < 0.55:
				velocity.y = 0.0
			velocity.x *= 0.66
			velocity.z *= 0.66
			angular *= 0.62
		fragment.global_position = next_position
		fragment.rotate_x(angular.x * delta)
		fragment.rotate_y(angular.y * delta)
		fragment.rotate_z(angular.z * delta)
		fragment.set_meta("shatter_velocity", velocity)
		fragment.set_meta("shatter_angular", angular)


func mark_finished(time_value: float) -> void:
	if eliminated or finished:
		return
	finished = true
	obstacle_stun_timer = 0.0
	finish_time = time_value
	phone_running = false
	debug_running = false
	name_label.text = "P%d · 到达 %.1fs" % [lane_index + 1, time_value]
	name_label.modulate = Color("f5d269")
	for material in body_materials:
		material.emission = Color("f5d269")
		material.emission_energy_multiplier = 1.15
	_play_animation(ANIM_FINISH, 1.0, true)


func show_final_rank(rank_value: int) -> void:
	final_rank = rank_value
	var status := "完赛"
	if eliminated:
		if elimination_reason == "barrel":
			status = "撞桶"
		else:
			status = "犯规"
	elif stunned:
		status = "倒地眩晕"
	elif not finished:
		status = "未完成"
	name_label.text = "P%d · #%d %s" % [lane_index + 1, final_rank, status]
	name_label.modulate = Color("f5d269") if final_rank == 1 else accent_color
	if final_rank == 1 and not eliminated and not stunned:
		_play_animation(ANIM_VICTORY, 1.0, true)


func apply_obstacle_hit() -> void:
	if eliminated or finished or stunned or obstacle_stun_timer > 0.0 or fall_left > 0.0:
		return
	obstacle_stun_timer = OBSTACLE_HIT_DURATION
	current_speed = 0.0
	name_label.text = "P%d · 跺脚" % (lane_index + 1)
	name_label.modulate = Color("ffd166")
	_play_animation(ANIM_STOMP, 1.0, true)


func _finish_obstacle_hit() -> void:
	obstacle_stun_timer = 0.0
	visual_root.rotation = Vector3.ZERO
	visual_root.position = Vector3.ZERO
	_play_animation(ANIM_IDLE, 1.0, true)
	set_connected(connected)


func slip(water: bool) -> void:
	if eliminated or stunned or finished or fall_left > 0.0:
		return
	obstacle_stun_timer = 0.0
	current_speed = 0.0
	visual_root.rotation = Vector3.ZERO
	visual_root.position = Vector3.ZERO
	water_slide = water
	fall_left = FALL_DURATION
	_play_animation(ANIM_RUN, 0.8, true)


func clear_fall() -> void:
	if fall_left > 0.0 or water_slide:
		robot_root.rotation = Vector3(0, PI, 0)
		robot_root.position = Vector3(0, 0.025, 0)
	fall_left = 0.0
	water_slide = false


func _slide(delta: float, finish_z: float) -> void:
	var old := FALL_DURATION - fall_left
	var t := minf(FALL_DURATION, old + delta)
	if water_slide:
		var distance := WATER_SLIDE * (smoothstep(0.0, 1.1, t) - smoothstep(0.0, 1.1, old))
		retreat(distance, finish_z)
	# Feet shoot forward, then the shoulders roll back and the knees tuck to recover.
	var angle := smoothstep(0.0, 0.38, t) * (1.0 - smoothstep(0.91, FALL_DURATION, t))
	robot_root.rotation.x = -angle * 1.37
	robot_root.rotation.z = sin(7.0 * t) * angle * 0.19
	robot_root.position.y = 0.025 + 0.53 * angle + 0.39 * sin(PI * minf(t / 0.48, 1.0))
	robot_root.position.z = -1.04 * angle
	animation_player.speed_scale = 0.0 if t > 0.35 and t < 1.04 else 0.95
	if t >= FALL_DURATION - 0.00001:
		clear_fall()
		_play_animation(ANIM_IDLE)
	else:
		fall_left = FALL_DURATION - t


func set_returning(value: bool) -> void:
	returning = value
	rotation.y = PI if value else 0.0


func retreat(distance: float, finish_z: float) -> void:
	# Holding the turn line prevents oscillating between legs in a typhoon.
	if returning:
		position.z = maxf(finish_z, position.z - distance)
	else:
		position.z = minf(start_position.z, position.z + distance)


func _advance(distance: float, finish_z: float) -> void:
	if returning:
		position.z = minf(start_position.z, position.z + distance)
	else:
		position.z = maxf(finish_z, position.z - distance)


func update_runner(delta: float, can_move: bool, finish_z: float) -> void:
	if eliminated:
		current_speed = move_toward(current_speed, 0.0, DECELERATION * delta)
		if current_speed > 0.005:
			_advance(current_speed * delta, finish_z)
		_update_shatter_fragments(delta)
		return
	if fall_left > 0:
		_slide(delta, finish_z)
		return
	if obstacle_stun_timer > 0.0:
		obstacle_stun_timer -= delta
		var beat := (1.0 - maxf(obstacle_stun_timer, 0.0) / OBSTACLE_HIT_DURATION) * 4.0
		var lift := sin(fmod(beat, 1.0) * PI)
		visual_root.rotation_degrees.z = 9.0 * sin(beat * PI)
		visual_root.position.y = 0.19 * lift
		ring_material.albedo_color = Color("ffac3d")
		ring_material.emission = Color("ff790b")
		ring_material.emission_energy_multiplier = 1.0 + (1.0 - lift) * 2.0
		if obstacle_stun_timer <= 0.0:
			_finish_obstacle_hit()
		return
	if stunned:
		current_speed = move_toward(current_speed, 0.0, DECELERATION * delta)
		if current_speed > 0.005:
			_advance(current_speed * delta, finish_z)
		_animate_stunned(delta)
		return
	var should_move := (
		input_active()
		and can_move
		and participating
		and not eliminated
		and not finished
	)
	if not should_move and not connected:
		phone_running = false
	var target_speed := MAX_SPEED * speed_factor if should_move else 0.0
	var rate := ACCELERATION if target_speed > current_speed else DECELERATION
	current_speed = move_toward(current_speed, target_speed, rate * delta)
	if current_speed > 0.005:
		_advance(current_speed * delta, finish_z)
	_animate_runner(delta)


func _animate_stunned(delta: float) -> void:
	var target_angle := -14.0 if lane_index % 2 == 0 else 14.0
	visual_root.rotation_degrees.z = lerpf(
		visual_root.rotation_degrees.z,
		target_angle,
		minf(1.0, 8.0 * delta)
	)
	visual_root.position.y = lerpf(visual_root.position.y, 0.15, 8.0 * delta)


func _animate_runner(delta: float) -> void:
	if current_speed > 0.08:
		run_phase += delta * (4.8 + current_speed * 1.2)
		_play_animation(ANIM_RUN, 1.18 + current_speed * 0.22)
		visual_root.rotation_degrees.z = lerpf(visual_root.rotation_degrees.z, 0.0, 10.0 * delta)
	else:
		_play_animation(ANIM_IDLE, 1.0)
		visual_root.position.y = lerpf(visual_root.position.y, 0.0, 10.0 * delta)
		visual_root.rotation_degrees.z = lerpf(visual_root.rotation_degrees.z, 0.0, 10.0 * delta)


func get_progress(start_z: float, finish_z: float) -> float:
	var outbound := clampf((start_z - position.z) / (start_z - finish_z), 0.0, 1.0)
	if not round_trip:
		return outbound
	return 1.0 - outbound * 0.5 if returning else outbound * 0.5


func z_for_progress(progress: float, finish_z: float) -> float:
	var leg := 1.0 - absf(progress * 2.0 - 1.0) if round_trip else progress
	return lerpf(start_position.z, finish_z, leg)


func place_at_progress(progress: float, finish_z: float) -> void:
	set_returning(round_trip and progress >= 0.5)
	position.z = z_for_progress(progress, finish_z)


func input_active() -> bool:
	if autopilot:
		return auto_run
	return (connected and phone_running) or debug_running
