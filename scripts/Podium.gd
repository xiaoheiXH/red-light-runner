extends SubViewport

# The actual race actors may have shattered or disconnected. The ceremony
# uses independent copies of their rigs, in a separate, transparent 3D world.
const Runner = preload("res://scripts/Runner.gd")
const PIXELS_PER_UNIT := 40.0
const VIEW_SIZE := Vector2i(864, 320)


func _init() -> void:
	size = VIEW_SIZE
	transparent_bg = true
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE


func _ready() -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = size.y / PIXELS_PER_UNIT
	camera.position.z = 12.0
	var studio := Environment.new()
	studio.background_mode = Environment.BG_COLOR
	studio.background_color = Color.TRANSPARENT
	studio.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	studio.ambient_light_color = Color("ecedff")
	studio.ambient_light_energy = 0.42
	studio.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	camera.environment = studio
	add_child(camera)
	_light(Vector3(-42, -34, 0), Color("fff1db"), 0.84)
	_light(Vector3(-30, 49, 0), Color("bad6ff"), 0.38)
	_light(Vector3(-18, 155, 0), Color("fff2bd"), 1.55)


func _light(angles: Vector3, tint: Color, energy: float) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = angles
	lamp.light_color = tint
	lamp.light_energy = energy
	add_child(lamp)


func add_athlete(lane: int, tint: Color, rank: int, feet: Vector2) -> void:
	var actor := Runner.new()
	add_child(actor)
	actor.setup(lane, tint, 0.0, 0.0)
	actor.set_connected(true)
	actor.position = Vector3(feet.x - size.x * 0.5, size.y * 0.5 - feet.y, 0.0) / PIXELS_PER_UNIT
	actor.scale = Vector3.ONE * (1.14 if rank == 1 else 0.97)
	actor.robot_root.rotation_degrees.y = [-10.0, 23.0, -23.0][rank - 1]
	# The overhead lane ring, number and accessory markers aren't part of the rig.
	for child in actor.visual_root.get_children():
		if child != actor.robot_root:
			child.hide()
	for child in actor.robot_root.get_children():
		if child is MeshInstance3D:
			child.hide()
	for mat in actor.body_materials:
		mat.emission_energy_multiplier = 0.12
	var player := actor.animation_player
	if rank == 1:
		player.play(Runner.ANIM_VICTORY, 0.0)
		player.queue(Runner.ANIM_IDLE)
	else:
		player.seek(0.3 * rank, true)
