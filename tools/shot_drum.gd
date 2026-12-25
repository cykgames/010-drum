## Windowed screenshot harness for 010-drum.
## Run: godot --path . res://tools/shot_drum.tscn   (needs a display)
extends Node

var _phase := 0
var _t0 := 0
var _shot := 0
var _menu: Node = null
var _game: Node = null


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	_menu = load("res://scenes/main_menu.tscn").instantiate()
	add_child(_menu)


func _ms() -> int:
	return Time.get_ticks_msec() - _t0


func _shoot(tag: String) -> void:
	_shot += 1
	var dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	var out := "%s/drum_%d_%s.png" % [dir, _shot, tag]
	var err := img.save_png(out)
	print("SHOT_DRUM: %s err=%s" % [out, err])


func _process(_delta: float) -> void:
	match _phase:
		0:
			if _ms() > 1200:
				_shoot("menu")
				_phase = 1
		1:
			if _ms() > 1600:
				if _menu:
					_menu.queue_free()
					_menu = null
				SaveManager.next_level = 1
				_game = load("res://scenes/game.tscn").instantiate()
				add_child(_game)
				_phase = 2
		2:
			if _ms() > 4800:
				_shoot("gameplay")
				_phase = 3
		3:
			if _ms() > 5200:
				# headless music clock may not advance; inject song_time so
				# notes render, then fire hit fx to verify the visual path.
				if _game:
					var view = _game.get("view")
					var engine = _game.get("engine")
					if view and engine:
						view.song_time = 5.3
						view.hit_fx(0, "don", false)   # PERFECT
						view.hit_fx(1, "ka", false)    # GREAT
						view.miss_fx()
				_phase = 4
		4:
			if _ms() > 5600:
				_shoot("hits")
				get_tree().quit(0)