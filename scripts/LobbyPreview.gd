extends Node3D

## A short demonstration on the existing course. The actors have no phone IDs,
## and never enter the match roster or share its timers or random sequence.
const Runner = preload("res://scripts/Runner.gd")
const Ranking = preload("res://scripts/MatchRanking.gd")
const SKY_SHADER = preload("res://shaders/lobby_sky.gdshader")
const LIGHTS := ["green", "warning", "red"]
const GREEN_END := 3.6
const RED_START := 4.9
const CYCLE := 7.5
const HEAD_START := [0.9, 2.35, 0.15, 1.3]

signal cue_changed(phase: String, foul: bool)

var actors: Array[Node3D] = []
var course: Node3D
var camera := Camera3D.new()
var doll: Node3D
var original_doll: Transform3D
var original_msaa: Viewport.MSAA
var signs: Array[Label3D] = []
var elapsed := 0.0
var phase := -1
var loop_fade := 0.0
var looping := false


func setup(track: Node3D, colors: Array) -> void:
	course = track
	doll = course.get_node("WoodDoll")
	original_doll = doll.transform
	original_msaa = get_viewport().msaa_3d
	for child in course.get_children():
		if child is Label3D and child.visible:
			signs.append(child)
	_build_lighting()
	for lane in colors.size():
		var actor := Runner.new()
		add_child(actor)
		actor.setup(lane, colors[lane], course.LANE_X[lane], course.START_Z - HEAD_START[lane])
		actor.name_label.visible = false
		# Set the preview models down onto the track surface. The small
		# decorative meshes supplied for the overhead view float at this angle.
		actor.robot_root.position.y = 0.025
		for child in actor.robot_root.get_children():
			if child is MeshInstance3D:
				child.visible = false
		actors.append(actor)


func _build_lighting() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_material
	var evening := Environment.new()
	evening.background_mode = Environment.BG_SKY
	evening.sky = sky
	evening.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	evening.ambient_light_color = Color("98a5f9")
	evening.ambient_light_energy = 0.40
	evening.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment = evening
	camera.fov = 45.0
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44, -34, 0)
	sun.light_color = Color("ffd9b6")
	sun.light_energy = 0.71
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 56.0
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-24, 138, 0)
	fill.light_color = Color("c6daff")
	fill.light_energy = 0.30
	add_child(fill)


func begin() -> void:
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	camera.make_current()
	get_viewport().msaa_3d = maxi(original_msaa, Viewport.MSAA_4X) as Viewport.MSAA
	for label in signs:
		label.visible = false
	doll.position.y = 3.35
	doll.scale = Vector3.ONE * 1.45
	looping = false
	_reset_actors()
	advance(0.0)


func end() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	visible = false
	doll.transform = original_doll
	get_viewport().msaa_3d = original_msaa
	for label in signs:
		label.visible = true


func _reset_actors() -> void:
	elapsed = 0.0
	phase = -1
	for actor in actors:
		actor.reset_runner()
		actor.set_connected(true)
		actor.participating = true
		actor.position.y = 0.15
		actor.debug_running = true
		actor.current_speed = Runner.MAX_SPEED
		actor.ring_material.emission_energy_multiplier = 0.75
		for mat in actor.body_materials:
			mat.emission_energy_multiplier = 0.13
		for mat in actor.body_materials + actor.neutral_materials:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		actor.update_runner(0.0, true, course.FINISH_Z)
		actor.animation_player.seek(0.115 * actor.lane_index, true)


func advance(delta: float) -> void:
	elapsed += delta
	if elapsed >= CYCLE * 2.0:
		_reset_actors()
		looping = true
	loop_fade = smoothstep(2.0 * CYCLE - .32, 2.0 * CYCLE, elapsed)
	if looping:
		loop_fade += 1.0 - smoothstep(0.0, .32, elapsed)
	var t := fmod(elapsed, CYCLE)
	var next_phase := 0 if t < GREEN_END else (1 if t < RED_START else 2)
	if phase != next_phase:
		phase = next_phase
		course.set_light(LIGHTS[phase])
		# At this distance full match intensity bleaches the signal lenses.
		var light: OmniLight3D = [course.green_light, course.warning_light, course.red_light][phase]
		var lens: StandardMaterial3D = [course.green_material, course.warning_material, course.red_material][phase]
		light.light_energy = 0.46
		lens.emission_energy_multiplier = 0.65
		cue_changed.emit(LIGHTS[phase], false)

	# On the second red, one robot keeps running past the real foul threshold.
	var late_stop := elapsed >= CYCLE + RED_START
	for actor in actors:
		var late: bool = late_stop and actor.lane_index == 2
		if late and not actor.eliminated and Ranking.exceeds_red_movement_allowance(t - RED_START):
			actor.eliminate()
			cue_changed.emit("red", true)
		actor.debug_running = phase != 2 or late
		var resuming: bool = actor.current_animation == Runner.ANIM_IDLE and phase == 0
		actor.update_runner(delta, true, course.FINISH_Z)
		if resuming and actor.current_animation == Runner.ANIM_RUN:
			actor.animation_player.seek(0.115 * actor.lane_index, true)

	var turn := smoothstep(GREEN_END, RED_START, t)
	if elapsed >= CYCLE:
		turn += 1.0 - smoothstep(0.0, 0.45, t)
	doll.rotation.y = PI * (1.0 - turn)
	# Dolly with the pack, keeping all four lanes clear of both side panels.
	var z: float = actors[0].position.z + HEAD_START[0]
	var sway := 0.48 * sin(elapsed * TAU / (CYCLE * 2.0))
	var aspect := get_viewport().get_visible_rect().size.aspect()
	camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(22.5)) * maxf(1.0, 16.0 / 9.0 / aspect)))
	camera.look_at_from_position(Vector3(sway, 7.8, z + 14.8), Vector3(-sway * 0.8, 0.0, z - 15.0))
