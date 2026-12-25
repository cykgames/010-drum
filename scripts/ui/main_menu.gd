## Main menu: title, PLAY (continue), SONGS, settings, credits.
extends Node

const CHAPTER_NAMES := ["First Beat", "Street Groove", "Summer Fest",
	"Neon Alley", "World Drums", "Final Showdown", "Oni Island", "Encore"]


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color("23243f")
	bg.size = Vector2(540, 960)
	add_child(bg)

	var title := Label.new()
	title.text = "010\nCYK DRUM"
	title.position = Vector2(0, 120)
	title.size = Vector2(540, 200)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color("ff4d6a"))
	add_child(title)

	var sub := Label.new()
	sub.text = "Taiko-style rhythm  ·  80 levels"
	sub.position = Vector2(0, 330)
	sub.size = Vector2(540, 40)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 26)
	sub.add_theme_color_override("font_color", Color("3ec8ff"))
	add_child(sub)

	var play := _button("PLAY", Color("ff4d6a"))
	play.position = Vector2(70, 420)
	play.pressed.connect(_on_play)
	add_child(play)

	var songs := _button("SONGS", Color("3ec8ff"))
	songs.position = Vector2(70, 560)
	songs.pressed.connect(_on_songs)
	add_child(songs)

	_build_settings()
	_build_credits()


func _button(text: String, col: Color) -> Button:
	var b := Button.new()
	b.size = Vector2(400, 112)
	b.text = text
	b.add_theme_font_size_override("font_size", 40)
	b.add_theme_stylebox_override("normal", _flat(col))
	b.add_theme_stylebox_override("pressed", _flat(col.darkened(0.25)))
	b.add_theme_stylebox_override("hover", _flat(col.lightened(0.1)))
	return b


func _flat(col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.corner_radius_top_left = 24
	s.corner_radius_top_right = 24
	s.corner_radius_bottom_left = 24
	s.corner_radius_bottom_right = 24
	return s


func _on_play() -> void:
	# continue at first level without stars
	var target := 1
	for i in range(1, SaveManager.unlock.total_levels + 1):
		if SaveManager.unlock.is_unlocked(i):
			var prev: Dictionary = SaveManager.unlock.progress.get(str(i), {})
			if int(prev.get("stars", 0)) == 0:
				target = i
				break
			target = i
	get_tree().change_scene_to_file("res://scenes/game.tscn")
	# pass level via user args is not possible for scene change; use autoload
	SaveManager.next_level = target


func _on_songs() -> void:
	get_tree().change_scene_to_file("res://scenes/level_select.tscn")


func _build_settings() -> void:
	var y := 710.0
	var lbl := Label.new()
	lbl.text = "Audio offset: %d ms" % int(SaveManager.get_audio_offset_ms())
	lbl.position = Vector2(70, y)
	lbl.add_theme_font_size_override("font_size", 24)
	add_child(lbl)
	var slider := HSlider.new()
	slider.position = Vector2(70, y + 34)
	slider.size = Vector2(400, 40)
	slider.min_value = -200
	slider.max_value = 200
	slider.step = 5
	slider.value = SaveManager.get_audio_offset_ms()
	slider.value_changed.connect(func(v: float) -> void:
		SaveManager.set_audio_offset_ms(v)
		lbl.text = "Audio offset: %d ms" % int(v))
	add_child(slider)
	y += 100.0
	var tap := CheckButton.new()
	tap.text = "Big note: single tap OK"
	tap.position = Vector2(70, y)
	tap.add_theme_font_size_override("font_size", 24)
	tap.button_pressed = SaveManager.get_big_note_single_tap()
	tap.toggled.connect(func(p: bool) -> void:
		SaveManager.set_big_note_single_tap(p))
	add_child(tap)


func _build_credits() -> void:
	var lbl := Label.new()
	lbl.text = "Music: CC0 / CC-BY (see CREDITS.md)\nEngine: Godot 4.7  ·  Author: cykagent"
	lbl.position = Vector2(0, 900)
	lbl.size = Vector2(540, 56)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	add_child(lbl)