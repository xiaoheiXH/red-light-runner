extends SceneTree

const LightSchedule = preload("res://scripts/LightSchedule.gd")
const Course = preload("res://scripts/Course.gd")
const Runner = preload("res://scripts/Runner.gd")

const SAMPLE_COUNT := 100000


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261216

	var short_red_count := 0
	var long_red_count := 0
	var two_second_count := 0
	for _index in SAMPLE_COUNT:
		var green := LightSchedule.green_duration(rng)
		var warning := LightSchedule.warning_duration(rng)
		var red := LightSchedule.red_duration(rng)

		if typeof(green) != TYPE_INT or green < 3 or green > 5:
			_fail("绿灯不是 3–5 的整秒：%s" % green)
			return
		if typeof(warning) != TYPE_INT or warning < 2 or warning > 3:
			_fail("黄灯不是 2–3 的整秒：%s" % warning)
			return
		if warning == 2:
			two_second_count += 1
		if typeof(red) != TYPE_INT or red < 1 or red > 8:
			_fail("红灯不是 1–8 的整秒：%s" % red)
			return
		if red == 4 or red == 5:
			_fail("红灯短档最高 3 秒、长档最低 6 秒，不应抽到 4 或 5 秒")
			return
		if red < 5:
			short_red_count += 1
		else:
			long_red_count += 1

	if absf(float(two_second_count) / SAMPLE_COUNT - 0.5) > 0.01:
		_fail("两种黄灯时长的占比应接近各半")
		return
	var short_ratio := float(short_red_count) / SAMPLE_COUNT
	if short_ratio < 0.892 or short_ratio > 0.908:
		_fail("红灯 1–3 秒占比偏离 90%%：%.4f" % short_ratio)
		return

	var track_length := float(Course.START_Z - Course.FINISH_Z)
	var full_run_seconds := track_length / float(Runner.MAX_SPEED)
	if absf(full_run_seconds - 30.0) > 0.1:
		_fail("持续绿灯完赛时间不是约 30 秒：%.3f" % full_run_seconds)
		return

	print("LIGHT_SCHEDULE_OK")
	print("  green: 3-5s integer")
	print("  warning: 2-3s integer, 2s count = ", two_second_count)
	print("  red: 1-3s (90%) or 6-8s (10%), all integer")
	print("  red <5s ratio: %.4f (%d/%d)" % [short_ratio, short_red_count, SAMPLE_COUNT])
	print("  red >=5s ratio: %.4f (%d/%d)" % [1.0 - short_ratio, long_red_count, SAMPLE_COUNT])
	print("  full-speed course time: %.3fs" % full_run_seconds)
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	printerr("LIGHT_SCHEDULE_FAILED: ", message)
	quit(1)
