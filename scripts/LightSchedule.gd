extends RefCounted

const GREEN_MIN_SECONDS := 3
const GREEN_MAX_SECONDS := 5
const WARNING_MIN_SECONDS := 1
const WARNING_MAX_SECONDS := 2
const SHORT_RED_MIN_SECONDS := 1
const SHORT_RED_MAX_SECONDS := 3
const LONG_RED_MIN_SECONDS := 6
const LONG_RED_MAX_SECONDS := 8
const SHORT_RED_PROBABILITY := 0.9


static func green_duration(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(GREEN_MIN_SECONDS, GREEN_MAX_SECONDS)


static func warning_duration(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(WARNING_MIN_SECONDS, WARNING_MAX_SECONDS)


static func red_duration(rng: RandomNumberGenerator) -> int:
	if rng.randf() < SHORT_RED_PROBABILITY:
		return rng.randi_range(SHORT_RED_MIN_SECONDS, SHORT_RED_MAX_SECONDS)
	return rng.randi_range(LONG_RED_MIN_SECONDS, LONG_RED_MAX_SECONDS)
