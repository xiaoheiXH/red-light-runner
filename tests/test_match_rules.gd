extends SceneTree

const MatchRanking = preload("res://scripts/MatchRanking.gd")


func _initialize() -> void:
	var participants: Array[int] = [0, 1, 2, 3]
	var progress := {
		0: 0.20,
		1: 0.80,
		2: 0.50,
		3: 0.80,
	}

	var all_eliminated := MatchRanking.rank_lanes(
		participants,
		{0: false, 1: false, 2: false, 3: false},
		progress
	)
	if all_eliminated != [1, 3, 2, 0]:
		_fail("全员淘汰未按进度排名：%s" % [all_eliminated])
		return

	var first_finished := MatchRanking.rank_lanes(
		participants,
		{0: false, 1: false, 2: true, 3: false},
		progress
	)
	if first_finished[0] != 2:
		_fail("已冲线玩家没有优先排第一：%s" % [first_finished])
		return

	if MatchRanking.exceeds_red_movement_allowance(0.20 + 0.20 + 0.10):
		_fail("分段累计恰好 0.5 秒时不应淘汰")
		return
	if not MatchRanking.exceeds_red_movement_allowance(0.20 + 0.20 + 0.11):
		_fail("红灯内分段累计超过 0.5 秒时应淘汰")
		return

	print("MATCH_RULES_OK")
	print("  all eliminated by progress: ", all_eliminated)
	print("  first finisher wins: ", first_finished)
	print("  segmented red movement allowance: 0.50s safe, 0.51s eliminates")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	printerr("MATCH_RULES_FAILED: ", message)
	quit(1)
