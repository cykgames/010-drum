## Headless flow test: main_menu -> level_select -> game -> results -> unlock.
## Drives the real screens and the real SaveManager/UnlockManager state flow.
##
## change_scene_to_file removes the current scene from the tree SYNCHRONOUSLY
## (the object lingers briefly, but get_tree() returns null). So we capture the
## SceneTree reference up front and use it to quit. _end_song() is the LAST
## step; its SaveManager side-effects are asserted synchronously right after.
## We never call _on_play/_on_songs (they queue swaps that tear down the harness).
extends Node

var failures := 0
var checks := 0
var run_done := false
var tree: SceneTree


func _expect(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("FAIL: ", what)


func _ready() -> void:
	tree = get_tree()
	tree.create_timer(25.0).timeout.connect(func() -> void:
		print("DRUM_TEST_FAIL: watchdog")
		tree.quit(1))
	await _run()
	if run_done and failures == 0:
		print("DRUM_TEST_PASS (flow)")
		tree.quit(0)
	else:
		print("DRUM_TEST_FAIL (%d/%d, run_done=%s)" % [failures, checks, run_done])
		tree.quit(1)


func _run() -> void:
	# clean slate (autoload persists across scenes)
	SaveManager.unlock = UnlockManager.new()
	SaveManager.last_result = {}
	SaveManager.next_level = 1

	# --- 1) main menu builds and runs frames without error ---
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await tree.create_timer(0.2).timeout
	_expect(menu != null, "main_menu instantiates")
	menu.queue_free()
	await tree.create_timer(0.1).timeout

	# --- 2) level select builds (20 songs x 4 diffs) ---
	var sel: Node = load("res://scenes/level_select.tscn").instantiate()
	add_child(sel)
	await tree.create_timer(0.2).timeout
	_expect(sel != null, "level_select instantiates")
	sel.queue_free()
	await tree.create_timer(0.1).timeout

	# --- 3) game: level 1 loads chart+engine; hits + frames run clean ---
	SaveManager.next_level = 1
	var game: Node = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	await tree.create_timer(0.2).timeout
	var chart = game.get("chart")
	var engine = game.get("engine")
	_expect(chart != null, "game loads chart for level 1")
	_expect(engine != null, "game creates judgment engine")
	if chart != null and engine != null:
		_expect(float(chart.duration_s) > 0.0, "chart has duration")
		# hits must not crash (headless audio clock ~0 -> notes not in window)
		game.call("_on_hit", "don")
		game.call("_on_hit", "ka")
		game.call("_on_hit", "don")
		await tree.create_timer(0.1).timeout  # let _process run a few frames

	# --- 4) results screen builds from a last_result ---
	SaveManager.last_result = {
		"level_id": 1, "stars": 2, "score": 12345, "rank": "A",
		"max_combo": 42, "counts": {0: 10, 1: 5, 2: 2, 3: 1},
		"accuracy": 0.9, "cleared": true, "song": "x", "difficulty": "easy"}
	var res: Node = load("res://scenes/results.tscn").instantiate()
	add_child(res)
	await tree.create_timer(0.2).timeout
	_expect(res != null, "results screen instantiates from last_result")
	res.queue_free()
	await tree.create_timer(0.1).timeout

	# --- 5) unlock chain: clearing level 1 with >=1 star unlocks level 2 ---
	SaveManager.unlock.record_result(1, 1, 1000, 10, false)
	_expect(SaveManager.unlock.is_unlocked(2), "level 2 unlocked after level 1 cleared")
	_expect(not SaveManager.unlock.is_unlocked(3), "level 3 still locked")
	_expect(SaveManager.unlock.cleared_count() == 1, "cleared_count == 1")

	# --- 6) _end_song: real call. First land a few hits directly on the engine
	# so the result is non-zero (record_result only stores a "better" result;
	# a 0-star/0-score play is correctly not stored). Then assert side-effects
	# synchronously (the deferred scene swap has not fired yet this frame).
	SaveManager.last_result = {}
	SaveManager.unlock = UnlockManager.new()
	var hits := 0
	for n in chart.notes:
		if hits >= 3:
			break
		var ty := str(n["type"])
		if ty == "don":
			engine.hit("don", float(n["t"]))
			hits += 1
		elif ty == "ka":
			engine.hit("ka", float(n["t"]))
			hits += 1
	_expect(hits == 3, "landed 3 engine hits to make result non-zero")
	game.call("_end_song")
	var r: Dictionary = SaveManager.last_result
	_expect(not r.is_empty(), "_end_song sets last_result")
	_expect(int(r.get("level_id", -1)) == 1, "_end_song result level_id == 1")
	_expect(r.has("stars") and r.has("score") and r.has("rank") and r.has("counts"),
		"_end_song result has stars/score/rank/counts")
	_expect(int(r.get("score", 0)) > 0, "_end_song result score > 0")
	_expect(SaveManager.unlock.progress.has("1"),
		"_end_song records level 1 progress")
	run_done = true