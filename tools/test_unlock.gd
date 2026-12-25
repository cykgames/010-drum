## Headless test: unlock logic + progress round-trip.
extends Node

var failures := 0
var checks := 0
var run_done := false


func _expect(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("FAIL: ", what)


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func() -> void:
		print("DRUM_TEST_FAIL: watchdog")
		get_tree().quit(1))
	_run()
	if run_done and failures == 0:
		print("DRUM_TEST_PASS (%d checks)" % checks)
		get_tree().quit(0)
	else:
		print("DRUM_TEST_FAIL (%d/%d, run_done=%s)" % [failures, checks, run_done])
		get_tree().quit(1)


func _run() -> void:
	var m := UnlockManager.new()
	m.total_levels = 80
	# level 1 always unlocked
	_expect(m.is_unlocked(1), "level 1 unlocked from start")
	_expect(not m.is_unlocked(2), "level 2 locked initially")
	# clearing 1 unlocks 2 only
	m.record_result(1, 1, 1000, 10, false)
	_expect(m.is_unlocked(2), "clearing 1 unlocks 2")
	_expect(not m.is_unlocked(3), "3 still locked")
	# re-clearing does not regress
	m.record_result(1, 2, 5000, 50, true)
	_expect(int(m.progress["1"]["stars"]) == 2, "stars upgraded")
	_expect(bool(m.progress["1"]["fc"]), "fc sticky")
	m.record_result(1, 1, 100, 1, false)
	_expect(int(m.progress["1"]["stars"]) == 2, "worse result does not regress")
	# chain
	m.record_result(2, 3, 9000, 90, true)
	_expect(m.is_unlocked(3), "clearing 2 unlocks 3")
	_expect(m.total_stars() == 5, "total stars 2+3")
	_expect(m.cleared_count() == 2, "cleared count 2")
	# round-trip
	var d := m.to_dict()
	var m2 := UnlockManager.from_dict(d)
	_expect(m2.total_levels == 80, "round-trip total_levels")
	_expect(m2.is_unlocked(3), "round-trip unlock state")
	_expect(m2.total_stars() == 5, "round-trip stars")
	_expect(int(m2.progress["1"]["score"]) == 5000, "round-trip best score")
	# empty dict round-trip
	var m3 := UnlockManager.from_dict({})
	_expect(m3.is_unlocked(1) and not m3.is_unlocked(2), "empty progress sane")
	run_done = true