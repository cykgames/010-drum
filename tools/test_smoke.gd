## Headless smoke test: main_menu + game scenes load, controller inits,
## hits flow without crashing. Checks chart/engine synchronously right
## after add_child (before any _process frame can end the song and swap
## the scene out from under the harness).
extends Node

var run_done := false
var failures := 0


func _ready() -> void:
	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		print("DRUM_TEST_FAIL: watchdog")
		get_tree().quit(1))
	await _run()
	if run_done and failures == 0:
		print("DRUM_TEST_PASS (smoke)")
		get_tree().quit(0)
	else:
		print("DRUM_TEST_FAIL (%d)" % failures)
		get_tree().quit(1)


func _run() -> void:
	var tree := get_tree()
	# main menu loads without error
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	add_child(menu)
	await tree.create_timer(0.3).timeout
	menu.queue_free()
	await tree.create_timer(0.1).timeout
	# game: pick level 1; controller reads SaveManager.next_level in _ready
	SaveManager.next_level = 1
	var game: Node = load("res://scenes/game.tscn").instantiate()
	add_child(game)
	# chart/engine are set synchronously inside the controller's _ready
	var chart = game.get("chart")
	var engine = game.get("engine")
	if chart == null:
		failures += 1
		print("FAIL: chart not loaded")
	if engine == null:
		failures += 1
		print("FAIL: engine not created")
	# hits must not crash (st=0 in headless -> no note in window, that's ok)
	if game.has_method("_on_hit"):
		game.call("_on_hit", "don")
		game.call("_on_hit", "ka")
		game.call("_on_hit", "don")
	run_done = true