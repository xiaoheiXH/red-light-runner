extends RefCounted

const RED_MOVEMENT_ALLOWANCE_SECONDS := 0.5


static func exceeds_red_movement_allowance(total_seconds: float) -> bool:
	return total_seconds > RED_MOVEMENT_ALLOWANCE_SECONDS + 0.00001


static func rank_lanes(
	participant_lanes: Array[int],
	finished_by_lane: Dictionary,
	progress_by_lane: Dictionary
) -> Array[int]:
	var ranked: Array[int] = []
	for lane in participant_lanes:
		ranked.append(lane)

	for index in range(1, ranked.size()):
		var current: int = ranked[index]
		var cursor := index - 1
		while cursor >= 0 and _ranks_before(
			current,
			ranked[cursor],
			finished_by_lane,
			progress_by_lane
		):
			ranked[cursor + 1] = ranked[cursor]
			cursor -= 1
		ranked[cursor + 1] = current
	return ranked


static func _ranks_before(
	lane_a: int,
	lane_b: int,
	finished_by_lane: Dictionary,
	progress_by_lane: Dictionary
) -> bool:
	var finished_a: bool = finished_by_lane.get(lane_a, false) == true
	var finished_b: bool = finished_by_lane.get(lane_b, false) == true
	if finished_a != finished_b:
		return finished_a

	var progress_a: float = float(progress_by_lane.get(lane_a, 0.0))
	var progress_b: float = float(progress_by_lane.get(lane_b, 0.0))
	if not is_equal_approx(progress_a, progress_b):
		return progress_a > progress_b
	return lane_a < lane_b
