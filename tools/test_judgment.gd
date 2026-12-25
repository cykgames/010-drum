## Headless test: judgment engine boundaries, sides, big notes, rolls.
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


func _mk_chart(notes: Array) -> ChartData:
	return ChartLoader.from_dict({
		"song_id": "test", "difficulty": "normal", "bpm": 120.0,
		"audio": "res://assets/music/test.ogg", "offset_ms": 0.0,
		"duration_s": 10.0, "notes": notes})


func _run() -> void:
	# --- grade boundaries (don note at t=1.0) ---
	var e := JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	e.start()
	_expect(e.hit("don", 1.0 + JudgmentEngine.WINDOW_PERFECT) == JudgmentEngine.GRADE_PERFECT,
		"perfect at +45ms boundary")
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	e.start()
	_expect(e.hit("don", 1.0 + JudgmentEngine.WINDOW_PERFECT + 0.001) == JudgmentEngine.GRADE_GREAT,
		"great just outside perfect")
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	e.start()
	_expect(e.hit("don", 1.0 + JudgmentEngine.WINDOW_GOOD + 0.001) == -1,
		"whiff outside good window")
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	e.start()
	_expect(e.hit("don", 1.0 - JudgmentEngine.WINDOW_GOOD) == JudgmentEngine.GRADE_GOOD,
		"good at -135ms boundary")

	# --- wrong side consumes nothing ---
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	e.start()
	_expect(e.hit("ka", 1.0) == -1, "wrong side whiff")
	_expect(e.hit("don", 1.0) == JudgmentEngine.GRADE_PERFECT,
		"right side still hits after wrong-side whiff")

	# --- miss via update, combo reset ---
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}, {"t": 2.0, "type": "don"}]))
	e.start()
	e.hit("don", 1.0)
	_expect(e.combo == 1, "combo 1 after first hit")
	e.update(2.0 + JudgmentEngine.WINDOW_GOOD + 0.01)  # second note expires
	_expect(e.counts[JudgmentEngine.GRADE_MISS] == 1, "miss counted")
	_expect(e.combo == 0, "combo reset on miss")

	# --- big note: two-finger chord (single_tap OFF) ---
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "big_don"}]), false)
	e.start()
	_expect(e.hit("don", 1.0) == -1, "big first finger pending")
	_expect(e.hit("ka", 1.02) == JudgmentEngine.GRADE_PERFECT,
		"big chord completes with perfect")
	# chord window exceeded -> single-touch cap Good
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "big_don"}]), false)
	e.start()
	e.hit("don", 1.0)
	e.update(1.0 + JudgmentEngine.BIG_CHORD_WINDOW + 0.01)
	_expect(e.counts[JudgmentEngine.GRADE_GOOD] == 1, "big chord timeout caps at good")
	_expect(e.combo == 1, "big single-touch keeps combo")
	# single_tap ON -> immediate full grade
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "big_don"}]), true)
	e.start()
	_expect(e.hit("don", 1.0) == JudgmentEngine.GRADE_PERFECT,
		"big single tap full grade when enabled")

	# --- roll ---
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "roll", "dur": 1.0, "hits": 3}]))
	e.start()
	_expect(e.hit("don", 1.2) == -2, "roll hit consumed")
	_expect(e.hit("ka", 1.4) == -2, "roll hit any pad")
	_expect(e.hit("don", 1.6) == -2, "roll third hit")
	_expect(e.score == 300, "roll 3 hits = 300 pts")
	_expect(e.hit("don", 1.8) == -1, "roll exhausted -> whiff")
	# roll expiry without penalty
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "roll", "dur": 0.5, "hits": 4}]))
	e.start()
	e.update(2.0)
	_expect(e.counts[JudgmentEngine.GRADE_MISS] == 0, "roll expiry no miss")
	_expect(e.combo == 0, "roll expiry no combo change")

	# --- hit outside PLAYING is no-op ---
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	_expect(e.hit("don", 1.0) == -1, "hit before start is no-op")

	# --- stars ---
	# 10 perfect notes: gauge 0.5+0.12=0.62 >= 0.55 clear, fc, score 3000 >= 0.75*3000
	var ten := []
	for i in range(10):
		ten.append({"t": 1.0 + i, "type": "don"})
	e = JudgmentEngine.new()
	e.setup(_mk_chart(ten), true)
	e.start()
	for i in range(10):
		e.hit("don", 1.0 + i)
	e.finish()
	_expect(e.stars() == 3, "10 perfect notes = 3 stars (fc + clear + score)")
	# gauge drain -> not cleared
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}, {"t": 2.0, "type": "don"},
		{"t": 3.0, "type": "don"}, {"t": 4.0, "type": "don"},
		{"t": 5.0, "type": "don"}, {"t": 6.0, "type": "don"},
		{"t": 7.0, "type": "don"}, {"t": 8.0, "type": "don"},
		{"t": 9.0, "type": "don"}, {"t": 10.0, "type": "don"}]), true)
	e.start()
	e.update(11.0)  # all miss
	e.finish()
	_expect(not e.is_cleared(), "all miss -> not cleared")
	_expect(e.stars() == 0, "all miss -> 0 stars")
	_expect(e.rank() == "D", "all miss -> rank D")

	# --- configurable judgment windows (configure_windows) ---
	# Taiko preset 30/65/110 ms is tighter than the 45/90/135 default. We use
	# values clearly inside/outside the custom window (not exact boundaries,
	# which are ULP-sensitive) that also differ from the default's verdict.
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	e.configure_windows(0.030, 0.065, 0.110)
	e.start()
	_expect(e.hit("don", 1.0) == JudgmentEngine.GRADE_PERFECT,
		"custom window: on-time hit is perfect")
	# +40ms -> GREAT under custom (perfect=30ms); would be PERFECT at 45ms default.
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	e.configure_windows(0.030, 0.065, 0.110)
	e.start()
	_expect(e.hit("don", 1.0 + 0.040) == JudgmentEngine.GRADE_GREAT,
		"custom window: +40ms is great (default would be perfect)")
	# +120ms -> whiff under custom (good=110ms); would be GOOD at 135ms default.
	e = JudgmentEngine.new()
	e.setup(_mk_chart([{"t": 1.0, "type": "don"}]))
	e.configure_windows(0.030, 0.065, 0.110)
	e.start()
	_expect(e.hit("don", 1.0 + 0.120) == -1,
		"custom window: +120ms whiffs (default would be good)")
	run_done = true