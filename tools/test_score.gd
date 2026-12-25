## Headless test: score / accuracy / rank math on scripted hit sequences.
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


func _mk(notes: Array) -> ChartData:
	return ChartLoader.from_dict({
		"song_id": "t", "difficulty": "normal", "bpm": 120.0,
		"audio": "", "offset_ms": 0.0, "duration_s": 99.0, "notes": notes})


func _run() -> void:
	# perfect run: 3 don + 1 big_don -> 300*3 + 600 = 1500
	var e := JudgmentEngine.new()
	e.setup(_mk([{"t": 1.0, "type": "don"}, {"t": 2.0, "type": "don"},
		{"t": 3.0, "type": "don"}, {"t": 4.0, "type": "big_don"}]), true)
	e.start()
	e.hit("don", 1.0)
	e.hit("don", 2.0)
	e.hit("don", 3.0)
	e.hit("don", 4.0)
	e.finish()
	_expect(e.score == 1500, "perfect run score = 300*3 + 600 big")
	_expect(e.max_combo == 4, "max combo 4")
	_expect(e.rank() == "S", "perfect run rank S")
	_expect(e.accuracy() == 1.0, "accuracy 1.0")

	# mixed grades: perfect + great + good + miss
	e = JudgmentEngine.new()
	e.setup(_mk([{"t": 1.0, "type": "don"}, {"t": 2.0, "type": "don"},
		{"t": 3.0, "type": "don"}, {"t": 4.0, "type": "don"}]), true)
	e.start()
	e.hit("don", 1.0)  # perfect 300
	e.hit("don", 2.0 + JudgmentEngine.WINDOW_PERFECT + 0.01)  # great 200
	e.hit("don", 3.0 + JudgmentEngine.WINDOW_GREAT + 0.01)  # good 100
	e.update(5.0)  # miss
	e.finish()
	_expect(e.score == 600, "mixed score 300+200+100")
	_expect(e.max_combo == 3, "mixed max combo 3 (miss resets)")
	# accuracy = (1*1 + 0.65 + 0.3 + 0) / 4
	var expect_acc: float = (1.0 + 0.65 + 0.3) / 4.0
	_expect(absf(e.accuracy() - expect_acc) < 0.0001, "mixed accuracy weighted")

	# all miss -> 0 / D
	e = JudgmentEngine.new()
	e.setup(_mk([{"t": 1.0, "type": "don"}, {"t": 2.0, "type": "don"}]), true)
	e.start()
	e.update(3.0)
	e.finish()
	_expect(e.score == 0, "all miss score 0")
	_expect(e.rank() == "D", "all miss rank D")
	_expect(e.stars() == 0, "all miss 0 stars")

	# big note doubles points
	e = JudgmentEngine.new()
	e.setup(_mk([{"t": 1.0, "type": "big_ka"}]), true)
	e.start()
	e.hit("ka", 1.0)
	e.finish()
	_expect(e.score == 600, "big perfect = 600")
	run_done = true