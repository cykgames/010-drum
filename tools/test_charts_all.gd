## Headless test: load every generated chart through the game's ChartLoader.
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
	get_tree().create_timer(120.0).timeout.connect(func() -> void:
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
	var idx_path := "res://charts/index.json"
	_expect(FileAccess.file_exists(idx_path), "index.json exists")
	var txt := FileAccess.get_file_as_string(idx_path)
	var idx: Variant = JSON.parse_string(txt)
	_expect(idx is Dictionary, "index parses")
	var levels: Array = idx.get("levels", [])
	_expect(levels.size() == 80, "80 levels in index (got %d)" % levels.size())
	var chapters: Array = idx.get("chapters", [])
	_expect(chapters.size() == 8, "8 chapters")

	var loaded := 0
	var total_notes := 0
	for lv in levels:
		var chart_path: String = lv["chart"]
		var c := ChartLoader.load_chart(chart_path)
		if c == null:
			_expect(false, "chart loads: " + chart_path)
			continue
		loaded += 1
		total_notes += c.note_count()
		# every note type valid
		for n in c.notes:
			var t := str(n["type"])
			if t != "don" and t != "ka" and t != "big_don" and t != "big_ka" and t != "roll":
				_expect(false, "bad note type %s in %s" % [t, chart_path])
		# audio file exists
		if not FileAccess.file_exists(str(c.audio_path)):
			_expect(false, "audio missing: " + str(c.audio_path))
	_expect(loaded == 80, "all 80 charts loaded (got %d)" % loaded)
	_expect(total_notes > 5000, "total notes sane (%d)" % total_notes)
	print("loaded %d charts, %d notes total" % [loaded, total_notes])
	run_done = true