extends SceneTree

const District = preload("res://scripts/FuzhouScenery.gd")
const Cleanup = preload("res://tests/scene_cleanup.gd")
const Scene = preload("res://scenes/Main.tscn")


func _initialize() -> void:
	call_deferred("run_test")


func _click(tab: Button) -> void:
	var at := tab.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = at
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		root.push_input(click, true)


func _clear_course(district: Node3D, barrels: bool) -> bool:
	# No scenery on the track or the waiting strips used by barrels.
	var mesh: Mesh = district.get_node("Architecture").mesh
	for surface in mesh.get_surface_count():
		var points: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for p in points:
			if p.y < 0.22 or p.z < -21.5 or p.z > 9.0:
				continue
			if absf(p.x) < 8.5 or (barrels and p.z >= -18.2 and p.z <= 2 and absf(p.x) < 10.0):
				push_error("%s intrudes on the course at %s" % [district.name, p])
				return false
	return true


func run_test() -> void:
	var path := "user://map-test-%d.cfg" % OS.get_process_id()
	var main := Scene.instantiate()
	main.settings_path = path
	root.add_child(main)
	main.set_process(false)
	main.qr_request_running = true
	main.item_mode_enabled = true
	await process_frame
	await process_frame
	var course: Node = main.course
	var maps: HBoxContainer = main.home.maps
	if maps.get_child_count() != 4 or main.selected_map != District.Map.LANES:
		push_error("Fresh installs must open on Three Lanes and Seven Alleys with 4 maps")
		quit(1)
		return
	for i in 4:
		main._handle_telemetry({"phoneId": str(i), "phoneName": "选手" + str(i)})
		main._handle_player_ready({"phoneId": str(i), "ready": true})
	for index in [District.Map.GUSHAN, District.Map.LANES, District.Map.YANTAI, District.Map.ZHICHENG]:
		var state: int = main.rng.state
		_click(maps.get_child(index))
		if (main.selected_map != index or course.map_index != index or not main.preview.camera.current
				or main.rng.state != state or course.road.get_shader_parameter("district") != index):
			push_error("Map change via lobby button failed or altered gameplay")
			quit(1)
			return
		for key in course.districts:
			var active: bool = key == index
			var district: Node3D = course.districts[key]
			if (district.visible != active or district.can_process() != active
					or maps.get_child(key).button_pressed != active):
				push_error("Only the selected district and tab should be active")
				quit(1)
				return
		var chosen: Node3D = course.districts[index]
		var campus: bool = index == District.Map.ZHICHENG
		if not _clear_course(chosen, not campus):
			quit(1)
			return
		if index == District.Map.GUSHAN:
			var before: Vector3 = chosen._cars[0].position
			chosen._process(0.5)
			if chosen._cars[0].position.is_equal_approx(before):
				push_error("The Gushan cableway is stationary")
				quit(1)
				return
		main.start_round()
		main._on_map_chosen((index + 1) % District.TITLES.size())
		main._update_game(0.05)
		if (course.map_index != index or not main.camera.current or main.participants != [0, 1, 2, 3]
				or main.obstacle_data.size() != (0 if campus else 8)
				or (main.barrel_warning_left > 0.0) == campus):
			push_error("Match must retain the map, four players and the selected map's trap rules")
			quit(1)
			return
		main._return_to_menu()
		if course.map_index != index or not main.preview.camera.current:
			push_error("Returning to the lobby lost the active district")
			quit(1)
			return
	await Cleanup.close(main)
	var next := Scene.instantiate()
	next.settings_path = path
	root.add_child(next)
	next.set_process(false)
	next.qr_request_running = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if next.selected_map != District.Map.ZHICHENG or next.course.map_index != District.Map.ZHICHENG:
		push_error("Last selected map was not restored")
		quit(1)
		return
	await Cleanup.close(next)
	print("MAPS_OK")
	quit(0)
