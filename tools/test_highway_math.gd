## Headless test: highway note-position math + head monotonicity under hitches.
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
		"song_id": "t", "difficulty": "easy", "bpm": 120.0,
		"audio": "", "offset_ms": 0.0, "duration_s": 99.0, "notes": notes})


func _run() -> void:
	var lead := HighwayView.LEAD_TIME
	# at spawn time -> top
	_expect(absf(HighwayView.note_y(10.0, 10.0 - lead) - HighwayView.Y_TOP) < 0.001,
		"note at top when t - lead")
	# at hit time -> judgment line
	_expect(absf(HighwayView.note_y(10.0, 10.0) - HighwayView.Y_HIT) < 0.001,
		"note at hit line when t")
	# past the line -> below
	_expect(HighwayView.note_y(10.0, 10.0 + 0.1) > HighwayView.Y_HIT,
		"note below line after hit time")
	# visibility window
	_expect(HighwayView.note_visible(10.0, 10.0 - lead - 0.5) == false,
		"not visible before spawn")
	_expect(HighwayView.note_visible(10.0, 10.0 - lead + 0.1) == true,
		"visible after spawn")
	_expect(HighwayView.note_visible(10.0, 10.0 + JudgmentEngine.WINDOW_GOOD + 0.5) == false,
		"not visible long after miss window")

	# head monotonic across a simulated 200ms hitch: notes sorted, head never goes back
	var notes := []
	for i in range(20):
		notes.append({"t": 1.0 + i * 0.25, "type": "don"})
	var e := JudgmentEngine.new()
	e.setup(_mk(notes))
	e.start()
	var prev_head := 0
	var monotonic := true
	var t := 0.0
	while t < 8.0:
		t += 0.2  # normal frame
		if fmod(t, 1.0) < 0.21:
			t += 0.2  # simulate a 200ms hitch every second
		e.update(t)
		if e._head < prev_head:
			monotonic = false
		prev_head = e._head
	_expect(monotonic, "head index monotonic across hitches")
	# after the song, all notes resolved
	e.update(20.0)
	_expect(e._head == 20, "all notes resolved by end")
	_expect(e.counts[JudgmentEngine.GRADE_MISS] == 20, "all missed")
	run_done = true