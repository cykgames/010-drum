## Level unlock logic. Pure, headless-testable.
## Progress dict: {"1": {"stars": 2, "score": 12345, "max_combo": 45, "fc": true}, ...}
class_name UnlockManager
extends RefCounted

var total_levels: int = 80
## level id (int) -> best result dict
var progress := {}


func is_unlocked(level_id: int) -> bool:
	if level_id <= 1:
		return true
	var prev: Dictionary = progress.get(str(level_id - 1), {})
	return int(prev.get("stars", 0)) >= 1


func record_result(level_id: int, stars: int, score: int, max_combo: int, fc: bool) -> bool:
	## Returns true if this is a new best (caller saves).
	var key := str(level_id)
	var prev: Dictionary = progress.get(key, {})
	var better := stars > int(prev.get("stars", 0)) \
		or (stars == int(prev.get("stars", 0)) and score > int(prev.get("score", 0)))
	if better:
		progress[key] = {
			"stars": stars,
			"score": score,
			"max_combo": max_combo,
			"fc": fc or bool(prev.get("fc", false)),
		}
	return better


func total_stars() -> int:
	var s := 0
	for k in progress:
		s += int(progress[k].get("stars", 0))
	return s


func cleared_count() -> int:
	var c := 0
	for k in progress:
		if int(progress[k].get("stars", 0)) >= 1:
			c += 1
	return c


func to_dict() -> Dictionary:
	return {"total_levels": total_levels, "progress": progress}


static func from_dict(data: Dictionary) -> UnlockManager:
	var m := UnlockManager.new()
	m.total_levels = int(data.get("total_levels", 80))
	var p = data.get("progress", {})
	if typeof(p) == TYPE_DICTIONARY:
		m.progress = p
	return m