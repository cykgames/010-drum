## Headless test: chart loader validation.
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
	# valid chart
	var c := ChartLoader.from_dict({
		"song_id": "s1", "difficulty": "hard", "bpm": 140.0,
		"audio": "res://assets/music/s1.ogg", "offset_ms": 42.0,
		"duration_s": 90.0,
		"notes": [
			{"t": 0.5, "type": "don"},
			{"t": 1.0, "type": "ka"},
			{"t": 1.5, "type": "big_don"},
			{"t": 2.0, "type": "roll", "dur": 1.0, "hits": 6},
		]})
	_expect(c != null, "valid chart loads")
	_expect(c.note_count() == 4, "note count")
	_expect(c.duration_s == 90.0, "duration kept")
	_expect(c.offset_ms == 42.0, "offset applied exactly once")
	_expect(c.max_score() == 300 + 300 + 600 + 600, "max score math (roll 6*100)")

	# unsorted notes rejected
	_expect(ChartLoader.from_dict({
		"song_id": "s", "notes": [{"t": 2.0, "type": "don"}, {"t": 1.0, "type": "don"}]
	}) == null, "unsorted rejected")
	# bad type rejected
	_expect(ChartLoader.from_dict({
		"song_id": "s", "notes": [{"t": 1.0, "type": "banana"}]
	}) == null, "bad type rejected")
	# negative t rejected
	_expect(ChartLoader.from_dict({
		"song_id": "s", "notes": [{"t": -1.0, "type": "don"}]
	}) == null, "negative t rejected")
	# missing notes key
	_expect(ChartLoader.from_dict({"song_id": "s"}) == null, "missing notes rejected")
	# bad difficulty
	_expect(ChartLoader.from_dict({
		"song_id": "s", "difficulty": "impossible", "notes": []
	}) == null, "bad difficulty rejected")
	# roll missing dur/hits
	_expect(ChartLoader.from_dict({
		"song_id": "s", "notes": [{"t": 1.0, "type": "roll"}]
	}) == null, "roll missing fields rejected")
	# missing file -> null, no crash
	_expect(ChartLoader.load_chart("res://charts/does_not_exist.json") == null,
		"missing file returns null")
	# duration auto-derived when absent
	var c2 := ChartLoader.from_dict({
		"song_id": "s", "notes": [{"t": 5.0, "type": "don"}]})
	_expect(c2 != null and c2.duration_s == 7.0, "duration auto-derived (last+2)")
	run_done = true