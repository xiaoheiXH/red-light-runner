extends SceneTree

const CourseScript = preload("res://scripts/Course.gd")


func _initialize() -> void:
	call_deferred("run_test")


func run_test() -> void:
	var course := CourseScript.new()
	root.add_child(course)
	await process_frame
	await process_frame

	for node_name in [
		"TrafficLightModel",
		"FuzhouMainHouse",
		"FuzhouHouseLeft",
		"FuzhouHouseRight",
		"FuzhouPavilionStart",
		"FuzhouPavilionRight",
		"FuzhouHeartTree",
		"FuzhouFinishGateway",
		"WoodDoll",
	]:
		if course.find_child(node_name, true, false) == null:
			push_error("Generated asset node missing: %s" % node_name)
			quit(1)
			return

	var red_lens := course.find_child("RedLens", true, false) as MeshInstance3D
	var amber_lens := course.find_child("AmberLens", true, false) as MeshInstance3D
	var green_lens := course.find_child("GreenLens", true, false) as MeshInstance3D
	if red_lens == null or amber_lens == null or green_lens == null:
		push_error("Traffic-light lens nodes are incomplete")
		quit(1)
		return

	course.set_light("green")
	var red_material := red_lens.get_surface_override_material(0) as StandardMaterial3D
	var green_material := green_lens.get_surface_override_material(0) as StandardMaterial3D
	if red_material == null or green_material == null:
		push_error("Traffic-light lens materials were not connected")
		quit(1)
		return
	if red_material.emission_energy_multiplier >= green_material.emission_energy_multiplier:
		push_error("Green light did not activate the green lens")
		quit(1)
		return

	course.set_light("red")
	if red_material.emission_energy_multiplier <= green_material.emission_energy_multiplier:
		push_error("Red light did not activate the red lens")
		quit(1)
		return

	print("GENERATED_ASSETS_OK")
	course.queue_free()
	quit(0)
